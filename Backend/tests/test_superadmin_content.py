"""SuperAdmin Content CMS Tests: Flashcards & College Cutoff Matrix (Phase 06).

Task 6.1 (`TestFlashcards`):
- Durable `Backend/data/flashcards.json` accessed exclusively via `rfc_notebook_assignment_service.py` (GAP-027).
- `GET /flashcards`: lists curated + syllabus cards, bounded pagination (`H-7`), filters (`subject`, `chapter`, `deck`), and mastery stats summary.
- `POST /flashcards` -> 201 (`fc_<uuid8>`, `created_at`, `created_by`), HTML allow-list sanitization preserving LaTeX, immediate propagation to student RFC routes (`/api/rfc/*`).
- `DELETE /flashcards/{card_id}` -> 204, 404 missing, 409 `SEEDED_CARD` on seeded card without `force:true`, 422 without `reason`, 204 with `force:true` + `reason`.
- Restart-simulation (drop in-memory caches and re-hydrate from disk): created card survives, deleted card stays deleted.
- Audit log entries (`flashcard.create`, `flashcard.delete`) with before/after hashes.
"""

import json
import re
from pathlib import Path
from typing import Dict

from fastapi.testclient import TestClient
import pytest

from main import app
from services import token_service
from utils.firebase_config import get_firestore_client


def _admin_headers() -> Dict[str, str]:
    tok = token_service.generate_superadmin_access_token(
        admin_id="sa_content_test",
        email="admin@eklavya.ai",
        name="Content Test Admin",
    )
    return {"Authorization": f"Bearer {tok}"}


def _student_headers(child_id: str = "aarav_jee2026") -> Dict[str, str]:
    tok = token_service.generate_student_access_token(
        child_id=child_id,
        username=child_id,
    )
    return {"Authorization": f"Bearer {tok}"}


@pytest.fixture()
def isolated_flashcards_store(tmp_path: Path, monkeypatch):
    """Point FLASHCARDS_FILE at an isolated temp copy and isolate mastery + audit state."""
    import services.rfc_notebook_assignment_service as rfc_mod
    from routers.marks_router import get_ecosystem_service

    real_path = Path(rfc_mod.FLASHCARDS_FILE)
    temp_fc = tmp_path / "flashcards.json"
    temp_fc.write_text(real_path.read_text(encoding="utf-8"), encoding="utf-8")

    monkeypatch.setattr(rfc_mod, "FLASHCARDS_FILE", str(temp_fc))

    db = get_firestore_client()
    audit_backup = dict(db._data.get("audit_events", {}))
    mastery_backup = dict(db._data.get("rfc_mastery", {}))
    state_mastery_backup = dict(rfc_mod._ECOSYSTEM_STATE.get("rfc_mastery", {}))

    db._data["audit_events"] = {}
    db._data["rfc_mastery"] = {}
    rfc_mod._ECOSYSTEM_STATE["rfc_mastery"] = {}

    eco = get_ecosystem_service()
    eco.reload_cards()
    try:
        with TestClient(app) as client:
            yield client, db, temp_fc, rfc_mod, eco
    finally:
        monkeypatch.undo()
        db._data["audit_events"] = audit_backup
        db._data["rfc_mastery"] = mastery_backup
        rfc_mod._ECOSYSTEM_STATE["rfc_mastery"] = state_mastery_backup
        eco.reload_cards()


