import catalogs
from sections import SECTIONS, OPTIONS
import hashlib
import os
import secrets
import sqlite3
import time
from contextlib import asynccontextmanager, contextmanager
from datetime import date
from pathlib import Path
from urllib.parse import urlsplit

from alembic import command
from alembic.config import Config
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field, field_validator

ROOT = Path(__file__).resolve().parent
DATA = Path(os.getenv("FAMILYRX_DATA", "/data"))
hasher = PasswordHasher()
COOKIE = "familyrx_session"

@asynccontextmanager
async def lifespan(app):
    os.umask(0o077)
    DATA.mkdir(exist_ok=True, parents=True)
    command.upgrade(Config(str(ROOT / "alembic.ini")), "head")
    app.state.setup_digest = None
    with database() as db:
        if not db.execute("SELECT id FROM users LIMIT 1").fetchone():
            key = os.getenv("FAMILYRX_SETUP_KEY") or secrets.token_urlsafe(32)
            app.state.setup_digest = digest(key)
            if not os.getenv("FAMILYRX_SETUP_KEY"):
                print(f"FamilyRx setup key: {key}", flush=True)
            del key
    catalogs.start(missing_only=True)
    yield

def site_origin(request):
    return os.getenv("FAMILYRX_ORIGIN") or f"{request.url.scheme}://{request.url.netloc}"

app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)

@contextmanager
def database():
    db = sqlite3.connect(DATA / "familyrx.db", timeout=15)
    db.row_factory = sqlite3.Row
    try:
        db.execute("PRAGMA foreign_keys=ON")
        with db:
            yield db
    finally:
        db.close()

@app.middleware("http")
async def protect(request: Request, call_next):
    if request.method not in ("GET", "HEAD"):
        origin = request.headers.get("origin", "")
        allowed = site_origin(request)
        if origin != allowed or request.headers.get("x-familyrx-request") != "1":
            return JSONResponse({"detail": "Request origin rejected"}, status_code=403)
    response = await call_next(request)
    response.headers.update({"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
                             "Referrer-Policy": "no-referrer", "Content-Security-Policy":
                             "default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'"})
    return response

class Credentials(BaseModel):
    username: str = Field(min_length=1, max_length=80, pattern=r"^[A-Za-z0-9_.-]+$")
    password: str = Field(min_length=6, max_length=256)

class Bootstrap(Credentials):
    setup_key: str = Field(max_length=256)

class Member(BaseModel):
    first_name: str = Field(min_length=1, max_length=100, pattern=r"\S")
    last_name: str = Field(min_length=1, max_length=100, pattern=r"\S")
    relationship: str = Field(default="", max_length=100)
    dob: str = ""
    blood_type: str = Field(default="", pattern=r"^(|A\+|A-|B\+|B-|AB\+|AB-|O\+|O-)$")

    @field_validator("dob")
    @classmethod
    def valid_dob(cls, value: str) -> str:
        if value:
            try:
                parsed = date.fromisoformat(value)
            except ValueError:
                raise ValueError("Enter a valid date of birth") from None
            if parsed.isoformat() != value or parsed > date.today():
                raise ValueError("Enter a valid past date of birth")
        return value

def now():
    return int(time.time())

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()

def audit(db, event, actor=None):
    db.execute("INSERT INTO audit(event,actor,at) VALUES(?,?,?)", (event, actor, now()))

def actor(db, request):
    token = digest(request.cookies.get(COOKIE, ""))
    row = db.execute("SELECT u.id,u.username,u.role,u.home_member_id FROM sessions s JOIN users u ON u.id=s.user_id WHERE token_hash=? AND expires>?", (token, now())).fetchone()
    if not row:
        raise HTTPException(401, "Sign in required")
    return row

@app.get("/api/v1/health")
def health():
    with database() as db:
        db.execute("SELECT id FROM users LIMIT 1").fetchone()
    return {"status": "ok"}

@app.get("/api/v1/setup/status")
def status():
    with database() as db:
        return {"initialized": bool(db.execute("SELECT id FROM users LIMIT 1").fetchone())}

