"""
Phase 08 — SuperAdmin AI Guardrails, System Config & Runtime Enforcement tests.

Run Task 8.1 slice:
    cd Backend && ./venv_linux/bin/pytest -q tests/test_superadmin_config.py -k authority
"""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Dict

import pytest
from fastapi.testclient import TestClient

from main import app
from services import system_config_service, token_service
from utils.firebase_config import get_firestore_client


def _admin_headers() -> Dict[str, str]:
    token = token_service.generate_superadmin_access_token(
        admin_id="admin_cfg_01",
        email="admin_config@eklavya.ai",
        name="Config Admin",
    )
    return {"Authorization": f"Bearer {token}"}


def _student_headers(student_id: str) -> Dict[str, str]:
    token = token_service.generate_student_access_token(
        child_id=student_id,
        username=student_id,
        name=student_id,
    )
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


@pytest.fixture(autouse=True)
def _restore_default_system_config():
    """Ensure every test starts and ends with clean default runtime config."""
    defaults = {
        "hermes_free_daily_turns": 5,
        "hermes_premium_daily_turns": 50,
        "mastery_threshold_pct": 80.0,
        "rate_limit_per_minute": 200,
        "maintenance_mode": False,
        "concept_wall_max_locked": 3,
    }
    system_config_service.update_system_config(defaults, updated_by="test_fixture")
    yield
    system_config_service.update_system_config(defaults, updated_by="test_fixture")


