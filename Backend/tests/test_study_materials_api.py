"""
Study Materials API Verification Suite

Covers the Recommended Resources backend: dynamic topic matching, answer-key
hiding, availability flagging, JWT authorization, completion tracking,
practice grading and honest "unavailable" reporting.

Network link-checks are monkeypatched so the suite stays hermetic.
"""

import pytest
from fastapi.testclient import TestClient

from main import app
from services.study_materials_service import get_study_materials_service
from services.token_service import generate_student_access_token, generate_access_token


@pytest.fixture
def client():
    return TestClient(app)


@pytest.fixture
def tokens():
    return {
        "student": generate_student_access_token("child_demo_aarav", "aarav"),
        "student_b": generate_student_access_token("child_c65f2bd08f93", "priya.sharma"),
        "parent": generate_access_token("parent_demo_eklavya", "rajesh.sharma@eklavya.ai"),
    }


@pytest.fixture(autouse=True)
def patch_link_checks(monkeypatch):
    """Keep tests offline: content materials available; seeded 'verified'
    URLs available; ncert.nic.in links treated as blocked. Force the pure
    in-memory progress store and reset it per test."""
    import services.study_materials_service as smod

    svc_cls = smod.get_study_materials_service().__class__

    def fake_check(url: str) -> bool:
        return "ncert.nic.in" not in url

    monkeypatch.setattr(svc_cls, "_check_url", staticmethod(fake_check))
    monkeypatch.setattr(smod, "_try_get_db", lambda: None)
    saved = smod.STATE.get("material_progress", {})
    smod.STATE["material_progress"] = {}
    yield
    smod.STATE["material_progress"] = saved


def _resolve(client, token, topic="Chemical Kinetics & Equilibrium",
             subject="Chemistry", exam="JEE_MAIN", subs=None, student="child_demo_aarav"):
    headers = {"Authorization": f"Bearer {token}"}
    params = {
        "exam_type": exam, "subject": subject, "topic": topic, "student_id": student,
    }
    if subs:
        params["subtopics"] = subs
    return client.get("/api/study-materials/resolve", params=params, headers=headers)


SUBTOPICS = ["Rate of reaction", "Rate law", "Order and molecularity",
             "Integrated rate equations", "Chemical equilibrium",
             "Equilibrium constant", "Le Chatelier's principle"]


class TestResolve:
    def test_screenshot_topic_resolves_all_categories(self, client, tokens):
        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        assert res.status_code == 200
        data = res.json()["data"]
        grouped = data["materials"]
        assert len(grouped["notes"]) == 2
        assert len(grouped["video"]) >= 3
        assert {m["material_id"] for m in grouped["ncert_textbook"]} == {
            "ncert_chem12_03", "ncert_chem11_06",
        }
        assert len(grouped["practice"]) == 2
        assert len(grouped["revision"]) == 2
        assert data["unavailable_categories"] == []
        topics = " ".join(data["matched_topics"]).lower()
        assert "kinetics" in topics and "equilibrium" in topics

    def test_no_unrelated_chemistry_materials(self, client, tokens):
        """Materials must be topic-relevant: no organic/biology items appear."""
        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        grouped = res.json()["data"]["materials"]
        all_ids = [m["material_id"] for v in grouped.values() for m in v]
        assert not any("biomolecules" in i or "coordination" in i for i in all_ids)

    def test_practice_sets_include_pyq_bank(self, client, tokens):
        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        sets = {s["set_id"]: s for s in res.json()["data"]["practice_sets"]}
        ck = sets["prac_chemical_kinetics"]
        assert ck["question_count"] == len(ck["original_questions"]) + len(ck["pyq_questions"])
        assert len(ck["pyq_questions"]) >= 3  # 5 curated Chemical Kinetics PYQs

    def test_answer_keys_hidden_in_resolved_sets(self, client, tokens):
        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        data = res.json()["data"]
        for m in data["materials"]["practice"]:
            assert not m["practice_questions"], "answers live in the runner, not cards"
        for s in data["practice_sets"]:
            for q in s["original_questions"] + s["pyq_questions"]:
                assert "correct_option" not in q
                assert "numerical_answer" not in q

    def test_neet_physics_gets_videos_and_practice(self, client, tokens):
        res = _resolve(client, tokens["student"], topic="Current Electricity",
                       subject="Physics", exam="NEET", subs=["ohm's law"])
        data = res.json()["data"]
        assert len(data["materials"]["video"]) >= 1
        assert data["practice_sets"], "auto PYQ set expected"

    def test_unseeded_neet_biology_reports_unavailable(self, client, tokens):
        res = _resolve(client, tokens["student"], topic="Human Reproduction",
                       subject="Biology", exam="NEET")
        assert res.status_code == 200
        assert "notes" in res.json()["data"]["unavailable_categories"]
        assert len(res.json()["data"]["materials"]["ncert_textbook"]) == 1

    def test_ncert_unavailable_flagged(self, client, tokens):
        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        grouped = res.json()["data"]["materials"]
        for m in grouped["ncert_textbook"]:
            assert m["available"] is False  # ncert.nic.in blocked in test env
        for m in grouped["video"]:
            assert m["available"] is True

    def test_unauthenticated_rejected(self, client):
        res = client.get("/api/study-materials/resolve", params={
            "exam_type": "JEE_MAIN", "subject": "Chemistry", "topic": "x"})
        assert res.status_code == 401


