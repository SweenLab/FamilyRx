import os
from pathlib import Path
from alembic import context
from sqlalchemy import create_engine
from sqlalchemy.engine import URL

path = Path(os.environ.get("FAMILYRX_DATA", "/data")) / "familyrx.db"
engine = create_engine(URL.create("sqlite", database=str(path)))
with engine.begin() as connection:
    context.configure(connection=connection)
    context.run_migrations()
