"""Application settings, read from environment variables (see .env.example)."""
from functools import lru_cache
from typing import Literal

from pydantic import Field, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

APP_NAME = "Basma API"
APP_VERSION = "1.0.0"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=None, extra="ignore", case_sensitive=False)

    env: Literal["development", "production", "test"] = "production"

    database_url: str = Field(..., description="postgresql+asyncpg://user:pass@host:5432/db")
    redis_url: str = Field(..., description="redis://:password@host:6379/0")

    jwt_secret: str = Field(..., min_length=32)
    access_token_minutes: int = Field(15, ge=1, le=120)
    refresh_token_days: int = Field(14, ge=1, le=90)

    # Face model
    model_name: str = "buffalo_l"
    model_root: str = "/models"
    det_size: int = Field(640, ge=160, le=1280)
    use_gpu: bool = False
    inference_threads: int = Field(2, ge=1, le=32)

    # Storage & uploads
    media_root: str = "/data/photos"
    max_upload_mb: int = Field(8, ge=1, le=32)
    stored_image_max_side: int = Field(1280, ge=320, le=4096)

    # Enrollment quality gate
    enroll_min_face_px: int = 80
    enroll_min_det_score: float = 0.70
    enroll_min_sharpness: float = 40.0
    enroll_max_yaw: float = 0.55   # |nose offset| / eye distance; ~0.55 ≈ 35°
    enroll_max_pitch: float = 0.55
    # Search quality gate (more lenient)
    search_min_face_px: int = 40
    search_min_sharpness: float = 15.0
    search_max_yaw: float = 0.85
    search_max_pitch: float = 0.8
    multiple_face_ratio: float = 0.35  # a 2nd face larger than this * largest face area counts as "another face"

    # Similarity
    # cosine -> percent calibration anchors "cos:percent,cos:percent,..." (provisional, run scripts/evaluate_models.py)
    calibration: str = "-1:0,0.10:10,0.25:40,0.35:55,0.50:80,0.65:94,0.80:99,1:100"
    duplicate_percent: float = Field(70.0, ge=0, le=100)
    search_candidate_pool: int = Field(50, ge=5, le=500)
    hnsw_ef_search: int = Field(100, ge=10, le=1000)

    # Rate limits (per minute)
    rl_login_ip: int = 5
    rl_login_user_failures: int = 5
    login_lockout_minutes: int = 15
    rl_search_user: int = 30
    rl_global_ip: int = 300

    # HTTP
    cors_origins: str = ""  # comma separated; empty = CORS disabled
    expose_docs: bool = False
    app_timezone: str = "Asia/Damascus"

    # Bootstrap admin (only used when the users table is empty)
    initial_admin_username: str | None = None
    initial_admin_password: str | None = None
    initial_admin_full_name: str = "مدير النظام"

    @field_validator("jwt_secret")
    @classmethod
    def _secret_strength(cls, v: str) -> str:
        weak = {"change-me", "changeme", "secret", "please-change-me"}
        if v.lower() in weak or len(set(v)) < 10:
            raise ValueError("JWT_SECRET is too weak")
        return v

    @model_validator(mode="after")
    def _check(self):
        self.calibration_points()  # validate early
        return self

    def calibration_points(self) -> list[tuple[float, float]]:
        pts = []
        for part in self.calibration.split(","):
            c, p = part.split(":")
            pts.append((float(c), float(p)))
        pts.sort()
        if len(pts) < 2 or any(b[1] < a[1] for a, b in zip(pts, pts[1:])):
            raise ValueError("CALIBRATION must be increasing cos:percent pairs")
        return pts

    @property
    def max_upload_bytes(self) -> int:
        return self.max_upload_mb * 1024 * 1024

    @property
    def cors_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
