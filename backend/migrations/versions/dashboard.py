"""Profile-owned structured entries with immutable revisions."""
from alembic import op

revision = "0003"
down_revision = "0002"

FIELDS = {'medications': ['strength', 'form', 'dose', 'route', 'frequency', 'sig', 'indication', 'prescriber', 'pharmacy', 'status', 'hold', 'ndc'], 'conditions': ['status', 'onset', 'provider', 'notes'], 'allergies': ['classification', 'reaction', 'severity', 'status', 'notes'], 'precautions': ['details'], 'history': ['when_recorded', 'provider', 'details'], 'devices': ['model', 'placed', 'details'], 'accessibility': ['details'], 'providers': ['specialty', 'phone', 'address', 'notes'], 'pharmacies': ['phone', 'address', 'notes'], 'hospitals': ['phone', 'address', 'notes'], 'contacts': ['relationship', 'phone', 'alternate'], 'insurance': ['plan', 'member_number', 'group_number', 'phone'], 'directives': ['proxy', 'phone', 'location', 'details'], 'notes': ['details']}

def upgrade():
    for kind, fields in FIELDS.items():
        columns = ", ".join(f"{field} TEXT NOT NULL DEFAULT ''" for field in fields)
        op.execute(f"""CREATE TABLE ref_{kind} (
            id INTEGER NOT NULL, member_id INTEGER NOT NULL REFERENCES members(id),
            version INTEGER NOT NULL CHECK(version>0), label TEXT NOT NULL,
            catalog_code TEXT NOT NULL DEFAULT '', recorded_at INTEGER NOT NULL,
            actor_id INTEGER NOT NULL REFERENCES users(id), {columns},
            PRIMARY KEY(member_id,id,version))""")
