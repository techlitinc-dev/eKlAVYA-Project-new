"""
Phase 10 — Release readiness tests (GAP-036 / GAP-037).

Covers production fail-fast configuration, liveness/readiness/metrics probes,
secret redaction, and request-ID log correlation. Uses isolated synthetic env
values only — no real credentials or cloud resources.
"""

import json
import logging
import subprocess
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from core.config import DEV_DEFAULT_SUPERADMIN_HASH, load_settings, reset_settings_cache
from core.observability import JsonLogFormatter, redact, request_id_var


@pytest.fixture(autouse=True)
def _restore_settings_cache():
    yield
    reset_settings_cache()


def _hardened_prod_env(monkeypatch, tmp_path):
    cred = tmp_path / "sa.json"
    cred.write_text('{"type": "service_account", "project_id": "synthetic-test"}')
    values = {
        "ENVIRONMENT": "production",
        "TESTING_MODE": "false",
        "REPOSITORY_BACKEND": "firestore",
        "SEED_ON_STARTUP": "false",
        "DEMO_SEEDING": "false",
        "MOCK_PROVIDERS": "false",
        "JWT_SECRET": "synthetic_prod_jwt_secret_0123456789abcdef",
        "SUPERADMIN_PASSWORD_HASH": "$2b$12$abcdefghijklmnopqrstuuABCDEFGHIJKLMNOPQRSTUVWXYZ012",
        "FIREBASE_CREDENTIALS_PATH": str(cred),
        "CORS_ALLOWED_ORIGINS": "https://app.eklavya.example",
        "GOOGLE_API_KEY": "synthetic-google-key-123",
        "GEMINI_MODEL": "gemini-3.5-flash-lite",
        "RAZORPAY_KEY_ID": "rzp_live_synthetic123",
        "RAZORPAY_KEY_SECRET": "synthetic-rzp-secret-123",
    }
    for k, v in values.items():
        monkeypatch.setenv(k, v)
    monkeypatch.delenv("JWT_SECRET_KEY", raising=False)
    monkeypatch.delenv("FIREBASE_SERVICE_ACCOUNT_PATH", raising=False)
    return values


def test_production_accepts_hardened_configuration(monkeypatch, tmp_path):
    _hardened_prod_env(monkeypatch, tmp_path)
    s = load_settings()
    assert s.environment == "production"
    assert s.repository_backend == "firestore"
    assert s.cors_allowed_origins == ("https://app.eklavya.example",)


@pytest.mark.parametrize(
    "override,match",
    [
        ({"REPOSITORY_BACKEND": "memory"}, "REPOSITORY_BACKEND"),
        ({"MOCK_PROVIDERS": "true"}, "MOCK_PROVIDERS"),
        ({"SEED_ON_STARTUP": "true"}, "SEED_ON_STARTUP"),
        ({"DEMO_SEEDING": "true"}, "DEMO_SEEDING"),
        ({"TESTING_MODE": "true"}, "TESTING_MODE"),
        ({"SUPERADMIN_PASSWORD_HASH": DEV_DEFAULT_SUPERADMIN_HASH}, "SUPERADMIN_PASSWORD_HASH"),
        ({"FIREBASE_CREDENTIALS_PATH": "/nonexistent/sa.json"}, "Firebase service-account"),
        ({"CORS_ALLOWED_ORIGINS": "http://localhost:3000"}, "CORS_ALLOWED_ORIGINS"),
        ({"CORS_ALLOWED_ORIGINS": "*"}, "CORS_ALLOWED_ORIGINS"),
        ({"RAZORPAY_KEY_ID": "rzp_test_synthetic123"}, "RAZORPAY_KEY_ID"),
        ({"GOOGLE_API_KEY": "your_google_api_key"}, "GOOGLE_API_KEY"),
        ({"JWT_SECRET": "short"}, "JWT_SECRET"),
    ],
)
def test_production_fails_fast_on_unsafe_config(monkeypatch, tmp_path, override, match):
    env = _hardened_prod_env(monkeypatch, tmp_path)
    env.update(override)
    for k, v in override.items():
        monkeypatch.setenv(k, v)
    with pytest.raises(RuntimeError, match=match):
        load_settings()


def test_staging_allows_test_razorpay_but_rejects_testing_mode(monkeypatch, tmp_path):
    env = _hardened_prod_env(monkeypatch, tmp_path)
    env.update({
        "ENVIRONMENT": "staging",
        "REPOSITORY_BACKEND": "memory",
        "RAZORPAY_KEY_ID": "rzp_test_synthetic123",
    })
    for k, v in env.items():
        monkeypatch.setenv(k, v)
    assert load_settings().environment == "staging"
    monkeypatch.setenv("TESTING_MODE", "true")
    with pytest.raises(RuntimeError, match="TESTING_MODE"):
        load_settings()


