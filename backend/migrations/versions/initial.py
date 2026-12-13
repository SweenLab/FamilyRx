"""First administrator, private sessions and family profiles."""
from alembic import op

revision = "0001"
down_revision = None

def upgrade():
    for statement in (
        "CREATE TABLE users (id INTEGER PRIMARY KEY, username TEXT NOT NULL COLLATE NOCASE UNIQUE, password_hash TEXT NOT NULL, role TEXT NOT NULL CHECK(role='admin'))",
        "CREATE TABLE sessions (token_hash TEXT PRIMARY KEY NOT NULL, user_id INTEGER NOT NULL REFERENCES users(id), expires INTEGER NOT NULL)",
        "CREATE TABLE members (id INTEGER PRIMARY KEY, first_name TEXT NOT NULL, last_name TEXT NOT NULL, relationship TEXT NOT NULL DEFAULT '')",
        "CREATE TABLE attempts (id INTEGER PRIMARY KEY, at INTEGER NOT NULL)",
        "CREATE TABLE audit (id INTEGER PRIMARY KEY, event TEXT NOT NULL, actor INTEGER REFERENCES users(id), at INTEGER NOT NULL)",
        "CREATE VIRTUAL TABLE member_search USING fts5(first_name,last_name,content='members',content_rowid='id')",
        "CREATE TRIGGER member_insert AFTER INSERT ON members BEGIN INSERT INTO member_search(rowid,first_name,last_name) VALUES(new.id,new.first_name,new.last_name); END",
    ):
        op.execute(statement)