class TestAuthority:
    def test_authority_hermes_cap_flip_enforced_next_request(
        self, client: TestClient, monkeypatch
    ) -> None:
        """PUT flips Hermes daily turn caps; a student at the boundary is blocked/allowed immediately."""
        from services import hermes_agent_service as has

        monkeypatch.setattr(has, "HERMES_MOCK", True)
        db = get_firestore_client()
        child_id = "stu_p8_cap_probe"
        db.collection("parents").document("parent_cfg_01").set(
            {"parent_id": "parent_cfg_01", "subscription_status": "free"}
        )
        db.collection("children").document(child_id).set(
            {"child_id": child_id, "parent_id": "parent_cfg_01", "name": "Cap Student"}
        )
        today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        usage_ref = db.collection("hermes_usage").document(f"{child_id}_{today}")
        usage_ref.set({"child_id": child_id, "date": today, "chat_turns": 2})

        # Initially cap is 5 -> student at 2 turns is allowed (increments to 3).
        r1 = client.post(
            "/api/hermes/chat",
            headers=_student_headers(child_id),
            json={"message": "Explain conservation of momentum"},
        )
        assert r1.status_code == 200, r1.text

        # Lower free cap to 3 -> student now at 3 turns must be blocked (429) on very next request.
        upd = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={"hermes_free_daily_turns": 3},
        )
        assert upd.status_code == 200, upd.text
        r2 = client.post(
            "/api/hermes/chat",
            headers=_student_headers(child_id),
            json={"message": "Next turn should hit cap"},
        )
        assert r2.status_code == 429, f"Expected 429 at new cap 3, got {r2.status_code}: {r2.text}"

        # Raise free cap to 5 -> same student at 3 turns is allowed again immediately.
        upd2 = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={"hermes_free_daily_turns": 5},
        )
        assert upd2.status_code == 200, upd2.text
        r3 = client.post(
            "/api/hermes/chat",
            headers=_student_headers(child_id),
            json={"message": "Allowed after raising cap"},
        )
        assert r3.status_code == 200, r3.text

    def test_authority_rate_limiter_honors_lowered_limit_without_restart(
        self, client: TestClient
    ) -> None:
        """Lowering `rate_limit_per_minute` takes effect immediately in RateLimitMiddleware."""
        from middleware.rate_limiter import get_rate_limiter

        rl = get_rate_limiter()
        rl.user_requests.clear()
        rl.global_requests.clear()

        upd = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={"rate_limit_per_minute": 30},
        )
        assert upd.status_code == 200, upd.text

        hdrs = _student_headers("stu_p8_rl_probe")
        statuses = [
            client.get("/api/onboarding/exams/available", headers=hdrs).status_code
            for _ in range(31)
        ]
        assert statuses[:30] == [200] * 30, f"First 30 requests should succeed: {statuses[:30]}"
        assert statuses[30] == 429, f"31st request should be throttled at limit=30: {statuses[30]}"

        # Clean up limiter state after test
        rl.user_requests.clear()
        rl.global_requests.clear()

    def test_authority_maintenance_mode_blocks_students_keeps_admin_reachable(
        self, client: TestClient
    ) -> None:
        """Maintenance mode on -> non-superadmin /api/* returns 503 + Retry-After; /ping and /health stay 200."""
        upd_on = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={"maintenance_mode": True},
        )
        assert upd_on.status_code == 200, upd_on.text

        blocked = client.get(
            "/api/onboarding/exams/available",
            headers=_student_headers("stu_p8_maint"),
        )
        assert blocked.status_code == 503, blocked.text
        assert blocked.headers.get("retry-after") == "120"
        err = blocked.json().get("error", {})
        assert err.get("code") == "MAINTENANCE_MODE"
        assert err.get("details", {}).get("retry_after_seconds") == 120

        # SuperAdmin /ping + /health + /ready stay reachable
        ping = client.get("/api/superadmin/ping", headers=_admin_headers())
        assert ping.status_code == 200, ping.text
        assert ping.json()["maintenance_mode"] is True

        health = client.get("/health")
        assert health.status_code == 200

        # Toggle maintenance mode off -> student requests recover immediately
        upd_off = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={"maintenance_mode": False},
        )
        assert upd_off.status_code == 200
        recovered = client.get(
            "/api/onboarding/exams/available",
            headers=_student_headers("stu_p8_maint"),
        )
        assert recovered.status_code == 200, recovered.text

    def test_authority_mastery_threshold_persistence_restart_and_fail_closed(
        self, client: TestClient, monkeypatch
    ) -> None:
        """Mastery threshold drives MicroTopicService; config survives restart and fails closed on outages."""
        from services.micro_topic_service import MicroTopicService

        db = get_firestore_client()
        db.collection("micro_topics").document("mt_cfg_probe").set(
            {
                "micro_topic_id": "mt_cfg_probe",
                "name": "Rotational Kinematics Probe",
                "subject": "Physics",
                "chapter": "Rotational Motion",
                "topic": "Rotational Kinematics",
                "exam_codes": ["JEE_MAIN"],
            }
        )
        db.collection("micro_states").document("stu_p8_mastery").collection("topics").document("mt_cfg_probe").delete()

        # Raise threshold to 90 -> score 85 fails
        upd = client.put(
            "/api/superadmin/system-config",
            headers=_admin_headers(),
            json={
                "mastery_threshold_pct": 90.0,
                "hermes_free_daily_turns": 9,
                "rate_limit_per_minute": 145,
            },
        )
        assert upd.status_code == 200, upd.text

        mts = MicroTopicService()
        res_fail = mts.record_quiz_attempt("stu_p8_mastery", "mt_cfg_probe", score_pct=85.0, total_questions=10)
        assert res_fail.passed is False

        # Verify Firestore `system/config` holds persisted truth and survives restart simulation
        fs_doc = db.collection("system").document("config").get()
        assert fs_doc.exists
        assert fs_doc.to_dict()["mastery_threshold_pct"] == 90.0
        assert fs_doc.to_dict()["hermes_free_daily_turns"] == 9

        rehydrated = system_config_service.reset_system_config_cache(db=db)
        assert rehydrated["mastery_threshold_pct"] == 90.0
        assert rehydrated["hermes_free_daily_turns"] == 9
        assert rehydrated["rate_limit_per_minute"] == 145

        # Fail closed when Firestore read fails: keeps last known good (9 / 90.0 / 145), never unlimited
        monkeypatch.setattr(
            system_config_service._AUTHORITY,
            "_get_db",
            lambda _db=None: (_ for _ in ()).throw(RuntimeError("simulated read failure")),
        )
        cfg_outage = system_config_service.get_system_config(max_age_seconds=0.0)
        assert cfg_outage["hermes_free_daily_turns"] == 9
        assert cfg_outage["rate_limit_per_minute"] == 145
        assert system_config_service.get_mastery_threshold_pct() == 90.0
        assert system_config_service.get_hermes_cap_for_plan(False) == 9


