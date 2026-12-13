"""Add optional profile demographics without changing existing records."""
from alembic import op
revision = "0005"
down_revision = "0004"

def upgrade():
    op.execute("ALTER TABLE members ADD COLUMN dob TEXT NOT NULL DEFAULT ''")
    op.execute("ALTER TABLE members ADD COLUMN blood_type TEXT NOT NULL DEFAULT ''")
