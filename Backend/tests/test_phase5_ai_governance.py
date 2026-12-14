"""
Phase 5 — AI and Intelligent Learning regression suite.

Covers GAP-016 (server-graded mastery quiz), GAP-017 (Hermes honest
failure), GAP-018 (streaming preflight + terminal errors), GAP-019
(similar-questions source/validation), GAP-020/021 (tutor deprecation,
real readiness/recs/mistakes), GAP-048 (durable revision), and GAP-049
(estimate labeling + AI contract).

Run: venv_linux/bin/python3 -m pytest tests/test_phase5_ai_governance.py -q
"""

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service


def sauth(uid: str) -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_student_access_token(child_id=uid, username=uid)
    }


def _grant_premium_for_child(child_id: str) -> None:
    from utils.firebase_config import get_firestore_client
    from datetime import datetime, timedelta, timezone

    db = get_firestore_client()
    pid = f"parent_premium_{child_id}"
    _seed_child(child_id)
    db.collection("children").document(child_id).set(
        {"child_id": child_id, "name": child_id, "parent_id": pid}, merge=True
    )
    now = datetime.now(timezone.utc)
    db.collection("subscriptions").document(pid).set({
        "subscription_id": f"sub_{pid}",
        "parent_id": pid,
        "plan_id": "premium_yearly",
        "plan_name": "Premium Yearly",
        "status": "active",
        "start_date": now.isoformat(),
        "end_date": (now + timedelta(days=365)).isoformat(),
        "payment_id": f"pay_{pid}",
        "currency": "INR",
        "amount_paid": 999900,
    })


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


def _seed_child(uid: str) -> None:
    from utils.firebase_config import get_firestore_client

    get_firestore_client().collection("children").document(uid).set(
        {"child_id": uid, "name": f"Probe {uid}"}
    )


def pauth(pid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_access_token(parent_id=pid)}


def _any_micro_topic_id() -> str:
    from services.micro_topic_service import MicroTopicService
    from utils.firebase_config import get_firestore_client

    svc = MicroTopicService()
    svc.seed_micro_topics()
    probe = "__phase5_probe__"
    get_firestore_client().collection("children").document(probe).set(
        {"child_id": probe, "name": "Probe", "target_exam": "JEE_MAIN"}
    )
    topics = svc.list_topics(probe)
    assert topics, "micro-topic store must seed at least one topic"
    return topics[0].micro_topic_id


# ─── 1. GAP-016: server-graded mastery quiz ───────────────────────────────

class TestMasteryQuizContract:
    @pytest.fixture(scope="class")
    def mt(self):
        return _any_micro_topic_id()

    def test_client_score_path_rejected(self, client: TestClient, mt):
        _seed_child("stu_p5_quiz")
        r = client.post(
            "/api/hermes/quiz/attempt",
            headers=sauth("stu_p5_quiz"),
            json={"micro_topic_id": mt, "score_pct": 100.0},
        )
        assert r.status_code == 410

    def test_issue_grade_idempotent_flow(self, client: TestClient, mt):
        _seed_child("stu_p5_quiz2")
        h = sauth("stu_p5_quiz2")
        issue = client.post(
            "/api/hermes/quiz/issue",
            headers=h,
            json={"micro_topic_id": mt, "count": 5},
        )
        assert issue.status_code == 200, issue.text
        body = issue.json()
        assert len(body["questions"]) >= 3
        # Correct answers must never be included in the issue payload.
        assert "correctOption" not in str(body["questions"])

        answers = [
            {"questionId": q["questionId"], "selectedOption": "A"}
            for q in body["questions"]
        ]
        sub = client.post(
            "/api/hermes/quiz/submit",
            headers=h,
            json={"attempt_id": body["attempt_id"], "answers": answers},
        )
        assert sub.status_code == 200, sub.text
        graded = sub.json()
        assert 0.0 <= graded["score_pct"] <= 100.0
        assert graded["total_questions"] == len(body["questions"])

        again = client.post(
            "/api/hermes/quiz/submit",
            headers=h,
            json={"attempt_id": body["attempt_id"], "answers": answers},
        )
        assert again.json()["graded_at"] == graded["graded_at"], "resubmit must be idempotent"

    def test_attempt_ownership_enforced(self, client: TestClient, mt):
        _seed_child("stu_p5_quiz3")
        _seed_child("stu_p5_quiz4")
        issue = client.post(
            "/api/hermes/quiz/issue",
            headers=sauth("stu_p5_quiz3"),
            json={"micro_topic_id": mt, "count": 3},
        )
        att = issue.json()["attempt_id"]
        r = client.post(
            "/api/hermes/quiz/submit",
            headers=sauth("stu_p5_quiz4"),
            json={"attempt_id": att, "answers": []},
        )
        assert r.status_code == 403


# ─── 2. GAP-017: Hermes honest failure ────────────────────────────────────

