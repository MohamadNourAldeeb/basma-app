import redis.asyncio as aioredis

from .config import get_settings

redis = aioredis.from_url(
    get_settings().redis_url, decode_responses=True, socket_timeout=2, socket_connect_timeout=2, health_check_interval=30
)
