"""Link accounts to home profiles and support standard-user grants."""
from alembic import op

revision = "0002"
down_revision = "0001"

def upgrade():
    # SQLite requires rebuilding the original admin-only role constraint.
    for statement in (
        """CREATE TABLE users_next (
            id INTEGER PRIMARY KEY, username TEXT NOT NULL COLLATE NOCASE UNIQUE,
            password_hash TEXT NOT NULL, role TEXT NOT NULL CHECK(role IN ('admin','user')),
            home_member_id INTEGER REFERENCES members(id) ON DELETE SET NULL)""",
        "INSERT INTO users_next(id,username,password_hash,role) SELECT id,username,password_hash,role FROM users",
        "DROP TABLE users",
        "ALTER TABLE users_next RENAME TO users",
        """CREATE TABLE profile_grants (
            user_id INTEGER NOT NULL REFERENCES users(id),
            member_id INTEGER NOT NULL REFERENCES members(id),
            access TEXT NOT NULL CHECK(access IN ('ro','rw')),
            PRIMARY KEY(user_id,member_id))""",
    ):
        op.execute(statement)
    if op.get_bind().exec_driver_sql("PRAGMA foreign_key_check").first():
        raise ValueError("Account migration failed its reference check")