@app.post("/api/v1/setup/admin", status_code=201)
def setup(data: Bootstrap):
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        if db.execute("SELECT id FROM users LIMIT 1").fetchone():
            raise HTTPException(409, "Setup is complete")
        if not app.state.setup_digest or not secrets.compare_digest(digest(data.setup_key), app.state.setup_digest):
            raise HTTPException(403, "Invalid setup key")
        user = db.execute("INSERT INTO users(username,password_hash,role) VALUES(?,?,'admin')", (data.username, hasher.hash(data.password)))
        audit(db, "setup", user.lastrowid)
    app.state.setup_digest = None
    return {"initialized": True}

@app.post("/api/v1/auth/login")
def login(data: Credentials, request: Request, response: Response):
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("DELETE FROM attempts WHERE at < ?", (now()-300,))
        if db.execute("SELECT count(*) FROM attempts").fetchone()[0] >= 10:
            raise HTTPException(429, "Try again in five minutes")
        row = db.execute("SELECT * FROM users WHERE username=?", (data.username,)).fetchone()
        valid = False
        if row:
            try:
                valid = hasher.verify(row["password_hash"], data.password)
            except VerifyMismatchError:
                pass
        if not valid:
            db.execute("INSERT INTO attempts(at) VALUES(?)", (now(),))
            audit(db, "login_failed")
        else:
            token = secrets.token_urlsafe(32)
            db.execute("DELETE FROM sessions WHERE expires<=?", (now(),))
            db.execute("INSERT INTO sessions VALUES(?,?,?)", (digest(token), row["id"], now()+3600))
            audit(db, "login", row["id"])
            response.set_cookie(COOKIE, token, httponly=True, secure=urlsplit(site_origin(request)).scheme=="https", samesite="strict", max_age=3600)
    if not valid:
        raise HTTPException(401, "Invalid credentials")
    return {"username": row["username"]}

@app.post("/api/v1/auth/logout")
def logout(request: Request, response: Response):
    with database() as db:
        db.execute("DELETE FROM sessions WHERE token_hash=?", (digest(request.cookies.get(COOKIE, "")),))
    response.delete_cookie(COOKIE)
    return {"signed_out": True}

@app.get("/api/v1/members")
def members(request: Request):
    with database() as db:
        return visible_members(db, actor(db, request))

@app.post("/api/v1/members", status_code=201)
def add_member(data: Member, request: Request):
    with database() as db:
        user = require_admin(db, request)
        cur = db.execute("INSERT INTO members(first_name,last_name,relationship,dob,blood_type) VALUES(?,?,?,?,?)", (data.first_name.strip(), data.last_name.strip(), data.relationship.strip(),data.dob,data.blood_type))
        audit(db, "member_created", user["id"])
        return {"id": cur.lastrowid}

def require_admin(db, request):
    user = actor(db, request)
    if user["role"] != "admin":
        raise HTTPException(403, "Administrator access required")
    return user

def visible_members(db, user):
    return [dict(row) for row in db.execute("""
        SELECT m.*, COALESCE(g.access,'rw') AS access FROM members m
        LEFT JOIN profile_grants g ON m.id=g.member_id AND g.user_id=?
        WHERE ?='admin' OR g.user_id IS NOT NULL ORDER BY last_name,first_name,id
    """, (user["id"], user["role"]))]

@app.get("/api/v1/auth/me")
def current_account(request: Request):
    with database() as db:
        return dict(actor(db, request))

from typing import Literal

class Links(BaseModel):
    home_member_id: int | None = None
    grants: dict[int, Literal["ro", "rw"]] = Field(default_factory=dict)

class NewAccount(Credentials, Links):
    role: Literal["admin", "user"] = "user"

