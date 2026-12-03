"""Settings, dashboard, audit log, assistant logging, health."""
import uuid
from datetime import date, timedelta

from fastapi import APIRouter, Query, Request, Response
from sqlalchemy import func, select, text
from sqlalchemy.orm import aliased

from ..config import APP_NAME, APP_VERSION
from ..deps import DB, AdminUser, CurrentUser, client_ip
from ..errors import ApiError
from ..face import engine
from ..models import AuditLog, Person, Photo, Search
from ..ratelimit import enforce
from ..redis_client import redis
from ..schemas import (
    Actor, AssistantLogIn, AuditItem, AuditType, DashboardOut, DayCount, HealthOut, Page, SettingsIn, SettingsOut,
)
from ..services import audit, cache_get, cache_set, invalidate, load_settings, local_day_bounds, save_settings, tz

router = APIRouter(tags=["admin"])
health_router = APIRouter(tags=["health"])


# ---------- health ----------
@health_router.get("/health", response_model=HealthOut)
async def health(db: DB):
    ok = engine.ready
    try:
        await db.execute(text("SELECT 1"))
    except Exception:
        ok = False
    try:
        await redis.ping()
    except Exception:
        ok = False
    return HealthOut(name=APP_NAME, version=APP_VERSION, status="ok" if ok else "degraded")


# ---------- settings ----------
@router.get("/settings", response_model=SettingsOut)
async def get_settings_route(user: CurrentUser, db: DB):
    return await load_settings(db)


@router.put("/settings", response_model=SettingsOut)
async def put_settings(body: SettingsIn, request: Request, admin: AdminUser, db: DB):
    if body.strong_threshold <= body.threshold:
        raise ApiError(422, "VALIDATION_ERROR", "عتبة التطابق القوي يجب أن تكون أعلى من عتبة القبول.")
    await save_settings(db, body.model_dump())
    audit(db, "settings_update",
          f"{admin.full_name} عدّل الإعدادات: العتبة {body.threshold:g}%، التطابق القوي {body.strong_threshold:g}%",
          admin, ip=client_ip(request))
    await db.commit()
    await invalidate("cache:settings")
    return await load_settings(db)


# ---------- dashboard ----------
@router.get("/stats/dashboard", response_model=DashboardOut)
async def dashboard(admin: AdminUser, db: DB):
    cached = await cache_get("cache:dashboard")
    if cached:
        return cached
    start, end = local_day_bounds()
    today = (await db.execute(select(
        func.count(), func.count().filter(Search.status != "no_match"), func.avg(Search.elapsed_ms))
        .where(Search.created_at >= start, Search.created_at < end))).one()
    searches_today, matched_today, avg_ms_today = today
    avg_all = (await db.execute(select(func.avg(Search.elapsed_ms)).where(
        Search.created_at >= start - timedelta(days=7)))).scalar_one()
    week_start = start - timedelta(days=6)
    local_day = func.date(func.timezone(str(tz()), Search.created_at))
    per_day = dict((await db.execute(select(local_day, func.count())
                                     .where(Search.created_at >= week_start, Search.created_at < end)
                                     .group_by(local_day))).all())
    week = [DayCount(date=(week_start + timedelta(days=i)).date(),
                     count=per_day.get((week_start + timedelta(days=i)).date(), 0)) for i in range(7)]
    persons_total = (await db.execute(select(func.count(Person.id)))).scalar_one()
    single = (await db.execute(select(func.count()).select_from(
        select(Photo.person_id).group_by(Photo.person_id).having(func.count() == 1).subquery()))).scalar_one()
    out = DashboardOut(
        searches_today=searches_today,
        match_rate_today=round(100.0 * matched_today / searches_today, 1) if searches_today else 0.0,
        persons_total=persons_total,
        avg_search_ms=round(float(avg_ms_today or avg_all or 0), 1),
        week=week, single_photo_persons=single,
    )
    await cache_set("cache:dashboard", out.model_dump(mode="json"), 30)
    return out


# ---------- audit ----------
@router.get("/audit", response_model=Page[AuditItem])
async def audit_log(admin: AdminUser, db: DB, date_: date | None = Query(None, alias="date"),
                    user_id: uuid.UUID | None = None, type_: AuditType | None = Query(None, alias="type"),
                    page: int = Query(1, ge=1, le=10_000), page_size: int = Query(20, ge=1, le=100)):
    stmt = select(AuditLog)
    if date_:
        start, end = local_day_bounds(date_)
        stmt = stmt.where(AuditLog.created_at >= start, AuditLog.created_at < end)
    if user_id:
        stmt = stmt.where(AuditLog.actor_id == user_id)
    if type_:
        stmt = stmt.where(AuditLog.type == type_)
    total = (await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar_one()
    rows = (await db.execute(stmt.order_by(AuditLog.created_at.desc(), AuditLog.id)
                             .offset((page - 1) * page_size).limit(page_size))).scalars().unique().all()

    # Search entries get their result name at read time, so deleting a person removes it from the log view too.
    sids = [r.search_id for r in rows if r.search_id]
    names = {}
    if sids:
        P = aliased(Person)
        names = dict((await db.execute(select(Search.id, P.full_name).join(P, P.id == Search.person_id)
                                       .where(Search.id.in_(sids)))).all())
    items = []
    for r in rows:
        summary = r.summary
        if r.type == "search":
            if r.status == "no_match":
                summary += "، لا يوجد تطابق"
            elif r.search_id in names:
                summary += f"، النتيجة {names[r.search_id]}"
            else:
                summary += "، النتيجة شخص محذوف"
        items.append(AuditItem(id=r.id, created_at=r.created_at,
                               actor=Actor(id=r.actor.id, full_name=r.actor.full_name) if r.actor else None,
                               type=r.type, summary=summary, similarity=r.similarity, status=r.status))
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("/audit/assistant", status_code=204)
async def assistant_log(body: AssistantLogIn, request: Request, user: CurrentUser, db: DB):
    await enforce(f"assistant:{user.id}", 30)
    audit(db, "assistant_query", f"{user.full_name} سأل المساعد: {body.question.strip()[:500]}", user,
          ip=client_ip(request))
    await db.commit()
    return Response(status_code=204)