class TestFlashcards:
    def test_flashcards_crud_sanitization_restart_survival_and_student_rfc(
        self, isolated_flashcards_store
    ):
        client, db, temp_fc, rfc_mod, eco = isolated_flashcards_store
        a_hdrs = _admin_headers()
        s_hdrs = _student_headers("stu_fc_probe")

        # 1. Bounded pagination & filters + mastery stats summary on GET /flashcards
        over = client.get("/api/superadmin/flashcards?limit=201", headers=a_hdrs)
        assert over.status_code == 422

        listed = client.get(
            "/api/superadmin/flashcards?subject=Physics&deck=curated&limit=50&offset=0",
            headers=a_hdrs,
        )
        assert listed.status_code == 200, listed.text
        list_body = listed.json()
        assert list_body["totalCount"] >= 2
        assert "gauss_law" in [c["card_id"] for c in list_body["cards"]]
        assert "mastery_stats" in list_body["cards"][0]

        # 2. POST /flashcards creates fc_<uuid8>, strips <script>/on*=, keeps LaTeX, propagates to student RFC
        create_res = client.post(
            "/api/superadmin/flashcards",
            headers=a_hdrs,
            json={
                "deck": "formula_sprint",
                "subject": "Physics",
                "chapter": "Semiconductors",
                "front_text": "What is the diode current equation?",
                "back_formula_html": (
                    '<p onclick="evil()">$$I = I_0(e^{qV/kT} - 1)$$</p>'
                    "<script>alert('xss')</script>"
                ),
                "key_takeaways": ["Forward bias increases exponential current.<script>x()</script>"],
            },
        )
        assert create_res.status_code == 201, create_res.text
        created = create_res.json()["card"]
        cid = created["card_id"]
        assert re.match(r"^fc_[0-9a-f]{8}$", cid), cid
        assert created["created_by"] == "admin@eklavya.ai"
        assert created["created_at"]
        assert created["deck"] == "formula_sprint"
        assert created["is_seeded"] is False
        assert "<script" not in created["back_formula_html"].lower()
        assert "onclick" not in created["back_formula_html"].lower()
        assert r"$$I = I_0(e^{qV/kT} - 1)$$" in created["back_formula_html"]
        assert "<script" not in created["key_takeaways"][0].lower()

        # Visible immediately in GET /flashcards with deck/subject/chapter filter
        filtered_admin = client.get(
            "/api/superadmin/flashcards?subject=Physics&chapter=semiconductors&deck=formula_sprint",
            headers=a_hdrs,
        )
        assert filtered_admin.status_code == 200
        assert [c["card_id"] for c in filtered_admin.json()["cards"]] == [cid]

        # Visible immediately in student-facing RFC deck & single-card endpoint
        stu_deck = client.get(
            "/api/rfc/subject/physics/chapter/semiconductors/cards",
            params={"student_id": "stu_fc_probe"},
            headers=s_hdrs,
        )
        assert stu_deck.status_code == 200, stu_deck.text
        assert cid in [c["cardId"] for c in stu_deck.json()["cards"]]

        # Student mastery update reflects in admin GET /flashcards mastery_stats summary
        m_res = client.post(
            "/api/rfc/mastery",
            params={"student_id": "stu_fc_probe"},
            headers=s_hdrs,
            json={"cardId": cid, "masteryLevel": "mastered"},
        )
        assert m_res.status_code == 200
        stats_res = client.get(
            "/api/superadmin/flashcards?deck=formula_sprint",
            headers=a_hdrs,
        )
        assert stats_res.json()["cards"][0]["mastery_stats"]["mastered"] == 1

        # 3. Restart simulation: wipe in-memory lists/service cache & re-hydrate from disk
        rfc_mod.CURATED_FLASHCARDS.clear()
        eco.cards = []
        eco.cards_by_id = {}
        reloaded = rfc_mod.load_all_flashcards(flashcards_file=str(temp_fc))
        assert cid in {c["cardId"] for c in reloaded}
        eco.reload_cards()
        assert cid in eco.cards_by_id

        # Duplicate explicit ID -> 409
        dup_res = client.post(
            "/api/superadmin/flashcards",
            headers=a_hdrs,
            json={
                "card_id": cid,
                "subject": "Physics",
                "chapter": "Semiconductors",
                "front_text": "Dup",
                "back_formula_html": "<p>Dup</p>",
            },
        )
        assert dup_res.status_code == 409

        # 4. Seeded card delete protection: without force -> 409 SEEDED_CARD; missing -> 404
        assert (
            client.delete("/api/superadmin/flashcards/fc_does_not_exist", headers=a_hdrs).status_code
            == 404
        )
        seeded_card = next(c for c in eco.cards if c.get("is_seeded") and c["cardId"].startswith("rfc_"))
        seeded_id = seeded_card["cardId"]

        deny_seeded = client.delete(
            f"/api/superadmin/flashcards/{seeded_id}",
            headers=a_hdrs,
        )
        assert deny_seeded.status_code == 409
        assert "SEEDED_CARD" in deny_seeded.text

        # Force without reason -> 422
        assert (
            client.delete(
                f"/api/superadmin/flashcards/{seeded_id}?force=true",
                headers=a_hdrs,
            ).status_code
            == 422
        )

        # Force + reason -> 204 + audit; stays deleted across restart simulation
        force_del = client.delete(
            f"/api/superadmin/flashcards/{seeded_id}",
            params={"force": "true", "reason": "Duplicate syllabus entry"},
            headers=a_hdrs,
        )
        assert force_del.status_code == 204

        # Admin-created card delete -> 204; gone from student RFC & stays deleted across restart simulation
        del_created = client.delete(f"/api/superadmin/flashcards/{cid}", headers=a_hdrs)
        assert del_created.status_code == 204

        rfc_mod.CURATED_FLASHCARDS.clear()
        eco.cards = []
        eco.cards_by_id = {}
        after_restart = rfc_mod.load_all_flashcards(flashcards_file=str(temp_fc))
        after_ids = {c["cardId"] for c in after_restart}
        assert cid not in after_ids
        assert seeded_id not in after_ids
        eco.reload_cards()
        stu_single_gone = client.get(
            f"/api/rfc/subject/physics/chapter/semiconductors/card/{cid}",
            params={"student_id": "stu_fc_probe"},
            headers=s_hdrs,
        )
        assert stu_single_gone.status_code == 404

        # 5. Audit rows recorded for flashcard.create and flashcard.delete with hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        create_audits = [a for a in audits if a.get("action") == "flashcard.create" and a.get("target") == cid]
        del_audits = [a for a in audits if a.get("action") == "flashcard.delete"]
        assert create_audits and create_audits[0]["before_hash"] != create_audits[0]["after_hash"]
        assert len(del_audits) >= 2
        assert any(a.get("target") == seeded_id and a.get("reason") == "Duplicate syllabus entry" for a in del_audits)