class TestProgress:
    def test_view_then_complete_flow(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['student']}"}
        sid = "child_demo_aarav"
        r = client.post("/api/study-materials/progress", headers=headers, json={
            "student_id": sid, "material_id": "notes_chemical_kinetics", "action": "view",
        })
        assert r.status_code == 200
        assert r.json()["data"]["views"] == 1

        r = client.post("/api/study-materials/progress", headers=headers, json={
            "student_id": sid, "material_id": "notes_chemical_kinetics",
            "action": "complete", "time_spent_min": 25,
        })
        assert r.json()["data"]["status"] == "completed"

        res = _resolve(client, tokens["student"], subs=SUBTOPICS)
        prog = res.json()["data"]["progress"]
        assert "notes_chemical_kinetics" in prog["completed_material_ids"]
        assert prog["completed_count"] == 1
        assert res.json()["data"]["resume_material_id"] == "notes_chemical_kinetics"

    def test_cross_student_write_forbidden(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['student_b']}"}
        r = client.post("/api/study-materials/progress", headers=headers, json={
            "student_id": "child_demo_aarav", "material_id": "notes_chemical_kinetics",
            "action": "complete",
        })
        assert r.status_code == 403

    def test_parent_write_forbidden(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['parent']}"}
        r = client.post("/api/study-materials/progress", headers=headers, json={
            "student_id": "child_demo_aarav", "material_id": "notes_chemical_kinetics",
            "action": "complete",
        })
        assert r.status_code == 403

    def test_unknown_material_404(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['student']}"}
        r = client.post("/api/study-materials/progress", headers=headers, json={
            "student_id": "child_demo_aarav", "material_id": "nope", "action": "view",
        })
        assert r.status_code == 404


class TestPracticeGrading:
    def test_submit_correct_and_incorrect(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['student']}"}
        r = client.post(
            "/api/study-materials/practice/prac_chemical_kinetics/submit",
            headers=headers,
            json={"answers": {"ck_01": "B", "ck_02": "C"}},
        )
        assert r.status_code == 200
        data = r.json()["data"]
        assert data["total"] == 2 and data["correct"] == 1
        by_id = {x["question_id"]: x for x in data["results"]}
        assert by_id["ck_01"]["is_correct"] is True
        assert by_id["ck_02"]["is_correct"] is False
        assert by_id["ck_01"]["solution_html"]
        assert by_id["ck_02"]["correct_option"] == "B"

    def test_submit_unknown_set_404(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['student']}"}
        r = client.post("/api/study-materials/practice/nope/submit",
                        headers=headers, json={"answers": {}})
        assert r.status_code == 404

    def test_parent_submit_forbidden(self, client, tokens):
        headers = {"Authorization": f"Bearer {tokens['parent']}"}
        r = client.post("/api/study-materials/practice/prac_chemical_kinetics/submit",
                        headers=headers, json={"answers": {}})
        assert r.status_code == 403
