"""Optional practice name on versioned provider records."""
from alembic import op
revision = "0006"
down_revision = "0005"

def upgrade():
    op.execute("ALTER TABLE ref_providers ADD COLUMN practice_name TEXT NOT NULL DEFAULT ''")