class TestReadSurface:
    def test_read_surface_blocks_redaction_reveal_audit_and_runtime(
        self, client: TestClient
    ) -> None:
        """Task 8.2: GET /system-config returns 4 blocks, redacted SOUL by default, audited reveal, paginated audit, live runtime."""
        import hashlib
        from services.hermes_agent_service import SOUL_PROMPT

        db = get_firestore_client()
        headers = _admin_headers()

        # Seed usage doc for today to verify runtime.hermes_turns_consumed_today reflects reality
        today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        db.collection("hermes_usage").document(f"stu_p8_runtime_{today}").set(
            {"child_id": "stu_p8_runtime", "date": today, "chat_turns": 7}
        )
        client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={"rate_limit_per_minute": 175, "hermes_free_daily_turns": 8},
        )

        res = client.get("/api/superadmin/system-config", headers=headers)
        assert res.status_code == 200, res.text
        body = res.json()

        # 1. All four required blocks present
        for block in ("config", "soul_prompt", "audit_logs", "runtime"):
            assert block in body, f"Missing block '{block}' in GET /system-config"

        # 2. SOUL prompt metadata only by default (no prompt text exposed)
        expected_sha = hashlib.sha256(SOUL_PROMPT.encode("utf-8")).hexdigest()
        sp = body["soul_prompt"]
        assert sp["length_chars"] == len(SOUL_PROMPT)
        assert sp["hash_sha256"] == expected_sha
        assert isinstance(sp["updated_at"], str) and sp["updated_at"]
        assert "text" not in sp
        assert "SOCRATIC MENTOR" not in res.text

        # 3. Runtime block reflects active config + usage today
        rt = body["runtime"]
        assert rt["hermes_turns_consumed_today"] >= 7
        assert rt["rate_limiter_current_limit"] == 175
        assert rt["maintenance_mode"] is False

        # 4. Audit logs sorted newest-first + paginated with ?audit_offset=
        audit_block = body["audit_logs"]
        assert isinstance(audit_block["total"], int)
        assert isinstance(audit_block["items"], list)
        assert len(audit_block["items"]) <= 100
        timestamps = [e.get("timestamp", "") for e in audit_block["items"]]
        assert timestamps == sorted(timestamps, reverse=True)

        if audit_block["total"] >= 2:
            page2 = client.get("/api/superadmin/system-config?audit_offset=1", headers=headers)
            assert page2.status_code == 200
            p2_items = page2.json()["audit_logs"]["items"]
            assert p2_items[0]["id"] == audit_block["items"][1]["id"]

        # 5. `?reveal=full` reveals full text AND persists a `soul_prompt.reveal` audit row
        revealed = client.get("/api/superadmin/system-config?reveal=full", headers=headers)
        assert revealed.status_code == 200, revealed.text
        rev_body = revealed.json()
        assert rev_body["soul_prompt"]["text"] == SOUL_PROMPT
        reveal_events = [
            e
            for e in rev_body["audit_logs"]["items"]
            if e.get("action") == "soul_prompt.reveal"
        ]
        assert reveal_events, "Expected soul_prompt.reveal audit row on ?reveal=full"
        assert reveal_events[0]["before_hash"] == expected_sha
        assert reveal_events[0]["after_hash"] == expected_sha


