"""
Operational observability: secret redaction, structured JSON logging,
request correlation, in-process Prometheus metrics, and alert evaluation.

Uses only the Python standard library so the release gate adds no packages.
"""

from __future__ import annotations

import json
import logging
import re
import threading
import time
from collections import defaultdict
from contextvars import ContextVar
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request

request_id_var: ContextVar[str] = ContextVar("request_id", default="")

SENSITIVE_KEYS = frozenset({
    "password", "password_hash", "new_password", "confirm_password", "repeat_password",
    "token", "access_token", "refresh_token", "id_token", "authorization",
    "secret", "client_secret", "key_secret", "api_key", "apikey", "google_api_key",
    "jwt_secret", "jwt_secret_key", "private_key", "credential", "credentials",
    "cookie", "set-cookie", "otp", "verification_code", "razorpay_signature",
})

_REDACTED = "[REDACTED]"
_BEARER_RE = re.compile(r"(?i)\bBearer\s+[A-Za-z0-9._~+/=-]+")
_BCRYPT_RE = re.compile(r"\$2[aby]?\$\d{2}\$[./A-Za-z0-9]{53}")
_JWT_RE = re.compile(r"\beyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,}\b")
_SECRET_ASSIGN_RE = re.compile(
    r"(?i)\b(password|token|secret|api[_-]?key|authorization)\b\s*[:=]\s*['\"]?[^\s,'\"}]+"
)


def redact_text(text: str) -> str:
    text = _BEARER_RE.sub("Bearer " + _REDACTED, text)
    text = _BCRYPT_RE.sub(_REDACTED, text)
    text = _JWT_RE.sub(_REDACTED, text)
    return _SECRET_ASSIGN_RE.sub(lambda m: f"{m.group(1)}={_REDACTED}", text)


def redact(value: Any, depth: int = 0) -> Any:
    if depth > 6:
        return _REDACTED
    if isinstance(value, dict):
        out = {}
        for k, v in value.items():
            key = str(k).lower()
            if key in SENSITIVE_KEYS or any(s in key for s in ("password", "secret", "token", "api_key")):
                out[str(k)] = _REDACTED
            else:
                out[str(k)] = redact(v, depth + 1)
        return out
    if isinstance(value, (list, tuple)):
        return [redact(v, depth + 1) for v in value[:50]]
    if isinstance(value, str):
        return redact_text(value)
    return value


class RedactingFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        # Interpolate BEFORE redacting: rewriting the template first (e.g.
        # "token=%s" -> "token=[REDACTED]") would drop placeholders while
        # record.args still holds values, raising TypeError in getMessage().
        try:
            formatted = record.getMessage()
        except Exception:
            formatted = str(record.msg)
        record.msg = redact_text(formatted)
        record.args = ()
        return True


class JsonLogFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        payload: Dict[str, Any] = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": redact_text(record.getMessage()),
        }
        rid = request_id_var.get("")
        if rid:
            payload["request_id"] = rid
        if record.exc_info:
            payload["exception"] = redact_text(self.formatException(record.exc_info))
        for extra in ("method", "route", "status", "duration_ms", "environment", "release"):
            if hasattr(record, extra):
                payload[extra] = getattr(record, extra)
        return json.dumps(payload, ensure_ascii=False, default=str)


def configure_logging(environment: str = "development", log_format: str = "text", release: str = "1.0.0") -> None:
    root = logging.getLogger()
    use_json = log_format.strip().lower() == "json" or environment == "production"
    formatter: logging.Formatter
    if use_json:
        formatter = JsonLogFormatter()
    else:
        formatter = logging.Formatter(
            "%(asctime)s - %(name)s - %(levelname)s - %(message)s",
            datefmt="%Y-%m-%d %H:%M:%S",
        )
    handler = next((h for h in root.handlers if getattr(h, "_eklavya_handler", False)), None)
    if handler is None:
        handler = logging.StreamHandler()
        handler._eklavya_handler = True  # type: ignore[attr-defined]
        root.addHandler(handler)
    handler.setFormatter(formatter)
    if not any(isinstance(f, RedactingFilter) for f in handler.filters):
        handler.addFilter(RedactingFilter())
    if root.level == logging.NOTSET or root.level > logging.INFO:
        root.setLevel(logging.INFO)


_LATENCY_BUCKETS = (0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0)


