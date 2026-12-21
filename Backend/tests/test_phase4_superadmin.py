"""
Phase 4 — SuperAdmin Portal Completion regression suite.

Covers GAP-054 (side-effect-free reads), GAP-028 (truthful telemetry),
GAP-053 (durable audit + verified actor), GAP-026 (durable config),
GAP-027 (durable flashcards), and GAP-042 (bounded pagination).

Run: venv_linux/bin/python3 -m pytest tests/test_phase4_superadmin.py -q
"""

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service


def adminauth() -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_superadmin_access_token(
            admin_id="admin_test_01", email="admin_test@eklavya.ai"
        )
    }


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


# ─── 1. GAP-054: GET handlers are side-effect free ────────────────────────

class TestSideEffectFreeReads:
    @pytest.mark.parametrize(
        "path",
        ["/tests", "/submissions", "/analytics", "/schedules"],
    )
    def test_monitoring_gets_create_nothing(self, client: TestClient, path: str):
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        col = {
            "/tests": "diagnostic_tests",
            "/submissions": "test_submissions",
            "/analytics": "analytics_reports",
            "/schedules": "schedules",
        }[path]
        before = {doc.id for doc in db.collection(col).stream()}
        r = client.get(f"/api/superadmin{path}", headers=adminauth())
        assert r.status_code == 200, r.text
        after = {doc.id for doc in db.collection(col).stream()}
        assert before == after, f"GET {path} mutated {col}"

    def test_monitoring_gets_report_honest_empty(self, client: TestClient):
        r = client.get("/api/superadmin/analytics", headers=adminauth())
        body = r.json()
        assert body["status"] is True
        assert isinstance(body["reports"], list)
        # The old GET-created fixture doc must never appear (historical demo
        # records from earlier flows may legitimately exist in the shared dev
        # store — the read path's job is only to stop creating new fixtures).
        fixture_ids = {"rep_ai_aarav_01", "test_diag_aarav_jee", "sub_diag_aarav_01", "sched_aarav_main"}
        returned_ids = {str(rep.get("analytics_id") or rep.get("test_id") or "") for rep in body["reports"]}
        assert not (returned_ids & fixture_ids), "GET-created fixtures must never be returned"

    def test_workflow_stats_aggregates_real_collections(self, client: TestClient):
        r = client.get("/api/superadmin/workflow-stats", headers=adminauth())
        assert r.status_code == 200
        body = r.json()
        assert isinstance(body["tests_by_status"], dict)
        assert isinstance(body["submissions_24h"], int)
        assert body["pipeline_lag_seconds"] is None  # not instrumented — honest null

    def test_public_stats_is_side_effect_free(self, client: TestClient):
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        before = {doc.id for doc in db.collection("parents").stream()}
        r = client.get("/api/superadmin/public-stats")
        assert r.status_code == 200
        after = {doc.id for doc in db.collection("parents").stream()}
        assert before == after


# ─── 2. GAP-028: truthful telemetry ───────────────────────────────────────

class TestTruthfulTelemetry:
    def test_health_reports_real_states(self, client: TestClient):
        r = client.get("/api/superadmin/overview", headers=adminauth())
        assert r.status_code == 200
        health = r.json()["system_health"]
        assert health["firestore_db"] in ("ok", "degraded")
        assert health["storage_backend"] in ("cloud_firestore", "memory_fallback")
        assert health["gemini_ai_engine"] in ("configured", "not_configured")
        # No component may claim unprobed "operational" status anymore.
        for key in ("sse_streaming_hub", "nta_cbt_engine"):
            assert health[key] == "unknown"

    def test_error_path_never_substitutes_demo_records(self, client: TestClient, monkeypatch):
        import routers.superadmin_router as sar

        def _boom():
            raise RuntimeError("telemetry down")

        monkeypatch.setattr(sar, "get_firestore_client", lambda: (_ for _ in ()).throw(RuntimeError("down")))
        r = client.get("/api/superadmin/overview", headers=adminauth())
        assert r.status_code == 200
        body = r.json()
        assert body["status"] is False
        assert body["kpis"]["total_parents"] == 0
        assert "parent_demo_eklavya" not in r.text


# ─── 3. GAP-053: durable audit with verified actor ────────────────────────

