import uuid

from fastapi import APIRouter, Request, Response
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

from ..deps import DB, AdminUser, CurrentUser, client_ip
from ..errors import ApiError
from ..models import Group, Person
from ..schemas import GroupIn, GroupOut
from ..services import audit, cache_get, cache_set, invalidate

router = APIRouter(prefix="/groups", tags=["groups"])
CACHE_KEY = "cache:groups"


async def invalidate_groups() -> None:
    await invalidate(CACHE_KEY, "cache:dashboard")


@router.get("", response_model=list[GroupOut])
async def list_groups(user: CurrentUser, db: DB):
    cached = await cache_get(CACHE_KEY)
    if cached is not None:
        return cached
    rows = (await db.execute(
        select(Group.id, Group.name, func.count(Person.id))
        .outerjoin(Person, Person.group_id == Group.id).group_by(Group.id).order_by(Group.name)
    )).all()
    out = [GroupOut(id=i, name=n, person_count=c).model_dump(mode="json") for i, n, c in rows]
    await cache_set(CACHE_KEY, out, 60)
    return out


async def _name_taken(db, name: str, exclude: uuid.UUID | None = None) -> bool:
    q = select(Group.id).where(func.lower(Group.name) == name.lower())
    if exclude:
        q = q.where(Group.id != exclude)
    return (await db.execute(q)).first() is not None


@router.post("", response_model=GroupOut, status_code=201)
async def create_group(body: GroupIn, request: Request, admin: AdminUser, db: DB):
    if await _name_taken(db, body.name):
        raise ApiError(409, "GROUP_EXISTS")
    g = Group(id=uuid.uuid4(), name=body.name)
    db.add(g)
    audit(db, "group_change", f"{admin.full_name} أنشأ مجموعة {body.name}", admin, ip=client_ip(request))
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise ApiError(409, "GROUP_EXISTS")
    await invalidate_groups()
    return GroupOut(id=g.id, name=g.name, person_count=0)


@router.patch("/{group_id}", response_model=GroupOut)
async def rename_group(group_id: uuid.UUID, body: GroupIn, request: Request, admin: AdminUser, db: DB):
    g = await db.get(Group, group_id)
    if g is None:
        raise ApiError(404, "NOT_FOUND")
    if await _name_taken(db, body.name, exclude=g.id):
        raise ApiError(409, "GROUP_EXISTS")
    old = g.name
    g.name = body.name
    audit(db, "group_change", f"{admin.full_name} غيّر اسم مجموعة {old} إلى {body.name}", admin, ip=client_ip(request))
    await db.commit()
    await invalidate_groups()
    count = (await db.execute(select(func.count()).where(Person.group_id == g.id))).scalar_one()
    return GroupOut(id=g.id, name=g.name, person_count=count)


@router.delete("/{group_id}", status_code=204)
async def delete_group(group_id: uuid.UUID, request: Request, admin: AdminUser, db: DB):
    g = await db.get(Group, group_id)
    if g is None:
        raise ApiError(404, "NOT_FOUND")
    audit(db, "group_change", f"{admin.full_name} حذف مجموعة {g.name}", admin, ip=client_ip(request))
    await db.delete(g)  # persons keep existing, their group becomes null (ON DELETE SET NULL)
    await db.commit()
    await invalidate_groups()
    return Response(status_code=204)