def save_links(db, uid, role, links):
    selected = set(links.grants)
    if links.home_member_id is not None:
        if role == "user" and links.home_member_id not in selected:
            raise HTTPException(422, "Give the login access to its linked profile.")
        selected.add(links.home_member_id)
    if selected - {r[0] for r in db.execute("SELECT id FROM members")}:
        raise HTTPException(422, "A selected profile no longer exists.")
    db.execute("UPDATE users SET home_member_id=? WHERE id=?", (links.home_member_id, uid))
    db.execute("DELETE FROM profile_grants WHERE user_id=?", (uid,))
    if role == "user":
        db.executemany("INSERT INTO profile_grants VALUES(?,?,?)",
                       [(uid, member, level) for member, level in links.grants.items()])

@app.get("/api/v1/admin/users")
def accounts(request: Request):
    with database() as db:
        require_admin(db, request)
        rows = [dict(row, grants={}) for row in db.execute("SELECT id,username,role,home_member_id FROM users ORDER BY username")]
        by_id = {row["id"]: row for row in rows}
        for row in db.execute("SELECT * FROM profile_grants"):
            by_id[row["user_id"]]["grants"][row["member_id"]] = row["access"]
        return rows

@app.post("/api/v1/admin/users", status_code=201)
def create_account(data: NewAccount, request: Request):
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        admin = require_admin(db, request)
        if db.execute("SELECT 1 FROM users WHERE username=?", (data.username,)).fetchone():
            raise HTTPException(409, "Username already exists")
        uid = db.execute("INSERT INTO users(username,password_hash,role) VALUES(?,?,?)",
                         (data.username, hasher.hash(data.password), data.role)).lastrowid
        save_links(db, uid, data.role, data)
        audit(db, "account_created", admin["id"])
        return {"id":uid}

@app.post("/api/v1/admin/users/{uid}/links")
def update_links(uid: int, data: Links, request: Request):
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        admin = require_admin(db, request)
        target = db.execute("SELECT role FROM users WHERE id=?", (uid,)).fetchone()
        if not target:
            raise HTTPException(404, "Login not found")
        save_links(db, uid, target["role"], data)
        audit(db, "profile_links_updated", admin["id"])
        return {"id":uid}

@app.post("/api/v1/members/{mid}/edit")
def edit_member(mid: int, data: Member, request: Request):
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        user = actor(db, request)
        target = next((m for m in visible_members(db,user) if m["id"]==mid), None)
        if not target:
            raise HTTPException(404, "Profile not found")
        if target["access"]!="rw":
            raise HTTPException(403, "Read-only profile")
        db.execute("UPDATE members SET first_name=?, last_name=?, relationship=?, dob=?, blood_type=? WHERE id=?",
                   (data.first_name.strip(),data.last_name.strip(),data.relationship.strip(),data.dob,data.blood_type,mid))
        db.execute("INSERT INTO member_search(member_search) VALUES('rebuild')")
        audit(db,"profile_updated",user["id"])
        return {"id":mid}

class Lookup(BaseModel):
    query: str = Field(max_length=120)

@app.post("/api/v1/catalogs/{kind}/search")
def lookup(kind: Literal["rxnorm","icd10cm","ndc"], data: Lookup, request: Request):
    with database() as db:
        actor(db,request)
    return catalogs.search(kind,data.query)

@app.get("/api/v1/catalogs/status")
def catalog_status(request: Request):
    with database() as db:
        actor(db,request)
    return catalogs.status()

@app.post("/api/v1/admin/catalogs/refresh")
def catalog_refresh(request: Request):
    with database() as db:
        require_admin(db,request)
    catalogs.start()
    return {"requested":True}

def profile_access(db,request,mid,write=False):
    user=actor(db,request)
    member=next((m for m in visible_members(db,user) if m["id"]==mid),None)
    if not member:
        raise HTTPException(404,"Profile not found")
    if write and member["access"]!="rw":
        raise HTTPException(403,"Read-only profile")
    return user["id"]