class TestWriteSurface:
    def test_write_surface_validation_concurrency_runtime_and_audit(
        self, client: TestClient
    ) -> None:
        """Task 8.3 & 8.4: range bounds (422), optimistic concurrency (409), read surface response, config.update hashes, 503 UX contract."""
        from services.superadmin_user_service import _canonical_hash

        headers = _admin_headers()

        # 1. Out-of-range checks -> 422 with structured field errors
        bad_payloads = [
            ({"hermes_free_daily_turns": 0}, "hermes_free_daily_turns"),
            ({"hermes_free_daily_turns": 501}, "hermes_free_daily_turns"),
            ({"hermes_premium_daily_turns": 0}, "hermes_premium_daily_turns"),
            ({"hermes_premium_daily_turns": 5001}, "hermes_premium_daily_turns"),
            ({"hermes_free_daily_turns": 60, "hermes_premium_daily_turns": 50}, "hermes_free_daily_turns"),
            ({"mastery_threshold_pct": 49.0}, "mastery_threshold_pct"),
            ({"mastery_threshold_pct": 101.0}, "mastery_threshold_pct"),
            ({"rate_limit_per_minute": 29}, "rate_limit_per_minute"),
            ({"rate_limit_per_minute": 5001}, "rate_limit_per_minute"),
            ({"concept_wall_max_locked": -1}, "concept_wall_max_locked"),
            ({"concept_wall_max_locked": 21}, "concept_wall_max_locked"),
        ]
        for payload, expected_field in bad_payloads:
            bad = client.put("/api/superadmin/system-config", headers=headers, json=payload)
            assert bad.status_code == 422, f"Expected 422 for {payload}, got {bad.status_code}"
            err = bad.json()["error"]
            assert err["code"] == "VALIDATION_ERROR"
            fields = [e.get("field") for e in err.get("details", {}).get("errors", [])]
            assert expected_field in fields, f"Expected field '{expected_field}' in {err}"

        # 2. Fetch current updated_at & before config
        initial = client.get("/api/superadmin/system-config", headers=headers).json()
        before_cfg = initial["config"]
        current_updated_at = before_cfg["updated_at"]

        # 3. Valid partial update at bounds with matching expected_updated_at -> 200 read surface
        put_ok = client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={
                "hermes_free_daily_turns": 10,
                "hermes_premium_daily_turns": 100,
                "mastery_threshold_pct": 85.0,
                "rate_limit_per_minute": 120,
                "concept_wall_max_locked": 5,
                "maintenance_mode": True,
                "expected_updated_at": current_updated_at,
            },
        )
        assert put_ok.status_code == 200, put_ok.text
        ok_body = put_ok.json()
        for block in ("config", "soul_prompt", "audit_logs", "runtime"):
            assert block in ok_body
        assert ok_body["config"]["hermes_free_daily_turns"] == 10
        assert ok_body["config"]["hermes_premium_daily_turns"] == 100
        assert ok_body["config"]["mastery_threshold_pct"] == 85.0
        assert ok_body["config"]["rate_limit_per_minute"] == 120
        assert ok_body["config"]["concept_wall_max_locked"] == 5
        assert ok_body["runtime"]["rate_limiter_current_limit"] == 120
        assert ok_body["runtime"]["maintenance_mode"] is True

        # 4. Audit row `config.update` has exact before/after SHA-256 hashes
        cfg_updates = [
            e
            for e in ok_body["audit_logs"]["items"]
            if e.get("action") == "config.update"
        ]
        assert cfg_updates, "Expected config.update audit row"
        latest_audit = cfg_updates[0]
        assert latest_audit["before_hash"] == _canonical_hash(before_cfg)
        assert latest_audit["after_hash"] == _canonical_hash(ok_body["config"])

        # 5. Task 8.4: Maintenance-mode 503 UX contract shape assertion
        blocked = client.get(
            "/api/onboarding/exams/available",
            headers=_student_headers("stu_p8_ux"),
        )
        assert blocked.status_code == 503
        assert blocked.headers.get("retry-after") == "120"
        m_err = blocked.json()["error"]
        assert m_err["code"] == "MAINTENANCE_MODE"
        assert isinstance(m_err["message"], str) and m_err["message"]
        assert m_err["details"]["retry_after_seconds"] == 120

        # 6. Stale expected_updated_at -> 409 CONFIG_MODIFIED
        stale = client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={"rate_limit_per_minute": 250, "expected_updated_at": current_updated_at},
        )
        assert stale.status_code == 409, stale.text
        assert stale.json()["error"]["code"] == "CONFIG_MODIFIED"

        # Reset maintenance_mode using fresh updated_at
        fresh_ts = ok_body["config"]["updated_at"]
        reset_res = client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={"maintenance_mode": False, "expected_updated_at": fresh_ts},
        )
        assert reset_res.status_code == 200, reset_res.text