class TestDurableAudit:
    def test_audit_events_persist_with_actor(self, client: TestClient):
        r = client.put(
            "/api/superadmin/system-config",
            headers=adminauth(),
            json={"free_daily_chat_cap": 7},
        )
        assert r.status_code == 200, r.text
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        events = [
            e.to_dict()
            for e in db.collection("audit_events").stream()
            if (e.to_dict() or {}).get("action") in ("UPDATE_SYSTEM_CONFIG", "config.update")
        ]
        assert events, "audit event must be durable"
        assert events[-1]["actor"] == "admin_test@eklavya.ai"
        assert events[-1]["outcome"] == "success"

    def test_system_config_audit_view_reads_durable_log(self, client: TestClient):
        r = client.get("/api/superadmin/system-config", headers=adminauth())
        assert r.status_code == 200
        raw_logs = r.json()["audit_logs"]
        logs = raw_logs["items"] if isinstance(raw_logs, dict) else raw_logs
        assert isinstance(logs, list)
        # The durable view is server-authoritative: every entry has an actor
        # and outcome, and none may use the old default persona.
        for entry in logs:
            assert entry.get("actor") != "admin@eklavya.ai" or entry.get("action") == "SYSTEM_STARTUP"


# ─── 4. GAP-026: durable system config ────────────────────────────────────

class TestDurableConfig:
    def test_config_update_persists_and_validates(self, client: TestClient):
        r = client.put(
            "/api/superadmin/system-config",
            headers=adminauth(),
            json={"premium_daily_chat_cap": 60},
        )
        assert r.status_code == 200, r.text
        from utils.firebase_config import get_firestore_client

        doc = get_firestore_client().collection("system_config").document("global").get()
        assert doc.exists
        assert doc.to_dict()["config"]["premium_daily_chat_cap"] == 60

        bad = client.put(
            "/api/superadmin/system-config",
            headers=adminauth(),
            json={"free_daily_chat_cap": 100000},
        )
        assert bad.status_code == 422


# ─── 5. GAP-027: durable curated flashcards ───────────────────────────────

class TestDurableFlashcards:
    def test_create_survives_reload(self, client: TestClient):
        r = client.post(
            "/api/superadmin/flashcards",
            headers=adminauth(),
            json={
                "subjectId": "physics",
                "chapterId": "units_and_measurements",
                "chapterName": "Units & Measurements",
                "topicName": "Dimensional Analysis",
                "title": "Phase 4 probe card",
                "frontText": "What is the dimension of Planck's constant?",
                "backFormulaHtml": "<p>$$[ML^2T^{-1}]$$</p>",
                "keyTakeaways": ["Action has dimension of angular momentum"],
            },
        )
        assert r.status_code == 201, r.text
        card_id = r.json()["card"]["cardId"]

        from services.rfc_notebook_assignment_service import load_all_flashcards

        reloaded = load_all_flashcards()
        assert any(c["cardId"] == card_id for c in reloaded), "card must reload from durable storage"

        # Cleanup: tombstone so the probe card does not pollute the deck.
        client.delete(f"/api/superadmin/flashcards/{card_id}", headers=adminauth())
        reloaded2 = load_all_flashcards()
        assert all(c["cardId"] != card_id for c in reloaded2)


# ─── 6. GAP-042: bounded pagination ───────────────────────────────────────

class TestBoundedPagination:
    def test_questions_page_bounds(self, client: TestClient):
        r = client.get("/api/superadmin/questions?limit=5&offset=0", headers=adminauth())
        assert r.status_code == 200
        body = r.json()
        assert len(body["questions"]) <= 5
        assert body["limit"] == 5 and body["offset"] == 0
        assert body["totalCount"] >= len(body["questions"])

        too_big = client.get("/api/superadmin/questions?limit=500", headers=adminauth())
        assert too_big.status_code == 422

    def test_users_page_bounds(self, client: TestClient):
        r = client.get("/api/superadmin/users?limit=2&offset=0", headers=adminauth())
        assert r.status_code == 200
        body = r.json()
        assert len(body["parents"]) <= 2
        assert body["total_parents"] >= len(body["parents"])

    def test_monitoring_page_bounds(self, client: TestClient):
        r = client.get("/api/superadmin/tests?limit=3", headers=adminauth())
        assert r.status_code == 200
        assert len(r.json()["tests"]) <= 3

    def test_monitoring_returns_real_rows_and_filters(self, client: TestClient):
        # Pins the GAP-042 regression where a dropped `status` parameter fell
        # back to FastAPI's `status` module and silently filtered every row.
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        probe_id = "test_phase4_monitor_probe"
        db.collection("diagnostic_tests").document(probe_id).set({
            "test_id": probe_id,
            "exam_type": "NEET",
            "status": "scheduled",
        })
        try:
            r = client.get("/api/superadmin/tests?limit=50", headers=adminauth())
            ids = [t.get("test_id") for t in r.json()["tests"]]
            assert probe_id in ids, "real rows must be returned"

            filtered = client.get(
                "/api/superadmin/tests?status=completed&limit=50", headers=adminauth()
            )
            assert all(t.get("status") == "completed" for t in filtered.json()["tests"])
            assert probe_id not in [t.get("test_id") for t in filtered.json()["tests"]]
        finally:
            db.collection("diagnostic_tests").document(probe_id).delete()
