"""Optional recorded medication timing."""
from alembic import op
revision = "0004"
down_revision = "0003"

def upgrade():
    op.execute("ALTER TABLE ref_medications ADD COLUMN timing TEXT NOT NULL DEFAULT ''")
