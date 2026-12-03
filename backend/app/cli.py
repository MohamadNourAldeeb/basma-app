"""Admin CLI.  docker compose exec api python -m app.cli create-admin --username NAME --full-name "..."
The password is read from a hidden prompt (or BASMA_ADMIN_PASSWORD), never from the command line."""
import argparse
import asyncio
import getpass
import os
import sys
import uuid

from sqlalchemy import func, select

from .config import get_settings
from .db import SessionLocal, engine
from .models import User
from .schemas import USERNAME_RE
from .security import hash_password, password_ok
from .services import audit


async def create_admin(username: str, full_name: str, password: str, only_if_empty: bool = False) -> str:
    username = username.strip().lower()
    if not USERNAME_RE.match(username):
        return "invalid username (a-z 0-9 . _ - , 3-64 chars)"
    if not password_ok(password, username):
        return "weak password: at least 10 characters, not containing the username"
    async with SessionLocal() as db:
        if only_if_empty and (await db.execute(select(func.count(User.id)))).scalar_one() > 0:
            return ""
        if (await db.execute(select(User.id).where(func.lower(User.username) == username))).first():
            return "username already exists"
        u = User(id=uuid.uuid4(), username=username, full_name=full_name, role="admin",
                 password_hash=hash_password(password), is_active=True, token_version=0)
        db.add(u)
        await db.flush()
        audit(db, "user_create", f"إنشاء حساب المشرف {full_name} من سطر الأوامر", actor_id=u.id)
        await db.commit()
    return f"admin '{username}' created"


async def bootstrap() -> None:
    s = get_settings()
    # No default credentials: the first admin is created only when INITIAL_ADMIN_PASSWORD is set in .env.
    # Otherwise use:  python -m app.cli create-admin --username NAME
    username = s.initial_admin_username or "admin"
    password = s.initial_admin_password
    if username and password:
        msg = await create_admin(username, s.initial_admin_full_name, password, only_if_empty=True)
        if msg:
            print(f"bootstrap: {msg}", file=sys.stderr)
    await engine.dispose()


def main() -> None:
    ap = argparse.ArgumentParser(prog="basma")
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("create-admin")
    c.add_argument("--username", required=True)
    c.add_argument("--full-name", default="مدير النظام")
    sub.add_parser("bootstrap")
    args = ap.parse_args()
    if args.cmd == "bootstrap":
        asyncio.run(bootstrap())
        return
    pw = os.environ.get("BASMA_ADMIN_PASSWORD") or getpass.getpass("Password: ")
    async def run():
        try:
            return await create_admin(args.username, args.full_name, pw)
        finally:
            await engine.dispose()

    msg = asyncio.run(run())
    print(msg)
    sys.exit(0 if "created" in msg else 1)


if __name__ == "__main__":
    main()
