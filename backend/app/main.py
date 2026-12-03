import logging
from contextlib import asynccontextmanager

import anyio
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import APP_NAME, APP_VERSION, get_settings
from .db import engine as db_engine
from .errors import install_error_handlers
from .face import configure_threads, engine as face_engine
from .middleware import BodySizeLimit, GlobalRateLimit, SecurityHeaders
from .routers import admin, auth, groups, persons, search, users

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
log = logging.getLogger("basma")
settings = get_settings()


@asynccontextmanager
async def lifespan(app: FastAPI):
    configure_threads()
    if settings.env != "test":
        await anyio.to_thread.run_sync(face_engine.load)
    yield
    await db_engine.dispose()


docs = settings.expose_docs or settings.env == "development"
app = FastAPI(
    title=APP_NAME, version=APP_VERSION, lifespan=lifespan,
    docs_url="/docs" if docs else None, redoc_url=None, openapi_url="/openapi.json" if docs else None,
)
install_error_handlers(app)

API = "/api/v1"
app.include_router(admin.health_router)                 # /health (for simple probes)
app.include_router(admin.health_router, prefix=API)     # /api/v1/health (used by the app)
for r in (auth.router, users.router, groups.router, persons.router, search.router, admin.router):
    app.include_router(r, prefix=API)

# Middleware order: last added runs first.
if settings.cors_list:
    app.add_middleware(CORSMiddleware, allow_origins=settings.cors_list, allow_methods=["GET", "POST", "PUT",
                       "PATCH", "DELETE"], allow_headers=["Authorization", "Content-Type"], allow_credentials=False)
app.add_middleware(BodySizeLimit, max_bytes=settings.max_upload_bytes + 256 * 1024)
app.add_middleware(GlobalRateLimit)
app.add_middleware(SecurityHeaders, docs_enabled=docs)
