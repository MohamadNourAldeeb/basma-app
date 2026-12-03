import uuid
from typing import Annotated

import jwt
from fastapi import Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from .db import get_db
from .errors import ApiError
from .models import User
from .security import decode_access_token

DB = Annotated[AsyncSession, Depends(get_db)]


def client_ip(request: Request) -> str:
    # uvicorn runs with --proxy-headers and FORWARDED_ALLOW_IPS, so request.client is already the real client
    # when behind the trusted reverse proxy; we never read X-Forwarded-For ourselves.
    return request.client.host if request.client else "unknown"


async def get_current_user(request: Request, db: DB) -> User:
    auth = request.headers.get("authorization", "")
    scheme, _, token = auth.partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise ApiError(401, "UNAUTHORIZED", headers={"WWW-Authenticate": "Bearer"})
    try:
        payload = decode_access_token(token.strip())
    except jwt.ExpiredSignatureError:
        raise ApiError(401, "TOKEN_EXPIRED", headers={"WWW-Authenticate": "Bearer"})
    except jwt.PyJWTError:
        raise ApiError(401, "INVALID_TOKEN", headers={"WWW-Authenticate": "Bearer"})
    if payload.get("typ") != "access":
        raise ApiError(401, "INVALID_TOKEN")
    try:
        user_id = uuid.UUID(payload["sub"])
    except (ValueError, KeyError):
        raise ApiError(401, "INVALID_TOKEN")
    user = await db.get(User, user_id)
    # Role and revocation always come from the database, not from the token.
    if user is None or user.token_version != payload.get("ver"):
        raise ApiError(401, "INVALID_TOKEN")
    if not user.is_active:
        raise ApiError(403, "ACCOUNT_DISABLED")
    request.state.user_id = str(user.id)
    return user


CurrentUser = Annotated[User, Depends(get_current_user)]


async def require_admin(user: CurrentUser) -> User:
    if user.role != "admin":
        raise ApiError(403, "FORBIDDEN")
    return user


AdminUser = Annotated[User, Depends(require_admin)]