def test_health_ready_and_metrics(client: TestClient, monkeypatch):
    health = client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "healthy"
    assert health.json()["version"]

    ready = client.get("/ready")
    assert ready.status_code == 200
    body = ready.json()
    assert body["status"] == "ready"
    assert body["checks"]["storage"]["ok"] is True

    metrics_res = client.get("/metrics")
    assert metrics_res.status_code == 200
    assert "eklavya_http_requests_total" in metrics_res.text
    assert "eklavya_dependency_up" in metrics_res.text

    import main as main_mod
    monkeypatch.setattr(
        main_mod,
        "_probe_dependencies",
        lambda: {"config": {"ok": True}, "storage": {"ok": False, "error": "SyntheticOutage"}},
    )
    down = client.get("/ready")
    assert down.status_code == 503
    assert down.json()["status"] == "not_ready"
    assert any(a["code"] == "DEPENDENCY_DOWN" for a in down.json()["alerts"])


def test_ready_times_out_bounded(monkeypatch):
    import time
    import main as main_mod

    def _slow():
        time.sleep(3.0)
        return {}

    monkeypatch.setattr(main_mod, "_probe_dependencies", _slow)
    with TestClient(main_mod.app) as c:
        start = time.perf_counter()
        res = c.get("/ready")
        elapsed = time.perf_counter() - start
    assert res.status_code == 503
    assert elapsed < 2.5


def test_metrics_bearer_token_enforced(client: TestClient, monkeypatch):
    monkeypatch.setenv("METRICS_BEARER_TOKEN", "synthetic-metrics-token")
    reset_settings_cache()
    assert client.get("/metrics").status_code == 401
    ok = client.get("/metrics", headers={"Authorization": "Bearer synthetic-metrics-token"})
    assert ok.status_code == 200


def test_redacting_filter_handles_percent_s_args_without_typeerror():
    from core.observability import RedactingFilter

    logger = logging.getLogger("test.redact.percent")
    logger.setLevel(logging.INFO)
    logger.propagate = False
    records = []

    class _Capture(logging.Handler):
        def emit(self, record):
            records.append(record.getMessage())

    handler = _Capture()
    handler.addFilter(RedactingFilter())
    logger.addHandler(handler)
    try:
        logger.warning(
            "Parent identity mismatch: token=%s query=%s",
            "parent_demo_eklavya",
            "parent_someone_else",
        )
    finally:
        logger.removeHandler(handler)
    assert records == ["Parent identity mismatch: token=[REDACTED] query=parent_someone_else"]


def test_redaction_and_request_id_log_correlation(client: TestClient, caplog):
    raw_jwt = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcdefghijklmnop"
    cleaned = redact({
        "password": "PlainPass123!",
        "nested": {"authorization": f"Bearer {raw_jwt}"},
        "note": f"hash=$2b$12$xaGSvIezWdLZjtmp5lXAGOrnr28mXIb00SkaA.4VFZe97VQ6URR26",
    })
    assert cleaned["password"] == "[REDACTED]"
    assert cleaned["nested"]["authorization"] == "[REDACTED]"
    assert "$2b$12$" not in cleaned["note"]

    formatter = JsonLogFormatter()
    token = request_id_var.set("req-phase10-json")
    try:
        record = logging.LogRecord("test", logging.INFO, __file__, 1, "token=%s", (raw_jwt,), None)
        payload = json.loads(formatter.format(record))
    finally:
        request_id_var.reset(token)
    assert payload["request_id"] == "req-phase10-json"
    assert raw_jwt not in payload["message"]

    with caplog.at_level(logging.INFO, logger="eklavya.access"):
        res = client.get("/health", headers={
            "X-Request-Id": "req-phase10-123",
            "Authorization": f"Bearer {raw_jwt}",
        })
    assert res.status_code == 200
    assert res.headers["X-Request-Id"] == "req-phase10-123"
    assert any(getattr(r, "route", None) == "/health" for r in caplog.records)
    assert raw_jwt not in caplog.text


