"""Request/response models. Every request model forbids unknown fields (no mass assignment)."""
import re
import uuid
from datetime import date, datetime
from typing import Generic, Literal, TypeVar

from pydantic import BaseModel, ConfigDict, Field, field_validator

T = TypeVar("T")
Role = Literal["admin", "searcher"]
USERNAME_RE = re.compile(r"^[a-z0-9._-]{3,64}$")
PHONE_RE = re.compile(r"^[0-9+()\-\s]{3,32}$")
_CTRL = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")


def clean_text(v: str | None) -> str | None:
    if v is None:
        return None
    v = _CTRL.sub("", v).strip()
    return v


class In(BaseModel):
    model_config = ConfigDict(extra="forbid", str_max_length=2000)


class Out(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class Page(BaseModel, Generic[T]):
    items: list[T]
    total: int
    page: int
    page_size: int


# ---------- auth ----------
class LoginIn(In):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


class RefreshIn(In):
    refresh_token: str = Field(min_length=20, max_length=200)


class ChangePasswordIn(In):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=1, max_length=128)


class UserOut(Out):
    id: uuid.UUID
    username: str
    full_name: str
    role: Role
    is_active: bool


class TokenOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    user: UserOut


# ---------- users ----------
class UserAdminOut(UserOut):
    last_login_at: datetime | None
    searches_today: int = 0


class UserCreateIn(In):
    username: str = Field(min_length=3, max_length=64)
    full_name: str = Field(min_length=1, max_length=120)
    role: Role
    password: str = Field(min_length=1, max_length=128)

    @field_validator("username")
    @classmethod
    def _username(cls, v: str) -> str:
        v = v.strip().lower()
        if not USERNAME_RE.match(v):
            raise ValueError("invalid username")
        return v

    @field_validator("full_name")
    @classmethod
    def _name(cls, v: str) -> str:
        v = clean_text(v)
        if not v:
            raise ValueError("empty")
        return v


class UserUpdateIn(In):
    full_name: str | None = Field(None, min_length=1, max_length=120)
    role: Role | None = None
    is_active: bool | None = None

    _n = field_validator("full_name")(lambda cls, v: clean_text(v))


class ResetPasswordIn(In):
    new_password: str = Field(min_length=1, max_length=128)


# ---------- groups ----------
class GroupRef(Out):
    id: uuid.UUID
    name: str


class GroupOut(GroupRef):
    person_count: int = 0


class GroupIn(In):
    name: str = Field(min_length=1, max_length=80)

    @field_validator("name")
    @classmethod
    def _name(cls, v: str) -> str:
        v = clean_text(v)
        if not v:
            raise ValueError("empty")
        return v


# ---------- persons ----------
class PersonBase(In):
    @field_validator("full_name", "code", "notes", "phone", check_fields=False)
    @classmethod
    def _clean(cls, v):
        return clean_text(v)

    @field_validator("phone", check_fields=False)
    @classmethod
    def _phone(cls, v):
        if v in (None, ""):
            return None
        if not PHONE_RE.match(v):
            raise ValueError("invalid phone")
        return v

    @field_validator("birth_date", check_fields=False)
    @classmethod
    def _birth(cls, v):
        if v is not None and not (date(1900, 1, 1) <= v <= date.today()):
            raise ValueError("invalid birth date")
        return v


class PersonCreateIn(PersonBase):
    full_name: str = Field(min_length=1, max_length=120)
    code: str = Field(min_length=1, max_length=40)
    group_id: uuid.UUID | None = None
    birth_date: date | None = None
    phone: str | None = Field(None, max_length=32)
    notes: str | None = Field(None, max_length=2000)


class PersonUpdateIn(PersonBase):
    full_name: str | None = Field(None, min_length=1, max_length=120)
    code: str | None = Field(None, min_length=1, max_length=40)
    group_id: uuid.UUID | None = None
    birth_date: date | None = None
    phone: str | None = Field(None, max_length=32)
    notes: str | None = Field(None, max_length=2000)


class PhotoRef(BaseModel):
    id: uuid.UUID
    url: str
    created_at: datetime


class PersonOut(BaseModel):
    id: uuid.UUID
    full_name: str | None
    code: str | None
    group: GroupRef | None
    birth_date: date | None
    phone: str | None
    notes: str | None
    photo_count: int
    primary_photo_url: str | None
    created_at: datetime | None
    match_count: int | None
    last_matched_at: datetime | None


class PersonDetailOut(PersonOut):
    photos: list[PhotoRef]


class Quality(BaseModel):
    det_score: float
    face_px: int


class DuplicateWarning(BaseModel):
    person_id: uuid.UUID
    full_name: str
    similarity: float


class PhotoUploadOut(BaseModel):
    id: uuid.UUID
    url: str
    quality: Quality
    duplicate_warning: DuplicateWarning | None


# ---------- search ----------
class Candidate(BaseModel):
    person_id: uuid.UUID
    full_name: str | None
    similarity: float


class SearchOut(BaseModel):
    search_id: uuid.UUID
    status: Literal["match", "possible", "no_match"]
    similarity: float
    threshold: float
    strong_threshold: float
    elapsed_ms: int
    person: PersonOut | None
    matched_photo_url: str | None
    candidates: list[Candidate]


class FeedbackIn(In):
    correct: bool


class HistoryItem(BaseModel):
    search_id: uuid.UUID
    created_at: datetime
    status: str
    similarity: float | None
    person_name: str | None
    feedback: bool | None


# ---------- settings ----------
class VisibleFields(In):
    name_group: bool = True
    code_birth: bool = True
    phone: bool = True
    notes: bool = False


class SettingsOut(BaseModel):
    visible_fields: VisibleFields
    threshold: float
    strong_threshold: float


class SettingsIn(In):
    visible_fields: VisibleFields
    threshold: float = Field(ge=1, le=99)
    strong_threshold: float = Field(ge=1, le=100)


# ---------- stats / audit ----------
class DayCount(BaseModel):
    date: date
    count: int


class DashboardOut(BaseModel):
    searches_today: int
    match_rate_today: float
    persons_total: int
    avg_search_ms: float
    week: list[DayCount]
    single_photo_persons: int


AuditType = Literal[
    "search", "person_create", "person_update", "person_delete", "photo_add", "photo_delete", "user_create",
    "user_update", "settings_update", "login", "login_failed", "assistant_query", "group_change", "logout",
    "password_change",
]


class Actor(BaseModel):
    id: uuid.UUID
    full_name: str


class AuditItem(BaseModel):
    id: uuid.UUID
    created_at: datetime
    actor: Actor | None
    type: str
    summary: str
    similarity: float | None
    status: str | None


class AssistantLogIn(In):
    question: str = Field(min_length=1, max_length=2000)


class HealthOut(BaseModel):
    name: str
    version: str
    status: Literal["ok", "degraded"]