@app.get("/api/v1/members/{mid}/dashboard")
def dashboard(mid:int,request:Request):
    with database() as db:
        profile_access(db,request,mid)
        sections=[]
        for key,(title,label,fields) in SECTIONS.items():
            rows=db.execute(f"""SELECT r.* FROM ref_{key} r WHERE member_id=? AND
                version=(SELECT MAX(v.version) FROM ref_{key} v WHERE v.member_id=r.member_id AND v.id=r.id)
                AND NOT EXISTS (SELECT 1 FROM entry_deletions d WHERE d.member_id=r.member_id AND d.section=? AND d.entry_id=r.id)
                ORDER BY label COLLATE NOCASE,id""",(mid,key))
            sections.append({"key":key,"title":title,"label":label,"fields":fields,"items":[dict(r) for r in rows]})
        return {"sections":sections,"options":OPTIONS,"supports_entry_deletion":True}

class Entry(BaseModel):
    label: str = Field(min_length=1,max_length=500,pattern=r"\S")
    catalog_code: str = Field(default="",max_length=50)
    fields: dict[str,str]
    id: int | None = None
    version: int | None = None

@app.post("/api/v1/members/{mid}/dashboard/{kind}")
def save_entry(mid:int,kind:str,data:Entry,request:Request):
    if kind not in SECTIONS:
        raise HTTPException(404,"Unknown section")
    fields=SECTIONS[kind][2]
    if set(data.fields)-fields.keys() or any(len(v)>8000 for v in data.fields.values()):
        raise HTTPException(422,"Invalid field")
    for key,value in data.fields.items():
        choices=OPTIONS.get(fields[key])
        if value and choices and value not in choices:
            raise HTTPException(422,"Invalid selection")
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        uid=profile_access(db,request,mid,True)
        rid=data.id
        if rid is None:
            rid=db.execute(f"SELECT COALESCE(MAX(id),0)+1 FROM ref_{kind} WHERE member_id=?",(mid,)).fetchone()[0]
            version=1
        else:
            current=db.execute(f"SELECT MAX(version) FROM ref_{kind} WHERE member_id=? AND id=?",(mid,rid)).fetchone()[0]
            if current is None or db.execute("SELECT 1 FROM entry_deletions WHERE member_id=? AND section=? AND entry_id=?",(mid,kind,rid)).fetchone():
                raise HTTPException(404,"Entry not found")
            if current!=data.version:
                raise HTTPException(409,"This entry changed. Reopen it before editing.")
            version=current+1
        vals=[rid,mid,version,data.label.strip(),data.catalog_code,now(),uid,*[data.fields.get(f,"") for f in fields]]
        db.execute(f"INSERT INTO ref_{kind} VALUES("+",".join("?" for _ in vals)+")",vals)
        audit(db,kind+"_saved",uid)
        return {"id":rid,"version":version}

class EntryDeletion(BaseModel):
    id: int = Field(gt=0, strict=True)
    version: int = Field(gt=0, strict=True)

@app.post("/api/v1/members/{mid}/dashboard/{kind}/delete")
def delete_entry(mid:int,kind:str,data:EntryDeletion,request:Request):
    if kind not in SECTIONS:
        raise HTTPException(404,"Unknown section")
    with database() as db:
        db.execute("BEGIN IMMEDIATE")
        uid=profile_access(db,request,mid,True)
        current=db.execute(f"SELECT MAX(version) FROM ref_{kind} WHERE member_id=? AND id=?",(mid,data.id)).fetchone()[0]
        if current is None or db.execute("SELECT 1 FROM entry_deletions WHERE member_id=? AND section=? AND entry_id=?",(mid,kind,data.id)).fetchone():
            raise HTTPException(404,"Entry not found")
        if current!=data.version:
            raise HTTPException(409,"This entry changed. Reopen it before deleting.")
        db.execute("INSERT INTO entry_deletions(member_id,section,entry_id,version,deleted_at,actor_id) VALUES(?,?,?,?,?,?)",(mid,kind,data.id,current,now(),uid))
        audit(db,kind+"_deleted",uid)
        return {"id":data.id,"version":current,"deleted":True}

app.mount("/", StaticFiles(directory=ROOT / "static", html=True), name="frontend")