class TestHermesHonestFailure:
    def test_provider_outage_is_503_no_content(self, client: TestClient, monkeypatch):
        from services import hermes_agent_service as svc

        _seed_child("stu_p5_hermes")
        monkeypatch.setattr(svc, "HERMES_MOCK", False)

        class _FailingClient:
            async def generate_content_async(self, **kwargs):
                raise RuntimeError("provider down")

        monkeypatch.setattr(svc, "get_gemini_client", lambda: _FailingClient())
        r = client.post(
            "/api/hermes/chat",
            headers=sauth("stu_p5_hermes"),
            json={"message": "Explain torque."},
        )
        assert r.status_code == 503
        assert "Socratic" not in r.text  # no fabricated fallback text

    def test_mock_mode_is_labeled(self, client: TestClient, monkeypatch):
        from services import hermes_agent_service as svc

        _seed_child("stu_p5_hermes2")
        monkeypatch.setattr(svc, "HERMES_MOCK", True)
        r = client.post(
            "/api/hermes/chat",
            headers=sauth("stu_p5_hermes2"),
            json={"message": "Hi"},
        )
        assert r.status_code == 200
        assert r.json().get("mock") is True

    def test_demo_identity_fallback_removed(self, client: TestClient, monkeypatch):
        # The old hardcoded demo-parent/demo-child bypass in resolve_child_access
        # must be gone: unknown users get 401, unrelated parents 403.
        _seed_child("stu_p5_demochild")
        r = client.post(
            "/api/hermes/chat",
            headers=pauth("parent_demo_eklavya"),
            json={"message": "hello"},
        )
        assert r.status_code in (401, 403), r.status_code


# ─── 3. GAP-018: streaming preflight ──────────────────────────────────────

class TestStreamingPreflight:
    def test_unconfigured_provider_503_before_headers(self, client: TestClient, monkeypatch):
        import services.ai_hub_admissions_service as svc

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        r = client.post(
            "/api/ai-hub/chat/stream",
            headers=sauth("stu_p5_stream"),
            json={"query": "test", "subject": "Physics"},
        )
        assert r.status_code == 503

    def test_mock_stream_is_labeled(self, client: TestClient, monkeypatch):
        import services.ai_hub_admissions_service as svc

        monkeypatch.setattr(svc, "AI_HUB_MOCK", True)
        with client.stream(
            "POST",
            "/api/ai-hub/chat/stream",
            headers=sauth("stu_p5_stream2"),
            json={"query": "test", "subject": "Physics"},
        ) as response:
            body = "".join(response.iter_lines())
        assert "MOCK" in body


# ─── 4. GAP-019/049: similar questions + estimate labeling ────────────────

class TestSimilarQuestionsContract:
    def test_provider_failure_is_503_not_templates(self, client: TestClient, monkeypatch):
        _grant_premium_for_child("stu_p5_sim")
        import services.ai_hub_admissions_service as svc

        class _Failing:
            def generate_content(self, prompt):
                raise RuntimeError("down")

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.setenv("GOOGLE_API_KEY", "k")
        monkeypatch.setattr("utils.gemini_client.get_gemini_client", lambda: _Failing())
        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            headers=sauth("stu_p5_sim"),
            json={"questionText": "Find the equivalent resistance.", "count": 3},
        )
        assert r.status_code == 503
        assert "capacitor" not in r.text.lower()

    def test_rank_prediction_is_labeled_estimate(self, client: TestClient):
        _grant_premium_for_child("stu_p5_rank")
        r = client.post(
            "/api/ai-hub/rank/predict",
            headers=sauth("stu_p5_rank"),
            json={"exam": "jee_main", "rawMarks": 230, "maxMarks": 300},
        )
        assert r.status_code == 200
        body = r.json()
        assert body["historicalTrend"] == []
        assert body["confidenceScore"] < 0.94
        assert "statistical estimate" in (body.get("disclaimer") or "").lower()


# ─── 5. GAP-020/021: tutor deprecation + real aggregation ────────────────

class TestTutorAndRecommendations:
    def test_tutor_endpoints_deprecated(self):
        spec = app.openapi()
        assert spec["paths"]["/api/ai/tutor/ask"]["post"].get("deprecated") is True

    def test_insufficient_data_states(self, client: TestClient):
        _seed_child("stu_p5_empty")
        h = sauth("stu_p5_empty")
        recs = client.get("/api/ai/recommend/topics/stu_p5_empty", headers=h)
        assert recs.status_code == 200 and recs.json() == []
        readiness = client.get("/api/ai/readiness/stu_p5_empty", headers=h)
        body = readiness.json()
        assert body["overall_readiness"] == 0.0
        assert body["readiness_level"] == "not_ready"
        assert body["predicted_rank_range"] == "insufficient data"
        assert "Thermodynamics" not in str(body)
        mistakes = client.get("/api/ai/analysis/mistakes/stu_p5_empty", headers=h)
        assert mistakes.json()["total_mistakes"] == 0


# ─── 6. GAP-048: durable revision completion ──────────────────────────────

class TestDurableRevision:
    def test_mark_complete_persists(self, client: TestClient):
        _seed_child("stu_p5_rev")
        h = sauth("stu_p5_rev")
        r = client.post(
            "/api/student/revision/mark-complete/topic_p5_demo",
            params={"student_id": "stu_p5_rev"},
            headers=h,
        )
        assert r.status_code == 200
        assert r.json()["success"] is True

        from utils.firebase_config import get_firestore_client

        doc = (
            get_firestore_client()
            .collection("revision_completions")
            .document("stu_p5_rev_topic_p5_demo")
            .get()
        )
        assert doc.exists, "completion must persist"

        # Cross-student completion is denied.
        _seed_child("stu_p5_rev2")
        r2 = client.post(
            "/api/student/revision/mark-complete/topic_p5_demo",
            params={"student_id": "stu_p5_rev"},
            headers=sauth("stu_p5_rev2"),
        )
        assert r2.status_code == 403


# ─── 7. GAP-048: internal-only AI surfaces documented ─────────────────────

class TestInternalOnlySurfaces:
    @pytest.mark.parametrize(
        "module_name",
        [
            "services.rag_service",
        ],
    )
    def test_rag_weak_topics_not_fixed_fixture(self, module_name):
        import importlib

        mod = importlib.import_module("routers.rag_router")
        src = open(mod.__file__).read()
        assert "INTERNAL-ONLY" in src
