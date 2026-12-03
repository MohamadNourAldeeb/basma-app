from alembic import context
from sqlalchemy import create_engine

from app.config import get_settings
from app.models import Base

target_metadata = Base.metadata


def sync_url() -> str:
    # The app uses asyncpg; migrations run multi-statement SQL, so they use psycopg (sync) instead.
    return get_settings().database_url.replace("+asyncpg", "+psycopg", 1)


def run_migrations_online() -> None:
    engine = create_engine(sync_url())
    with engine.connect() as conn:
        context.configure(connection=conn, target_metadata=target_metadata, transaction_per_migration=True)
        with context.begin_transaction():
            context.run_migrations()
    engine.dispose()


run_migrations_online()
