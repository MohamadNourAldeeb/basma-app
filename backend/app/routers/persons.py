import logging
import uuid

from fastapi import APIRouter, File, Query, Request, Response, UploadFile
from sqlalchemy import Select, and_, func, select
from sqlalchemy.exc import IntegrityError

from ..deps import DB, AdminUser, client_ip
from ..errors import ApiError
from ..face import enroll_gate, engine
from ..imaging import DETECT_MAX_SIDE, decode_image, delete_photo_files, limit_side, store_photo
from ..models import Group, Person, Photo
from ..schemas import (
    DuplicateWarning, Page, PersonCreateIn, PersonDetailOut, PersonOut, PersonUpdateIn, PhotoRef, PhotoUploadOut,
    Quality,
)
from ..services import audit, cosine_to_percent, invalidate, load_person, person_out, photo_counts, photo_url
from ..config import get_settings
from ..uploads import read_upload

router = APIRouter(prefix="/persons", tags=["persons"])
log = logging.getLogger("basma.persons")
MAX_PHOTOS = 5


def _escape_like(q: str) -> str:
    return q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


async def _get_person(db, person_id: uuid.UUID) -> Person:
    p = await load_person(db, person_id)
    if p is None:
        raise ApiError(404, "NOT_FOUND")
    return p


async def _check_group(db, group_id: uuid.UUID | None) -> None:
    if group_id is not None and await db.get(Group, group_id) is None:
        raise ApiError(422, "GROUP_NOT_FOUND")


async def _code_taken(db, code: str, exclude: uuid.UUID | None = None) -> bool:
    q = select(Person.id).where(func.lower(Person.code) == code.lower())
    if exclude:
        q = q.where(Person.id != exclude)
    return (await db.execute(q)).first() is not None


async def _detail(db, p: Person) -> PersonDetailOut:
    photos = (await db.execute(select(Photo.id, Photo.created_at).where(Photo.person_id == p.id)
                               .order_by(Photo.created_at))).all()
    base = person_out(p, len(photos), photos[0][0] if photos else None)
    return PersonDetailOut(**base.model_dump(),
                           photos=[PhotoRef(id=i, url=photo_url(i), created_at=c) for i, c in photos])


@router.get("", response_model=Page[PersonOut])
async def list_persons(admin: AdminUser, db: DB, q: str | None = Query(None, max_length=100),
                       group_id: uuid.UUID | None = None, single_photo: bool = False,
                       page: int = Query(1, ge=1, le=10_000), page_size: int = Query(20, ge=1, le=100)):
    stmt: Select = select(Person)
    if q and q.strip():
        like = f"%{_escape_like(q.strip().lower())}%"
        stmt = stmt.where((func.lower(Person.full_name).like(like, escape="\\"))
                          | (func.lower(Person.code).like(like, escape="\\")))
    if group_id:
        stmt = stmt.where(Person.group_id == group_id)
    if single_photo:
        one = select(Photo.person_id).group_by(Photo.person_id).having(func.count() == 1)
        stmt = stmt.where(Person.id.in_(one))
    total = (await db.execute(select(func.count()).select_from(stmt.subquery()))).scalar_one()
    persons = (await db.execute(stmt.order_by(Person.full_name, Person.id)
                                .offset((page - 1) * page_size).limit(page_size))).scalars().unique().all()
    counts = await photo_counts(db, [p.id for p in persons])
    items = [person_out(p, *counts.get(p.id, (0, None))) for p in persons]
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post("", response_model=PersonOut, status_code=201)
async def create_person(body: PersonCreateIn, request: Request, admin: AdminUser, db: DB):
    if not body.full_name or not body.code:
        raise ApiError(422, "VALIDATION_ERROR")
    await _check_group(db, body.group_id)
    if await _code_taken(db, body.code):
        raise ApiError(409, "CODE_EXISTS")
    p = Person(id=uuid.uuid4(), created_by=admin.id, match_count=0, **body.model_dump())
    db.add(p)
    audit(db, "person_create", f"{admin.full_name} أضاف شخصاً: {p.full_name}", admin, ip=client_ip(request))
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise ApiError(409, "CODE_EXISTS")
    await invalidate("cache:groups", "cache:dashboard")
    p = await _get_person(db, p.id)
    return person_out(p, 0, None)


@router.get("/{person_id}", response_model=PersonDetailOut)
async def get_person(person_id: uuid.UUID, admin: AdminUser, db: DB):
    return await _detail(db, await _get_person(db, person_id))


