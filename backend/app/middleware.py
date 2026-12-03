"""Pure-ASGI middlewares: body size cap, global per-IP rate limit, security headers, access log without PII."""
import logging
import time
import uuid

from .config import get_settings
from .errors import error_response
from .ratelimit import hit

log = logging.getLogger("basma.access")

SECURITY_HEADERS = [
    (b"x-content-type-options", b"nosniff"),
    (b"x-frame-options", b"DENY"),
    (b"referrer-policy", b"no-referrer"),
    (b"permissions-policy", b"camera=(), microphone=(), geolocation=()"),
    (b"cross-origin-opener-policy", b"same-origin"),
    (b"cross-origin-resource-policy", b"same-origin"),
]
API_CSP = (b"content-security-policy", b"default-src 'none'; frame-ancestors 'none'")


class BodySizeLimit:
    def __init__(self, app, max_bytes: int):
        self.app, self.max_bytes = app, max_bytes

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        for k, v in scope.get("headers", []):
            if k == b"content-length":
                try:
                    if int(v) > self.max_bytes:
                        return await error_response(413, "PAYLOAD_TOO_LARGE")(scope, receive, send)
                except ValueError:
                    return await error_response(400, "VALIDATION_ERROR")(scope, receive, send)
        received = 0

        async def limited_receive():
            nonlocal received
            msg = await receive()
            if msg["type"] == "http.request":
                received += len(msg.get("body", b""))
                if received > self.max_bytes:
                    raise _TooLarge()
            return msg

        try:
            await self.app(scope, limited_receive, send)
        except _TooLarge:
            await error_response(413, "PAYLOAD_TOO_LARGE")(scope, receive, send)


class _TooLarge(Exception):
    pass


class GlobalRateLimit:
    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http" or scope["path"].endswith("/health"):
            return await self.app(scope, receive, send)
        ip = (scope.get("client") or ("unknown", 0))[0]
        try:
            ok, retry = await hit(f"ip:{ip}", get_settings().rl_global_ip)
        except Exception:  # Redis down: do not take the whole API down with it
            ok, retry = True, 0
        if not ok:
            return await error_response(429, "RATE_LIMITED", headers={"Retry-After": str(max(retry, 1))})(
                scope, receive, send)
        await self.app(scope, receive, send)


class SecurityHeaders:
    def __init__(self, app, docs_enabled: bool):
        self.app, self.docs_enabled = app, docs_enabled

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        path = scope["path"]
        is_docs = self.docs_enabled and (path.startswith("/docs") or path.startswith("/redoc"))
        rid = uuid.uuid4().hex[:12]
        start = time.perf_counter()
        status_holder = {}

        async def send_wrapper(message):
            if message["type"] == "http.response.start":
                status_holder["s"] = message["status"]
                headers = [h for h in message.get("headers", []) if h[0].lower() != b"server"]
                names = {h[0].lower() for h in headers}
                headers += [h for h in SECURITY_HEADERS if h[0] not in names]
                if not is_docs:
                    headers.append(API_CSP)
                if b"cache-control" not in names:
                    headers.append((b"cache-control", b"no-store"))
                headers.append((b"x-request-id", rid.encode()))
                message["headers"] = headers
            await send(message)

        try:
            await self.app(scope, receive, send_wrapper)
        finally:
            # method, path template-ish and status only: no query strings, bodies, tokens or PII
            log.info("%s %s %s %s %.0fms", rid, scope.get("method"), path, status_holder.get("s", "-"),
                     (time.perf_counter() - start) * 1000)
