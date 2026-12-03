import uuid
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Request, Response
from sqlalchemy import func, select, update

from ..config import get_settings
from ..deps import DB, CurrentUser, client_ip
from ..errors import ApiError
from ..models import RefreshToken, User
from ..ratelimit import check_lockout, clear_failures, enforce, register_failure
from ..schemas import ChangePasswordIn, LoginIn, RefreshIn, TokenOut, UserOut
from ..security import (
    ahash_password, averify_password, create_access_token, hash_token, needs_rehash, new_refresh_token, password_ok,
)
from ..services import audit

router = APIRouter(prefix="/auth", tags=["auth"])


async def issue_tokens(db, user: User, family_id: uuid.UUID | None = None) -> TokenOut:
    s = get_settings()
    access, ttl = create_access_token(user.id, user.role, user.token_version)
    raw, digest = new_refresh_token()
    db.add(RefreshToken(
        id=uuid.uuid4(), user_id=user.id, family_id=family_id or uuid.uuid4(), token_hash=digest,
        expires_at=datetime.now(timezone.utc) + timedelta(days=s.refresh_token_days),
    ))
    return TokenOut(access_token=access, refresh_token=raw, expires_in=ttl, user=UserOut.model_validate(user))


async def revoke_all_sessions(db, user: User) -> None:
    user.token_version += 1
    await db.execute(update(RefreshToken).where(RefreshToken.user_id == user.id, RefreshToken.revoked_at.is_(None))
                     .values(revoked_at=func.now()))


@router.post("/login", response_model=TokenOut)
async def login(body: LoginIn, request: Request, db: DB):
    s = get_settings()
    ip = client_ip(request)
    username = body.username.strip().lower()[:64]
    await enforce(f"login-ip:{ip}", s.rl_login_ip, code="TOO_MANY_ATTEMPTS")
    await check_lockout(username)

    user = (await db.execute(select(User).where(func.lower(User.username) == username))).scalar_one_or_none()
    if not await averify_password(user.password_hash if user else None, body.password):
        await register_failure(username, s.rl_login_user_failures, s.login_lockout_minutes)
        audit(db, "login_failed", f"محاولة دخول فاشلة باسم المستخدم {username[:40]}", user, ip=ip)
        await db.commit()
        raise ApiError(401, "INVALID_CREDENTIALS")
    if not user.is_active:
        raise ApiError(403, "ACCOUNT_DISABLED")

    await clear_failures(username)
    if needs_rehash(user.password_hash):
        user.password_hash = await ahash_password(body.password)
    user.last_login_at = datetime.now(timezone.utc)
    out = await issue_tokens(db, user)
    audit(db, "login", f"{user.full_name} سجّل الدخول", user, ip=ip)
    await db.commit()
    return out


@router.post("/refresh", response_model=TokenOut)
async def refresh(body: RefreshIn, request: Request, db: DB):
    await enforce(f"refresh-ip:{client_ip(request)}", 30)
    row = (await db.execute(
        select(RefreshToken).where(RefreshToken.token_hash == hash_token(body.refresh_token)).with_for_update()
    )).scalar_one_or_none()
    if row is None:
        raise ApiError(401, "INVALID_TOKEN")
    if row.revoked_at is not None:
        # A rotated token was used again: likely stolen. Kill the whole token family.
        await db.execute(update(RefreshToken).where(RefreshToken.family_id == row.family_id,
                                                    RefreshToken.revoked_at.is_(None)).values(revoked_at=func.now()))
        await db.commit()
        raise ApiError(401, "INVALID_TOKEN")
    if row.expires_at <= datetime.now(timezone.utc):
        raise ApiError(401, "TOKEN_EXPIRED")
    user = await db.get(User, row.user_id)
    if user is None:
        raise ApiError(401, "INVALID_TOKEN")
    if not user.is_active:
        raise ApiError(403, "ACCOUNT_DISABLED")
    row.revoked_at = datetime.now(timezone.utc)
    out = await issue_tokens(db, user, family_id=row.family_id)
    await db.commit()
    return out


@router.post("/logout", status_code=204)
async def logout(body: RefreshIn, request: Request, user: CurrentUser, db: DB):
    row = (await db.execute(select(RefreshToken).where(RefreshToken.token_hash == hash_token(body.refresh_token))
                            )).scalar_one_or_none()
    if row is not None and row.user_id == user.id:
        await db.execute(update(RefreshToken).where(RefreshToken.family_id == row.family_id,
                                                    RefreshToken.revoked_at.is_(None)).values(revoked_at=func.now()))
    audit(db, "logout", f"{user.full_name} سجّل الخروج", user, ip=client_ip(request))
    await db.commit()
    return Response(status_code=204)


@router.get("/me", response_model=UserOut)
async def me(user: CurrentUser):
    return user


@router.post("/change-password", status_code=204)
async def change_password(body: ChangePasswordIn, request: Request, user: CurrentUser, db: DB):
    await enforce(f"chpw:{user.id}", 5, code="TOO_MANY_ATTEMPTS")
    if not await averify_password(user.password_hash, body.current_password):
        raise ApiError(400, "WRONG_PASSWORD")
    if not password_ok(body.new_password, user.username):
        raise ApiError(422, "WEAK_PASSWORD")
    user.password_hash = await ahash_password(body.new_password)
    await revoke_all_sessions(db, user)  # every device, including this one, must log in again
    audit(db, "password_change", f"{user.full_name} غيّر كلمة المرور", user, ip=client_ip(request))
    await db.commit()
    return Response(status_code=204)
