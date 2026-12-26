"""Hide deleted profile entries without rewriting their immutable revisions."""
from alembic import op

revision = "0007"
down_revision = "0006"


def upgrade():
    op.execute("""CREATE TABLE entry_deletions (
        member_id INTEGER NOT NULL REFERENCES members(id),
        section TEXT NOT NULL,
        entry_id INTEGER NOT NULL CHECK(entry_id>0),
        version INTEGER NOT NULL CHECK(version>0),
        deleted_at INTEGER NOT NULL,
        actor_id INTEGER NOT NULL REFERENCES users(id),
        PRIMARY KEY(member_id,section,entry_id))""")
