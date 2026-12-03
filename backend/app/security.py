import hashlib
import secrets
import uuid
from datetime import datetime, timedelta, timezone

import anyio
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from .config import get_settings

# Argon2id with OWASP-recommended parameters (m=19 MiB, t=2, p=1 is the minimum; we use more memory).
_ph = PasswordHasher(time_cost=3, memory_cost=65536, parallelism=2)
_DUMMY_HASH = _ph.hash("dummy-password-for-timing")
ISSUER = "basma"


def hash_password(password: str) -> str:
    return _ph.hash(password)


def verify_password(password_hash: str | None, password: str) -> bool:
    """Constant-ish time: always runs one Argon2 verification, even for unknown users."""
    try:
        return _ph.verify(password_hash or _DUMMY_HASH, password) and password_hash is not None
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def needs_rehash(password_hash: str) -> bool:
    try:
        return _ph.check_needs_rehash(password_hash)
    except InvalidHashError:
        return True


def password_ok(password: str, username: str) -> bool:
    if not (10 <= len(password) <= 128):
        return False
    if password.lower() == username.lower() or username.lower() in password.lower():
        return False
    if len(set(password)) < 5:
        return False
    return True


def create_access_token(user_id: uuid.UUID, role: str, token_version: int) -> tuple[str, int]:
    s = get_settings()
    now = datetime.now(timezone.utc)
    ttl = s.access_token_minutes * 60
    payload = {
        "iss": ISSUER,
        "sub": str(user_id),
        "role": role,
        "ver": token_version,
        "typ": "access",
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=ttl)).timestamp()),
        "jti": secrets.token_hex(8),
    }
    return jwt.encode(payload, s.jwt_secret, algorithm="HS256"), ttl


def decode_access_token(token: str) -> dict:
    return jwt.decode(
        token,
        get_settings().jwt_secret,
        algorithms=["HS256"],
        issuer=ISSUER,
        options={"require": ["exp", "iat", "sub", "iss"]},
        leeway=10,
    )


def new_refresh_token() -> tuple[str, str]:
    token = secrets.token_urlsafe(48)
    return token, hash_token(token)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


# Argon2 is deliberately slow (~50-100 ms); run it off the event loop.
async def ahash_password(password: str) -> str:
    return await anyio.to_thread.run_sync(hash_password, password)


async def averify_password(password_hash: str | None, password: str) -> bool:
    return await anyio.to_thread.run_sync(verify_password, password_hash, password)