@router.patch("/{person_id}", response_model=PersonDetailOut)
async def update_person(person_id: uuid.UUID, body: PersonUpdateIn, request: Request, admin: AdminUser, db: DB):
    p = await _get_person(db, person_id)
    data = body.model_dump(exclude_unset=True)
    for required in ("full_name", "code"):
        if required in data and not data[required]:
            raise ApiError(422, "VALIDATION_ERROR")
    if "group_id" in data:
        await _check_group(db, data["group_id"])
    if data.get("code") and await _code_taken(db, data["code"], exclude=p.id):
        raise ApiError(409, "CODE_EXISTS")
    for k, v in data.items():
        setattr(p, k, v)
    audit(db, "person_update", f"{admin.full_name} عدّل بيانات {p.full_name}", admin, ip=client_ip(request))
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise ApiError(409, "CODE_EXISTS")
    await invalidate("cache:groups")
    return await _detail(db, await _get_person(db, person_id))


@router.delete("/{person_id}", status_code=204)
async def delete_person(person_id: uuid.UUID, request: Request, admin: AdminUser, db: DB):
    p = await _get_person(db, person_id)
    files = (await db.execute(select(Photo.file_name).where(Photo.person_id == p.id))).scalars().all()
    # Only the code goes into the permanent audit log, not the deleted person's personal data.
    audit(db, "person_delete", f"{admin.full_name} حذف شخصاً، الرقم {p.code}", admin, ip=client_ip(request))
    await db.delete(p)  # photos + embeddings cascade in the database
    await db.commit()
    for f in files:
        delete_photo_files(f)
    await invalidate("cache:groups", "cache:dashboard")
    return Response(status_code=204)


@router.post("/{person_id}/photos", response_model=PhotoUploadOut, status_code=201)
async def add_photo(person_id: uuid.UUID, request: Request, admin: AdminUser, db: DB, file: UploadFile = File(...)):
    p = await _get_person(db, person_id)
    count = (await db.execute(select(func.count()).where(Photo.person_id == p.id))).scalar_one()
    if count >= MAX_PHOTOS:
        raise ApiError(409, "PHOTO_LIMIT")
    img = limit_side(decode_image(await read_upload(file)), DETECT_MAX_SIDE)
    face = await engine.process(img, enroll_gate())
    emb = face.embedding.tolist()

    # Duplicate check: is this face already enrolled under somebody else?
    dup = None
    await db.execute(select(func.set_config("hnsw.ef_search", str(get_settings().hnsw_ef_search), True)))
    near = (await db.execute(
        select(Photo.person_id, (1 - Photo.embedding.cosine_distance(emb)).label("sim"))
        .where(Photo.person_id != p.id).order_by(Photo.embedding.cosine_distance(emb)).limit(1)
    )).first()
    if near is not None:
        pct = cosine_to_percent(float(near.sim))
        if pct >= get_settings().duplicate_percent:
            other = await db.get(Person, near.person_id)
            if other is not None:
                dup = DuplicateWarning(person_id=other.id, full_name=other.full_name, similarity=pct)

    name = store_photo(img, face.bbox)
    photo = Photo(id=uuid.uuid4(), person_id=p.id, file_name=name, embedding=emb, det_score=face.det_score,
                  face_px=face.face_px, sharpness=face.sharpness, model_name=engine.model_name, created_by=admin.id)
    db.add(photo)
    audit(db, "photo_add", f"{admin.full_name} أضاف صورة إلى {p.full_name}", admin, ip=client_ip(request))
    try:
        await db.commit()
    except Exception:
        await db.rollback()
        delete_photo_files(name)
        raise
    await invalidate("cache:dashboard")
    return PhotoUploadOut(id=photo.id, url=photo_url(photo.id),
                          quality=Quality(det_score=round(face.det_score, 3), face_px=face.face_px),
                          duplicate_warning=dup)


@router.delete("/{person_id}/photos/{photo_id}", status_code=204)
async def delete_photo(person_id: uuid.UUID, photo_id: uuid.UUID, request: Request, admin: AdminUser, db: DB):
    photo = (await db.execute(select(Photo).where(and_(Photo.id == photo_id, Photo.person_id == person_id))
                              )).scalar_one_or_none()
    if photo is None:
        raise ApiError(404, "NOT_FOUND")
    p = await _get_person(db, person_id)
    name = photo.file_name
    await db.delete(photo)
    audit(db, "photo_delete", f"{admin.full_name} حذف صورة من {p.full_name}", admin, ip=client_ip(request))
    await db.commit()
    delete_photo_files(name)
    await invalidate("cache:dashboard")
    return Response(status_code=204)