class MetricsRegistry:
    """Thread-safe in-process metrics with Prometheus text exposition."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self.started_at = time.monotonic()
        self.requests: Dict[tuple, int] = defaultdict(int)
        self.latency_sum: Dict[tuple, float] = defaultdict(float)
        self.latency_buckets: Dict[tuple, int] = defaultdict(int)
        self.payment_failures: Dict[str, int] = defaultdict(int)
        self.ai_calls: Dict[tuple, int] = defaultdict(int)
        self.dependencies: Dict[str, int] = {}
        self.recent_outcomes: List[int] = []

    def record_request(self, method: str, route: str, status: int, duration: float) -> None:
        key = (method, route, status)
        with self._lock:
            self.requests[key] += 1
            self.latency_sum[(method, route)] += duration
            for b in _LATENCY_BUCKETS:
                if duration <= b:
                    self.latency_buckets[(method, route, b)] += 1
            self.recent_outcomes.append(status)
            if len(self.recent_outcomes) > 500:
                del self.recent_outcomes[:100]

    def record_payment_failure(self, reason: str) -> None:
        with self._lock:
            self.payment_failures[reason[:60]] += 1

    def record_ai_call(self, feature: str, outcome: str) -> None:
        with self._lock:
            self.ai_calls[(feature, outcome)] += 1

    def set_dependency(self, name: str, up: bool) -> None:
        with self._lock:
            self.dependencies[name] = 1 if up else 0

    def evaluate_alerts(self, readiness_ok: Optional[bool] = None) -> List[Dict[str, str]]:
        alerts: List[Dict[str, str]] = []
        with self._lock:
            deps = dict(self.dependencies)
            outcomes = list(self.recent_outcomes)
            pay_failures = sum(self.payment_failures.values())
        for dep, up in deps.items():
            if not up:
                alerts.append({"severity": "critical", "code": "DEPENDENCY_DOWN", "detail": dep})
        if readiness_ok is False and not any(a["code"] == "DEPENDENCY_DOWN" for a in alerts):
            alerts.append({"severity": "critical", "code": "READINESS_FAILING", "detail": "not_ready"})
        if len(outcomes) >= 20:
            errors = sum(1 for s in outcomes if s >= 500)
            if errors / len(outcomes) > 0.05:
                alerts.append({
                    "severity": "warning",
                    "code": "HTTP_5XX_RATE_HIGH",
                    "detail": f"{errors}/{len(outcomes)} recent requests returned 5xx",
                })
        if pay_failures >= 3:
            alerts.append({"severity": "warning", "code": "PAYMENT_FAILURES", "detail": str(pay_failures)})
        return alerts

    def render_prometheus(self, readiness_ok: Optional[bool] = None) -> str:
        lines = [
            "# HELP eklavya_uptime_seconds Process uptime in seconds.",
            "# TYPE eklavya_uptime_seconds gauge",
            f"eklavya_uptime_seconds {time.monotonic() - self.started_at:.3f}",
            "# HELP eklavya_http_requests_total HTTP requests by method, route, and status.",
            "# TYPE eklavya_http_requests_total counter",
        ]
        with self._lock:
            requests = dict(self.requests)
            sums = dict(self.latency_sum)
            buckets = dict(self.latency_buckets)
            pay = dict(self.payment_failures)
            ai = dict(self.ai_calls)
            deps = dict(self.dependencies)
        for (method, route, status), count in sorted(requests.items()):
            lines.append(f'eklavya_http_requests_total{{method="{method}",route="{route}",status="{status}"}} {count}')
        for (method, route), total in sorted(sums.items()):
            cnt = sum(v for (m, r, _), v in requests.items() if (m, r) == (method, route))
            lines.append(f'eklavya_http_request_duration_seconds_sum{{method="{method}",route="{route}"}} {total:.6f}')
            lines.append(f'eklavya_http_request_duration_seconds_count{{method="{method}",route="{route}"}} {cnt}')
            for b in _LATENCY_BUCKETS:
                lines.append(
                    f'eklavya_http_request_duration_seconds_bucket{{method="{method}",route="{route}",le="{b}"}} '
                    f'{buckets.get((method, route, b), 0)}'
                )
        lines.append("# TYPE eklavya_payment_failures_total counter")
        for reason, count in sorted(pay.items()):
            lines.append(f'eklavya_payment_failures_total{{reason="{reason}"}} {count}')
        lines.append("# TYPE eklavya_ai_requests_total counter")
        for (feature, outcome), count in sorted(ai.items()):
            lines.append(f'eklavya_ai_requests_total{{feature="{feature}",outcome="{outcome}"}} {count}')
        lines.append("# TYPE eklavya_dependency_up gauge")
        for dep, up in sorted(deps.items()):
            lines.append(f'eklavya_dependency_up{{dependency="{dep}"}} {up}')
        alerts = self.evaluate_alerts(readiness_ok)
        lines.append("# TYPE eklavya_alerts_active gauge")
        lines.append(f"eklavya_alerts_active {len(alerts)}")
        return "\n".join(lines) + "\n"


metrics = MetricsRegistry()


class ObservabilityMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        rid = getattr(request.state, "request_id", "") or ""
        token = request_id_var.set(rid)
        start = time.perf_counter()
        status_code = 500
        try:
            response = await call_next(request)
            status_code = response.status_code
            return response
        finally:
            duration = time.perf_counter() - start
            route_obj = request.scope.get("route")
            route = getattr(route_obj, "path", None) or request.url.path
            if route.startswith("/api") or route in ("/health", "/ready", "/metrics"):
                metrics.record_request(request.method, route, status_code, duration)
                path = request.url.path
                if status_code >= 400 and path.startswith("/api/payment"):
                    metrics.record_payment_failure(f"http_{status_code}")
                if path.startswith(("/api/hermes", "/api/ai", "/api/sathee")):
                    metrics.record_ai_call(route[:60], "ok" if status_code < 400 else f"http_{status_code}")
                logging.getLogger("eklavya.access").info(
                    "request completed",
                    extra={
                        "method": request.method,
                        "route": route,
                        "status": status_code,
                        "duration_ms": round(duration * 1000, 2),
                    },
                )
            request_id_var.reset(token)