@pytest.fixture()
def isolated_colleges_store(tmp_path: Path, monkeypatch):
    """Isolate pyq_and_colleges.json, audit_events & student entitlement state for college CMS tests."""
    import services.cpyqb_ctg_service as cpyqb_mod
    from routers.marks_router import get_cpyqb_service
    from routers.superadmin_router import _sync_secondary_dataset_caches

    real_json = Path(cpyqb_mod.DATA_FILE)
    temp_json = tmp_path / "pyq_and_colleges.json"
    temp_json.write_text(real_json.read_text(encoding="utf-8"), encoding="utf-8")
    monkeypatch.setattr(cpyqb_mod, "DATA_FILE", str(temp_json))

    db = get_firestore_client()
    cols = ("audit_events", "parents", "children", "subscriptions")
    backup = {c: dict(db._data.get(c, {})) for c in cols}
    for c in cols:
        db._data[c] = {}

    cpyqb = get_cpyqb_service()
    cpyqb.reload_dataset()
    _sync_secondary_dataset_caches(cpyqb)
    try:
        with TestClient(app) as client:
            yield client, db, temp_json, cpyqb
    finally:
        monkeypatch.undo()
        for c, data in backup.items():
            db._data[c] = data
        cpyqb.reload_dataset()
        _sync_secondary_dataset_caches(cpyqb)


