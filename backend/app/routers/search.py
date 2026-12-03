import time
import uuid
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, File, Form, Query, Request, Response, UploadFile
from fastapi.responses import FileResponse
from sqlalchemy import func, select, update

from ..config import get_settings
from ..deps import DB, CurrentUser, client_ip
from ..errors import ApiError
from ..face import engine, search_gate
from ..imaging import DETECT_MAX_SIDE, decode_image, limit_side, photo_path
from ..models import Group, Person, Photo, Search
from ..ratelimit import enforce
from ..schemas import Candidate, FeedbackIn, HistoryItem, Page, SearchOut
from ..uploads import read_upload
from ..services import audit, cosine_to_percent, load_person, load_settings, person_out, photo_counts, photo_url

router = APIRouter(tags=["search"])
PHOTO_ACCESS_WINDOW = timedelta(hours=24)


def _status(pct: float, threshold: float, strong: float) -> str:
    if pct >= strong:
        return "match"
    if pct >= threshold:
        return "possible"
    return "no_match"


@router.post("/search", response_model=SearchOut)
async def search(request: Request, user: CurrentUser, db: DB, file: UploadFile = File(...),
                 group_id: uuid.UUID | None = Form(None)):
    s = get_settings()
    await enforce(f"search:{user.id}", s.rl_search_user)

    started = time.perf_counter()
    if group_id is not None and await db.get(Group, group_id) is None:
        raise ApiError(422, "GROUP_NOT_FOUND")
    img = limit_side(decode_image(await read_upload(file)), DETECT_MAX_SIDE)
    face = await engine.process(img, search_gate())
    emb = face.embedding.tolist()

    cfg = await load_settings(db)
    await db.execute(select(func.set_config("hnsw.ef_search", str(s.hnsw_ef_search), True)))
    await db.execute(select(func.set_config("hnsw.iterative_scan", "relaxed_order", True)))
    dist = Photo.embedding.cosine_distance(emb)
    stmt = select(Photo.id, Photo.person_id, (1 - dist).label("sim"))
    if group_id is not None:
        stmt = stmt.join(Person, Person.id == Photo.person_id).where(Person.group_id == group_id)
    rows = (await db.execute(stmt.order_by(dist).limit(s.search_candidate_pool))).all()

    best: dict[uuid.UUID, tuple[float, uuid.UUID]] = {}
    for photo_id, person_id, sim in rows:  # a person's score is their best photo
        if person_id not in best or sim > best[person_id][0]:
            best[person_id] = (float(sim), photo_id)
    ranked = sorted(best.items(), key=lambda kv: kv[1][0], reverse=True)

    top_pct = cosine_to_percent(ranked[0][1][0]) if ranked else 0.0
    status = _status(top_pct, cfg.threshold, cfg.strong_threshold)
    visible = None if user.role == "admin" else cfg.visible_fields

    person_payload, matched_photo, candidates = None, None, []
    top_person_id = top_photo_id = None
    if status != "no_match":
        top_person_id, (_, top_photo_id) = ranked[0]
        await db.execute(update(Person).where(Person.id == top_person_id)
                         .values(match_count=Person.match_count + 1, last_matched_at=func.now()))
        p = await load_person(db, top_person_id)
        counts = await photo_counts(db, [top_person_id])
        person_payload = person_out(p, *counts.get(top_person_id, (0, None)), visible=visible)
        matched_photo = photo_url(top_photo_id)
        others = [(pid, cosine_to_percent(sim)) for pid, (sim, _) in ranked[1:4]]
        others = [(pid, pct) for pid, pct in others if pct >= cfg.threshold]
        if others:
            names = dict((await db.execute(select(Person.id, Person.full_name)
                                           .where(Person.id.in_([o[0] for o in others])))).all())
            show_name = visible is None or visible.name_group
            candidates = [Candidate(person_id=pid, full_name=names.get(pid) if show_name else None, similarity=pct)
                          for pid, pct in others]

    elapsed = int((time.perf_counter() - started) * 1000)
    sid = uuid.uuid4()
    db.add(Search(id=sid, user_id=user.id, status=status, similarity=top_pct, person_id=top_person_id,
                  photo_id=top_photo_id, group_id=group_id, elapsed_ms=elapsed))
    await db.flush()
    audit(db, "search", f"{user.full_name} أجرى بحثاً", user, ip=client_ip(request), search_id=sid,
          similarity=top_pct, status=status)
    await db.commit()
    return SearchOut(search_id=sid, status=status, similarity=top_pct, threshold=cfg.threshold,
                     strong_threshold=cfg.strong_threshold, elapsed_ms=elapsed, person=person_payload,
                     matched_photo_url=matched_photo, candidates=candidates)


@router.post("/search/{search_id}/feedback", status_code=204)
async def feedback(search_id: uuid.UUID, body: FeedbackIn, user: CurrentUser, db: DB):
    row = await db.get(Search, search_id)
    if row is None or row.user_id != user.id:  # same 404 for "not yours" to avoid ID probing
        raise ApiError(404, "NOT_FOUND")
    row.feedback = body.correct
    await db.commit()
    return Response(status_code=204)


@router.get("/search/history", response_model=Page[HistoryItem])
async def history(user: CurrentUser, db: DB, page: int = Query(1, ge=1, le=10_000),
                  page_size: int = Query(20, ge=1, le=100)):
    cfg = await load_settings(db)
    show_name = user.role == "admin" or cfg.visible_fields.name_group
    base = select(Search).where(Search.user_id == user.id)
    total = (await db.execute(select(func.count()).select_from(base.subquery()))).scalar_one()
    rows = (await db.execute(base.order_by(Search.created_at.desc()).offset((page - 1) * page_size)
                             .limit(page_size))).scalars().all()
    items = [HistoryItem(search_id=r.id, created_at=r.created_at, status=r.status, similarity=r.similarity,
                         person_name=(r.person.full_name if (r.person and show_name and r.status != "no_match")
                                      else None),
                         feedback=r.feedback) for r in rows]
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.get("/photos/{photo_id}")
async def get_photo(photo_id: uuid.UUID, user: CurrentUser, db: DB,
                    size: str | None = Query(None, pattern="^(thumb|full)$")):
    photo = await db.get(Photo, photo_id)
    if photo is None:
        raise ApiError(404, "NOT_FOUND")
    if user.role != "admin":
        # A searcher may only see photos of a person returned to them in a recent search above the threshold.
        since = datetime.now(timezone.utc) - PHOTO_ACCESS_WINDOW
        allowed = (await db.execute(select(Search.id).where(
            Search.user_id == user.id, Search.person_id == photo.person_id, Search.status != "no_match",
            Search.created_at >= since).limit(1))).first()
        if not allowed:
            raise ApiError(404, "NOT_FOUND")
    path = photo_path(photo.file_name, thumb=(size == "thumb"))
    if not path.is_file():
        raise ApiError(404, "NOT_FOUND")
    return FileResponse(path, media_type="image/jpeg",
                        headers={"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"})
