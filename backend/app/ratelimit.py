"""Fixed-window rate limiting and login lockout in Redis."""
import logging
import time

from redis.exceptions import RedisError

from .errors import ApiError
from .redis_client import redis

log = logging.getLogger("basma.ratelimit")


async def hit(key: str, limit: int, window_s: int = 60) -> tuple[bool, int]:
    """Count one hit. Returns (allowed, retry_after_seconds)."""
    bucket = int(time.time() // window_s)
    k = f"rl:{key}:{bucket}"
    async with redis.pipeline(transaction=True) as p:
        p.incr(k)
        p.expire(k, window_s + 5)
        count, _ = await p.execute()
    if count > limit:
        return False, window_s - int(time.time() % window_s)
    return True, 0


async def enforce(key: str, limit: int, code: str = "RATE_LIMITED", window_s: int = 60, fail_open: bool = False) -> None:
    try:
        ok, retry = await hit(key, limit, window_s)
    except RedisError:
        if fail_open:
            log.warning("redis unavailable, rate limit %s skipped", key.split(":")[0])
            return
        raise ApiError(503, "SERVICE_UNAVAILABLE")
    if not ok:
        raise ApiError(429, code, headers={"Retry-After": str(max(retry, 1))})


# ---- login lockout per username ----
def _fail_key(username: str) -> str:
    return f"loginfail:{username.lower()}"


def _lock_key(username: str) -> str:
    return f"loginlock:{username.lower()}"


async def check_lockout(username: str) -> None:
    try:
        ttl = await redis.ttl(_lock_key(username))
    except RedisError:
        raise ApiError(503, "SERVICE_UNAVAILABLE")
    if ttl and ttl > 0:
        raise ApiError(429, "TOO_MANY_ATTEMPTS", headers={"Retry-After": str(ttl)})


async def register_failure(username: str, max_failures: int, lock_minutes: int) -> None:
    try:
        async with redis.pipeline(transaction=True) as p:
            p.incr(_fail_key(username))
            p.expire(_fail_key(username), lock_minutes * 60)
            count, _ = await p.execute()
        if count >= max_failures:
            await redis.set(_lock_key(username), "1", ex=lock_minutes * 60)
            await redis.delete(_fail_key(username))
    except RedisError:
        log.warning("redis unavailable while recording login failure")


async def clear_failures(username: str) -> None:
    try:
        await redis.delete(_fail_key(username))
    except RedisError:
        pass