class TestColleges:
    def test_colleges_filtering_pagination_validation_restart_and_rank_predictor_effect(
        self, isolated_colleges_store
    ):
        from datetime import datetime, timedelta, timezone
        from services.cpyqb_ctg_service import CPYQBAndCTGService

        client, db, temp_json, cpyqb = isolated_colleges_store
        a_hdrs = _admin_headers()

        # 1. Bounded pagination & filtering by type, branch, and search q
        assert client.get("/api/superadmin/colleges?limit=201", headers=a_hdrs).status_code == 422

        iit_res = client.get("/api/superadmin/colleges?type=IIT&limit=50&offset=0", headers=a_hdrs)
        assert iit_res.status_code == 200, iit_res.text
        iit_body = iit_res.json()
        assert iit_body["total"] >= 5
        assert all(c["type"] == "IIT" for c in iit_body["colleges"])
        bombay = next(c for c in iit_body["colleges"] if c["college_id"] == "iit_bombay")
        assert bombay["branch_count"] == 3
        assert bombay["year_range"] == "2024-2025"
        assert bombay["location"] == "Mumbai, Maharashtra"

        branch_res = client.get("/api/superadmin/colleges?branch=MNC", headers=a_hdrs)
        assert branch_res.status_code == 200
        assert [c["college_id"] for c in branch_res.json()["colleges"]] == ["iit_delhi"]

        search_res = client.get("/api/superadmin/colleges?q=Trichy", headers=a_hdrs)
        assert search_res.status_code == 200
        assert [c["college_id"] for c in search_res.json()["colleges"]] == ["nit_trichy"]

        p1 = client.get("/api/superadmin/colleges?type=IIT&limit=2&offset=0", headers=a_hdrs).json()
        p2 = client.get("/api/superadmin/colleges?type=IIT&limit=2&offset=2", headers=a_hdrs).json()
        assert len(p1["colleges"]) == 2 and len(p2["colleges"]) == 2
        assert {c["college_id"] for c in p1["colleges"]}.isdisjoint(
            {c["college_id"] for c in p2["colleges"]}
        )

        # 2. Validation: 404 unknown college, 422 unknown branch, invalid category/quota/rank/year
        assert (
            client.put(
                "/api/superadmin/colleges/no_such_iit",
                headers=a_hdrs,
                json={"branch": "CSE", "category": "OPEN", "quota": "AI", "closing_rank": 100, "year": 2025},
            ).status_code
            == 404
        )
        # Free-text unknown branch -> 422
        assert (
            client.put(
                "/api/superadmin/colleges/iit_bombay",
                headers=a_hdrs,
                json={"branch": "Astrology Engg", "category": "OPEN", "quota": "AI", "closing_rank": 100, "year": 2025},
            ).status_code
            == 422
        )
        bad_payloads = [
            {"branch": "CSE", "category": "VIP", "quota": "AI", "closing_rank": 100, "year": 2025},
            {"branch": "CSE", "category": "OPEN", "quota": "NRI", "closing_rank": 100, "year": 2025},
            {"branch": "CSE", "category": "OPEN", "quota": "AI", "closing_rank": 0, "year": 2025},
            {"branch": "CSE", "category": "OPEN", "quota": "AI", "closing_rank": 500001, "year": 2025},
            {"branch": "CSE", "category": "OPEN", "quota": "AI", "closing_rank": 100, "year": 2010},
            {"branch": "CSE", "category": "OPEN", "quota": "AI", "closing_rank": 100, "year": 2099},
        ]
        for bad in bad_payloads:
            assert (
                client.put("/api/superadmin/colleges/iit_bombay", headers=a_hdrs, json=bad).status_code
                == 422
            ), f"Expected 422 for {bad}"

        # 3. Grant student premium & check boundary rank prediction BEFORE cutoff update
        now = datetime.now(timezone.utc)
        db.collection("parents").document("p_rank_probe").set(
            {"parent_id": "p_rank_probe", "name": "Rank Parent"}
        )
        db.collection("children").document("stu_rank_probe").set(
            {"child_id": "stu_rank_probe", "parent_id": "p_rank_probe", "name": "Rank Kid"}
        )
        db.collection("subscriptions").document("stu_rank_probe").set(
            {
                "subscription_id": "sub_rp",
                "parent_id": "stu_rank_probe",
                "plan_id": "premium_monthly",
                "plan_name": "Premium Monthly",
                "status": "active",
                "start_date": now.isoformat(),
                "end_date": (now + timedelta(days=30)).isoformat(),
                "amount_paid": 99900,
                "currency": "INR",
            }
        )
        s_hdrs = _student_headers("stu_rank_probe")

        pred_req = {
            "exam": "jee_advanced",
            "rawMarks": 325,
            "maxMarks": 360,
            "category": "General",
            "shiftDifficulty": "moderate",
        }
        r_before = client.post("/api/ai-hub/rank/predict", headers=s_hdrs, json=pred_req)
        assert r_before.status_code == 200, r_before.text
        predicted_air = r_before.json()["predictedAIR"]
        # Sanity: predicted_air should be strictly above iit_bombay CSE 2025 cutoff (68)
        assert predicted_air > 68
        assert not any(
            e["collegeId"] == "iit_bombay" and "Computer Science" in e["branch"]
            for e in r_before.json()["eligibleColleges"]
        )

        # 4. Upsert iit_bombay CSE closing_rank above predicted_air + 25 (boundary shift)
        new_closing = min(500_000, predicted_air + 25)
        upd = client.put(
            "/api/superadmin/colleges/iit_bombay",
            headers=a_hdrs,
            json={
                "branch": "CSE",
                "category": "OPEN",
                "quota": "AI",
                "closing_rank": new_closing,
                "year": 2025,
            },
        )
        assert upd.status_code == 200, upd.text
        upd_body = upd.json()
        assert upd_body["before_hash"] != upd_body["after_hash"]
        assert upd_body["college"]["college_id"] == "iit_bombay"
        assert any(
            row["branch"] == "CSE"
            and row["category"] == "OPEN"
            and row["quota"] == "AI"
            and row["closing_rank"] == new_closing
            and row["year"] == 2025
            for row in upd_body["college"]["cutoff_matrix"]
        )

        # Restart simulation: drop in-memory dataset & re-hydrate from pyq_and_colleges.json
        fresh_svc = CPYQBAndCTGService()
        fresh_bombay = next(c for c in fresh_svc.get_colleges() if c["id"] == "iit_bombay")
        fresh_cse = next(b for b in fresh_bombay["branches"] if b["branchCode"] == "CSE")
        assert fresh_cse["cutoffs"]["2025"]["General"] == new_closing
        assert fresh_cse["quota_cutoffs"]["2025|OPEN|AI"]["closing_rank"] == new_closing

        # 5. Rank-predictor immediately reflects updated closing rank
        r_after = client.post("/api/ai-hub/rank-predictor", headers=s_hdrs, json=pred_req)
        assert r_after.status_code == 200, r_after.text
        matched_cse = [
            e
            for e in r_after.json()["eligibleColleges"]
            if e["collegeId"] == "iit_bombay" and "Computer Science" in e["branch"]
        ]
        assert len(matched_cse) == 1
        assert matched_cse[0]["closingRank"] == new_closing

        # Audit row written for college.cutoff.update with before/after hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        cutoff_audits = [a for a in audits if a.get("action") == "college.cutoff.update"]
        assert len(cutoff_audits) == 1
        assert cutoff_audits[0]["target"] == "iit_bombay"
        assert cutoff_audits[0]["before_hash"] == upd_body["before_hash"]
        assert cutoff_audits[0]["after_hash"] == upd_body["after_hash"]

