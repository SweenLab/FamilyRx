"""Offline migration and deletion contract test; requires test-only httpx.

Copies only backend code into a temporary directory; never reads a live database.
"""
import os
import shutil
import sqlite3
import sys
import tempfile
from pathlib import Path

from alembic import command
from alembic.config import Config
from argon2 import PasswordHasher
from fastapi.testclient import TestClient


def main():
    with tempfile.TemporaryDirectory(prefix="familyrx-delete-fixture-") as scratch:
        root = Path(scratch)
        backend = root / "backend"
        shutil.copytree(Path(__file__).resolve().parents[1] / "backend", backend,
                        ignore=shutil.ignore_patterns("__pycache__", "static"))
        (backend / "static").mkdir()
        data = root / "data"
        data.mkdir()
        os.environ["FAMILYRX_DATA"] = str(data)
        os.environ["FAMILYRX_ORIGIN"] = "https://fixture.invalid"
        sys.path.insert(0, str(backend))
        config = Config(str(backend / "alembic.ini"))
        command.upgrade(config, "0006")
        dbpath = data / "familyrx.db"
        password = "synthetic-only"
        ph = PasswordHasher().hash(password)
        with sqlite3.connect(dbpath) as db:
            db.executemany("INSERT INTO members(id,first_name,last_name) VALUES(?,?,?)",
                           [(1, "One", "Fixture"), (2, "Two", "Fixture")])
            db.executemany("INSERT INTO users(id,username,password_hash,role) VALUES(?,?,?,?)",
                           [(1, "admin", ph, "admin"), (2, "reader", ph, "user"), (3, "writer", ph, "user")])
            db.executemany("INSERT INTO profile_grants VALUES(?,?,?)", [(2, 1, "ro"), (3, 1, "rw")])
            db.executemany("""INSERT INTO ref_medications(id,member_id,version,label,recorded_at,actor_id,status)
                VALUES(1,?,?,?,1,1,'Active')""", [(1,1,"Old revision"), (1,2,"Current revision"), (2,1,"Other profile")])
            db.execute("INSERT INTO ref_notes(id,member_id,version,label,recorded_at,actor_id) VALUES(1,1,1,'Other section',1,1)")
        import app
        app.catalogs.start = lambda **kwargs: None  # No external catalog downloads.
        headers = {"Origin": "https://fixture.invalid", "X-FamilyRx-Request": "1"}
        with TestClient(app.app, base_url="https://fixture.invalid", headers=headers) as client:
            def call(path, body=None, status=200, **kwargs):
                url = "/api/v1/" + path
                r = client.get(url, **kwargs) if body is None else client.post(url, json=body, **kwargs)
                assert r.status_code == status, (path, r.status_code, status)
                return r.json()
            def login(username):
                call("auth/login", {"username": username, "password": password})
            def logout():
                call("auth/logout", {})
            path = "members/1/dashboard/medications"
            target = {"id": 1, "version": 2}
            call(path + "/delete", target, 401)
            login("reader")
            call(path + "/delete", target, 403)
            call("members/2/dashboard/medications/delete", {"id":1,"version":1}, 404)
            logout()
            login("writer")
            dashboard = call("members/1/dashboard")
            assert dashboard["supports_entry_deletion"]
            assert next(s for s in dashboard["sections"] if s["key"]=="medications")["items"][0]["label"]=="Current revision"
            call(path + "/delete", target, 403, headers={"Origin":"https://wrong.invalid"})
            call(path + "/delete", {"id": 1, "version": 1}, 409)
            call(path + "/delete", {"id": 1, "version": 0}, 422)
            call(path + "/delete", {"id": 99, "version": 1}, 404)
            assert call(path + "/delete", target) == {**target, "deleted": True}
            call(path + "/delete", target, 404)
            call(path, {**target, "label": "Stale editor", "fields":{}}, 404)
            sections = call("members/1/dashboard")["sections"]
            assert not next(s for s in sections if s["key"]=="medications")["items"]
            assert next(s for s in sections if s["key"]=="notes")["items"][0]["label"]=="Other section"
            assert call(path, {"label":"New fixture", "fields":{}})["id"] == 2
            logout()
            login("admin")
            assert next(s for s in call("members/2/dashboard")["sections"] if s["key"]=="medications")["items"][0]["label"]=="Other profile"
            logout()
        # Inspect retained revisions and the audit marker, then restart the app.
        with sqlite3.connect(dbpath) as db:
            assert db.execute("SELECT version,label FROM ref_medications WHERE member_id=1 AND id=1 ORDER BY version").fetchall()==[(1,"Old revision"),(2,"Current revision")]
            assert db.execute("SELECT member_id,section,entry_id,version,actor_id FROM entry_deletions").fetchall()==[(1,"medications",1,2,3)]
            assert db.execute("SELECT count(*) FROM audit WHERE event='medications_deleted' AND actor=3").fetchone()[0]==1
            assert not db.execute("PRAGMA foreign_key_check").fetchall()
        with TestClient(app.app, base_url="https://fixture.invalid", headers=headers) as client:
            login("admin")
            records = next(s for s in call("members/1/dashboard")["sections"] if s["key"]=="medications")["items"]
            assert [r["id"] for r in records] == [2]
        print("Passed: migration, authorization, origin, conflict, deletion, retained revisions, profile/section isolation, non-reused IDs, and restart persistence.")


if __name__ == "__main__":
    main()
