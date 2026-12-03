import uuid

from fastapi import APIRouter, Request, Response
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

from ..deps import DB, AdminUser, client_ip
from ..errors import ApiError
from ..models import Search, User
from ..schemas import ResetPasswordIn, UserAdminOut, UserCreateIn, UserUpdateIn
from ..security import ahash_password, password_ok
from ..services import audit, local_day_bounds
from .auth import revoke_all_sessions

router = APIRouter(prefix="/users", tags=["users"])
ROLE_AR = {"admin": "مشرف", "searcher": "باحث"}


async def _get(db, user_id: uuid.UUID) -> User:
    u = await db.get(User, user_id)
    if u is None:
        raise ApiError(404, "NOT_FOUND")
    return u


async def _out(db, users: list[User]) -> list[UserAdminOut]:
    start, end = local_day_bounds()
    counts = dict((await db.execute(
        select(Search.user_id, func.count()).where(Search.created_at >= start, Search.created_at < end)
        .group_by(Search.user_id))).all())
    return [UserAdminOut(id=u.id, username=u.username, full_name=u.full_name, role=u.role, is_active=u.is_active,
                         last_login_at=u.last_login_at, searches_today=counts.get(u.id, 0)) for u in users]


@router.get("", response_model=list[UserAdminOut])
async def list_users(admin: AdminUser, db: DB):
    users = (await db.execute(select(User).order_by(User.role, User.full_name).limit(500))).scalars().all()
    return await _out(db, list(users))


@router.post("", response_model=UserAdminOut, status_code=201)
async def create_user(body: UserCreateIn, request: Request, admin: AdminUser, db: DB):
    if not password_ok(body.password, body.username):
        raise ApiError(422, "WEAK_PASSWORD")
    exists = (await db.execute(select(User.id).where(func.lower(User.username) == body.username))).first()
    if exists:
        raise ApiError(409, "USERNAME_EXISTS")
    u = User(id=uuid.uuid4(), username=body.username, full_name=body.full_name, role=body.role,
             password_hash=await ahash_password(body.password), is_active=True, token_version=0)
    db.add(u)
    audit(db, "user_create", f"{admin.full_name} أنشأ حساب {body.full_name} ({ROLE_AR[body.role]})", admin,
          ip=client_ip(request))
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise ApiError(409, "USERNAME_EXISTS")
    await db.refresh(u)
    return (await _out(db, [u]))[0]


@router.patch("/{user_id}", response_model=UserAdminOut)
async def update_user(user_id: uuid.UUID, body: UserUpdateIn, request: Request, admin: AdminUser, db: DB):
    u = await _get(db, user_id)
    data = body.model_dump(exclude_unset=True)
    if u.id == admin.id and (data.get("is_active") is False or data.get("role") not in (None, "admin")):
        raise ApiError(400, "CANNOT_CHANGE_SELF")
    changes = []
    if data.get("full_name"):
        u.full_name = data["full_name"]
        changes.append("الاسم")
    security_change = False
    if "role" in data and data["role"] and data["role"] != u.role:
        u.role = data["role"]
        changes.append(f"الدور إلى {ROLE_AR[u.role]}")
        security_change = True
    if "is_active" in data and data["is_active"] is not None and data["is_active"] != u.is_active:
        u.is_active = data["is_active"]
        changes.append("تفعيل الحساب" if u.is_active else "إيقاف الحساب")
        security_change = True
    if security_change:
        await revoke_all_sessions(db, u)
    if changes:
        audit(db, "user_update", f"{admin.full_name} عدّل حساب {u.full_name}: " + "، ".join(changes), admin,
              ip=client_ip(request))
    await db.commit()
    await db.refresh(u)
    return (await _out(db, [u]))[0]


@router.post("/{user_id}/reset-password", status_code=204)
async def reset_password(user_id: uuid.UUID, body: ResetPasswordIn, request: Request, admin: AdminUser, db: DB):
    u = await _get(db, user_id)
    if not password_ok(body.new_password, u.username):
        raise ApiError(422, "WEAK_PASSWORD")
    u.password_hash = await ahash_password(body.new_password)
    await revoke_all_sessions(db, u)
    audit(db, "user_update", f"{admin.full_name} أعاد تعيين كلمة مرور {u.full_name}", admin, ip=client_ip(request))
    await db.commit()
    return Response(status_code=204)
