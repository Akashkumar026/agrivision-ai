from __future__ import annotations

import time
from collections import defaultdict, deque
from dataclasses import dataclass
from typing import Any


class SlidingWindowRateLimiter:
    """Per-client sliding 60-second rate limiter."""

    def __init__(self, max_requests_per_min: int = 60) -> None:
        self.max_requests = max(1, max_requests_per_min)
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def allow(self, client_key: str, now: float | None = None) -> bool:
        ts = now if now is not None else time.monotonic()
        window_start = ts - 60.0
        q = self._hits[client_key]
        while q and q[0] < window_start:
            q.popleft()
        if len(q) >= self.max_requests:
            return False
        q.append(ts)
        return True


@dataclass
class _CacheEntry:
    value: Any
    expires_at: float


class BoundedTtlCache:
    """In-memory server cache to avoid hammering external public portals."""

    def __init__(self, max_items: int = 256) -> None:
        self.max_items = max(16, max_items)
        self._store: dict[str, _CacheEntry] = {}

    def get(self, key: str, now: float | None = None) -> Any | None:
        ts = now if now is not None else time.monotonic()
        entry = self._store.get(key)
        if entry is None:
            return None
        if ts >= entry.expires_at:
            self._store.pop(key, None)
            return None
        return entry.value

    def set(self, key: str, value: Any, ttl_seconds: float, now: float | None = None) -> None:
        ts = now if now is not None else time.monotonic()
        if len(self._store) >= self.max_items:
            oldest_key = next(iter(self._store))
            self._store.pop(oldest_key, None)
        self._store[key] = _CacheEntry(value=value, expires_at=ts + ttl_seconds)
