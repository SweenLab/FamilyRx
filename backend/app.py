import hashlib
import os
import secrets
import sqlite3
import time
from contextlib import asynccontextmanager, contextmanager
from pathlib import Path
from urllib.parse import urlsplit

from alembic import command
from alembic.config import Config
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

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
    password: str = Field(min_length=12, max_length=256)

class Bootstrap(Credentials):
    setup_key: str = Field(max_length=256)

class Member(BaseModel):
    first_name: str = Field(min_length=1, max_length=100, pattern=r"\S")
    last_name: str = Field(min_length=1, max_length=100, pattern=r"\S")
    relationship: str = Field(default="", max_length=100)

def now():
    return int(time.time())

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()

def audit(db, event, actor=None):
    db.execute("INSERT INTO audit(event,actor,at) VALUES(?,?,?)", (event, actor, now()))

def actor(db, request):
    token = digest(request.cookies.get(COOKIE, ""))
    row = db.execute("SELECT u.id,u.username FROM sessions s JOIN users u ON u.id=s.user_id WHERE token_hash=? AND expires>? AND role='admin'", (token, now())).fetchone()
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
        actor(db, request)
        return [dict(r) for r in db.execute("SELECT * FROM members ORDER BY last_name, first_name, id")]

@app.post("/api/v1/members", status_code=201)
def add_member(data: Member, request: Request):
    with database() as db:
        user = actor(db, request)
        cur = db.execute("INSERT INTO members(first_name,last_name,relationship) VALUES(?,?,?)", (data.first_name.strip(), data.last_name.strip(), data.relationship.strip()))
        audit(db, "member_created", user["id"])
        return {"id": cur.lastrowid}

app.mount("/", StaticFiles(directory=ROOT / "static", html=True), name="frontend")
