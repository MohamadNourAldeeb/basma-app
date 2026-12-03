"""Shared helpers: app settings (Redis-cached), audit log, similarity calibration, person serialisation."""
import json
import logging
import uuid
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import numpy as np
from redis.exceptions import RedisError
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import aggregate_order_by
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import joinedload

from .config import get_settings
from .models import AppSetting, AuditLog, Person, Photo, User
from .redis_client import redis
from .schemas import GroupRef, PersonOut, SettingsOut, VisibleFields

log = logging.getLogger("basma.services")
API = "/api/v1"

DEFAULT_SETTINGS = {
    "visible_fields": VisibleFields().model_dump(),
    "threshold": 55.0,
    "strong_threshold": 80.0,
}
_SETTINGS_KEY = "cache:settings"


# ---------- settings ----------
async def load_settings(db: AsyncSession) -> SettingsOut:
    try:
        cached = await redis.get(_SETTINGS_KEY)
        if cached:
            return SettingsOut.model_validate_json(cached)
    except RedisError:
        pass
    row = await db.get(AppSetting, "app")
    data = {**DEFAULT_SETTINGS, **(row.value if row else {})}
    out = SettingsOut.model_validate(data)
    try:
        await redis.set(_SETTINGS_KEY, out.model_dump_json(), ex=60)
    except RedisError:
        pass
    return out


async def save_settings(db: AsyncSession, value: dict) -> None:
    row = await db.get(AppSetting, "app")
    if row is None:
        db.add(AppSetting(key="app", value=value))
    else:
        row.value = value
    await db.flush()


async def invalidate(*keys: str) -> None:
    try:
        await redis.delete(*keys)
    except RedisError:
        log.warning("redis unavailable; cache invalidation skipped")


async def cache_get(key: str):
    try:
        v = await redis.get(key)
        return json.loads(v) if v else None
    except RedisError:
        return None


async def cache_set(key: str, value, ttl: int) -> None:
    try:
        await redis.set(key, json.dumps(value, default=str), ex=ttl)
    except RedisError:
        pass


# ---------- audit ----------
def audit(db: AsyncSession, type_: str, summary: str, actor: User | None = None, *, ip: str | None = None,
          search_id: uuid.UUID | None = None, similarity: float | None = None, status: str | None = None,
          actor_id: uuid.UUID | None = None) -> None:
    db.add(AuditLog(
        id=uuid.uuid4(), actor_id=actor.id if actor else actor_id, type=type_, summary=summary[:600],
        search_id=search_id, similarity=similarity, status=status, ip=ip,
    ))


# ---------- similarity ----------
def cosine_to_percent(cos: float) -> float:
    pts = get_settings().calibration_points()
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return round(float(np.interp(cos, xs, ys)), 1)


# ---------- time ----------
def tz() -> ZoneInfo:
    return ZoneInfo(get_settings().app_timezone)


def local_day_bounds(day=None) -> tuple[datetime, datetime]:
    now = datetime.now(tz())
    d = day or now.date()
    start = datetime(d.year, d.month, d.day, tzinfo=tz())
    return start, start + timedelta(days=1)


# ---------- persons ----------
def photo_url(photo_id: uuid.UUID, thumb: bool = False) -> str:
    return f"{API}/photos/{photo_id}" + ("?size=thumb" if thumb else "")


async def photo_counts(db: AsyncSession, person_ids: list[uuid.UUID]) -> dict[uuid.UUID, tuple[int, uuid.UUID | None]]:
    """person_id -> (photo_count, first_photo_id) in one query (no N+1)."""
    if not person_ids:
        return {}
    rows = await db.execute(
        select(Photo.person_id, func.count(Photo.id),
               func.array_agg(aggregate_order_by(Photo.id, Photo.created_at)))
        .where(Photo.person_id.in_(person_ids)).group_by(Photo.person_id)
    )
    return {pid: (cnt, ids[0] if ids else None) for pid, cnt, ids in rows.all()}


def person_out(p: Person, count: int, first_photo: uuid.UUID | None, visible: VisibleFields | None = None) -> PersonOut:
    """visible=None means full admin view; otherwise searcher view filtered server-side."""
    out = PersonOut(
        id=p.id, full_name=p.full_name, code=p.code,
        group=GroupRef(id=p.group.id, name=p.group.name) if p.group else None,
        birth_date=p.birth_date, phone=p.phone, notes=p.notes, photo_count=count,
        primary_photo_url=photo_url(first_photo, thumb=True) if first_photo else None,
        created_at=p.created_at, match_count=p.match_count, last_matched_at=p.last_matched_at,
    )
    if visible is None:
        return out
    if not visible.name_group:
        out.full_name = None
        out.group = None
    if not visible.code_birth:
        out.code = None
        out.birth_date = None
    if not visible.phone:
        out.phone = None
    if not visible.notes:
        out.notes = None
    # admin-only bookkeeping is never shown to searchers
    out.created_at = None
    out.match_count = None
    out.last_matched_at = None
    return out


async def load_person(db: AsyncSession, person_id: uuid.UUID) -> Person | None:
    """Fresh load with the group eagerly joined (async sessions cannot lazy-load)."""
    return (await db.execute(
        select(Person).options(joinedload(Person.group)).where(Person.id == person_id)
        .execution_options(populate_existing=True)
    )).scalar_one_or_none()