def _load_ops_module(name: str):
    import importlib.util

    root = Path(__file__).resolve().parents[2]
    spec = importlib.util.spec_from_file_location(name, root / "scripts" / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _seed_backup_source():
    from utils.firebase_config import InMemoryFirestoreClient

    db = InMemoryFirestoreClient(snapshot=None)
    db.collection("parents").document("p1").set({"email": "p1@example.com"})
    db.collection("children").document("c1").set({"parent_id": "p1", "name": "Child One"})
    db.collection("diagnostic_tests").document("t1").set({"student_id": "c1", "status": "completed"})
    db.collection("analytics_reports").document("a1").set({"student_id": "c1", "test_id": "t1"})
    db.collection("schedules").document("s1").set({"student_id": "c1"})
    db.collection("schedules").document("s1").collection("progress").document("d1").set({"day": 1})
    return db


def test_backup_and_isolated_restore_drill_reconciles_records(tmp_path, monkeypatch):
    backup_mod = _load_ops_module("backup_data")
    restore_mod = _load_ops_module("restore_drill")
    db = _seed_backup_source()

    upload = tmp_path / "uploads"
    upload.mkdir()
    (upload / "scan1.txt").write_text("synthetic scan payload")
    static = tmp_path / "data"
    static.mkdir()
    (static / "syllabus.json").write_text('{"exam": "JEE_MAIN"}')

    monkeypatch.setenv("JWT_SECRET", "super-secret-value-that-must-not-leak")
    monkeypatch.setenv("RAZORPAY_KEY_SECRET", "rzp-secret-must-not-leak")
    summary = backup_mod.redacted_config_summary()
    assert "super-secret-value-that-must-not-leak" not in json.dumps(summary)
    assert "rzp-secret-must-not-leak" not in json.dumps(summary)

    backup_dir = backup_mod.create_backup(
        tmp_path / "backups", db, "memory", upload_dirs=[upload], static_dirs=[static], source_label="unit-test"
    )
    report_path = tmp_path / "qa" / "restore_drill_report.json"
    report = restore_mod.run_restore_drill(backup_dir, report_path)
    assert report["status"] == "PASS"
    assert report["restored_documents"] == 6
    assert report["collection_counts"]["schedules/s1/progress"] == 1
    assert report["rto_seconds"] >= 0
    assert json.loads(report_path.read_text())["backup_id"] == backup_dir.name


def test_restore_drill_detects_tampering_and_orphans(tmp_path):
    backup_mod = _load_ops_module("backup_data")
    restore_mod = _load_ops_module("restore_drill")
    db = _seed_backup_source()
    backup_dir = backup_mod.create_backup(tmp_path / "backups", db, "memory")

    target = backup_dir / "firestore" / "parents.jsonl"
    original = target.read_text()
    target.write_text(original + "\n")
    with pytest.raises(ValueError, match="integrity check failed"):
        restore_mod.run_restore_drill(backup_dir)
    target.write_text(original)

    db.collection("children").document("orphan").set({"parent_id": "missing_parent"})
    orphan_backup = backup_mod.create_backup(tmp_path / "backups", db, "memory")
    with pytest.raises(ValueError, match="orphan children"):
        restore_mod.run_restore_drill(orphan_backup)


def test_alert_rules_fire_on_induced_faults():
    from core.observability import MetricsRegistry

    reg = MetricsRegistry()
    reg.set_dependency("storage", False)
    assert any(a["code"] == "DEPENDENCY_DOWN" for a in reg.evaluate_alerts())

    reg = MetricsRegistry()
    for _ in range(19):
        reg.record_request("GET", "/api/x", 200, 0.01)
    for _ in range(2):
        reg.record_request("GET", "/api/x", 500, 0.01)
    for _ in range(3):
        reg.record_payment_failure("http_402")
    codes = {a["code"] for a in reg.evaluate_alerts(readiness_ok=True)}
    assert "HTTP_5XX_RATE_HIGH" in codes
    assert "PAYMENT_FAILURES" in codes


def test_production_deploy_and_rollback_require_explicit_approval():
    root = Path(__file__).resolve().parents[2]
    env = {"PATH": "/usr/bin:/bin"}
    dep = subprocess.run(
        ["bash", str(root / "scripts/deploy_staging.sh"), "--target", "production", "--version", "v1"],
        env=env, capture_output=True, text=True,
    )
    assert dep.returncode == 1
    assert "Refusing production deploy" in dep.stderr

    rb = subprocess.run(
        ["bash", str(root / "scripts/rollback.sh"), "--target", "production", "--to", "v1"],
        env=env, capture_output=True, text=True,
    )
    assert rb.returncode == 1
    assert "Refusing production rollback" in rb.stderr
