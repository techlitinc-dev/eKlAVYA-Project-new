"""SuperAdmin PYQ Question Bank CMS Tests (Phase 05).

Task 5.1 (`TestStorageContract`):
- Canonical store accessed exclusively via `CPYQBAndCTGService` (never raw JSON reads/writes in router).
- Atomic writes (`temp + os.replace`), in-process hot-reload, and inter-thread `threading.Lock` protection.
- Schema validation: `statement_html` max 20 KB, `solution_html` max 50 KB, HTML allow-list
  stripping `<script>` and `on*=`, verbatim LaTeX delimiter preservation, NAT float `|value| <= 10^6`,
  and strict exam/subject/type/difficulty enums (`422` on HTTP endpoints too).
"""

from concurrent.futures import ThreadPoolExecutor
import inspect
import json
from pathlib import Path
from typing import Dict

from fastapi.testclient import TestClient
import pytest
from pydantic import ValidationError

from main import app
from models.question_models import (
    CMSQuestionCreate,
    CMSQuestionUpdate,
    NAT_MAX_ABS_VALUE,
    SOLUTION_HTML_MAX_BYTES,
    STATEMENT_HTML_MAX_BYTES,
    sanitize_cms_html,
)
from services import token_service
from services.cpyqb_ctg_service import CPYQBAndCTGService, DATA_FILE as REAL_DATA_FILE


def _admin_headers() -> Dict[str, str]:
    tok = token_service.generate_superadmin_access_token(
        admin_id="sa_qbank_test",
        email="admin@eklavya.ai",
        name="QBank Test Admin",
    )
    return {"Authorization": f"Bearer {tok}"}


@pytest.fixture()
def isolated_cpyqb_store(tmp_path: Path, monkeypatch):
    """Point CPYQBAndCTGService at an isolated temp copy of pyq_and_colleges.json."""
    import services.cpyqb_ctg_service as cpyqb_mod

    temp_json = tmp_path / "pyq_and_colleges.json"
    seed = {
        "pyq_questions": [
            {
                "id": "q_seed_existing",
                "examId": "jee_main",
                "exam": "JEE Main",
                "subjectId": "physics",
                "subject": "Physics",
                "chapterId": "kinematics",
                "chapter": "Kinematics",
                "topicId": "velocity",
                "topic": "Relative Velocity",
                "year": 2024,
                "shift": "27 Jan Shift 1",
                "type": "MCQ",
                "difficulty": "medium",
                "statementHtml": "<p>Existing seeded question</p>",
                "options": [
                    {"key": "A", "html": "1"},
                    {"key": "B", "html": "2"},
                    {"key": "C", "html": "3"},
                    {"key": "D", "html": "4"},
                ],
                "correctOption": "A",
                "solutionHtml": "<p>Seed solution</p>",
                "published": True,
            }
        ],
        "ncert_modules": [],
        "colleges": [],
    }
    temp_json.write_text(json.dumps(seed, indent=2), encoding="utf-8")
    monkeypatch.setattr(cpyqb_mod, "DATA_FILE", str(temp_json))
    svc = CPYQBAndCTGService()
    yield svc, temp_json


def _valid_mcq_payload(**overrides) -> dict:
    base = {
        "exam": "JEE Main",
        "year": 2025,
        "shift": "24 Jan Shift 1",
        "subject": "Physics",
        "chapter": "Electrostatics",
        "topic": "Gauss Law",
        "type": "MCQ",
        "statement_html": "<p>Find flux when $x < y$ and $$\\Phi = \\frac{q}{\\varepsilon_0}$$.</p>",
        "options": [
            {"key": "A", "html": "$q / \\varepsilon_0$"},
            {"key": "B", "html": "$0$"},
            {"key": "C", "html": "$2q / \\varepsilon_0$"},
            {"key": "D", "html": "$q / 2\\varepsilon_0$"},
        ],
        "correct_option": "A",
        "solution_html": "<p>By Gauss law \\( \\oint \\vec{E}\\cdot d\\vec{A} = q/\\varepsilon_0 \\).</p>",
        "difficulty": "medium",
        "source_ref": "NTA JEE Main 2025",
        "published": True,
    }
    base.update(overrides)
    return base


class TestStorageContract:
    def test_storage_contract_router_never_accesses_json_directly(self):
        import routers.superadmin_router as sar

        src = inspect.getsource(sar)
        assert not hasattr(sar, "DATA_FILE")
        assert not hasattr(sar, "load_pyq_dataset")
        assert "load_pyq_dataset(" not in src
        assert "open(DATA_FILE" not in src
        assert REAL_DATA_FILE.endswith("pyq_and_colleges.json")

    def test_storage_contract_html_limits_and_sanitization_preserve_latex(self):
        # 1. Oversized statement_html (> 20 KB) rejected
        too_long_stmt = "<p>" + ("a" * STATEMENT_HTML_MAX_BYTES) + "</p>"
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(statement_html=too_long_stmt))

        # 2. Oversized solution_html (> 50 KB) rejected
        too_long_sol = "<p>" + ("b" * SOLUTION_HTML_MAX_BYTES) + "</p>"
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(solution_html=too_long_sol))

        # Exact boundary within limits passes
        ok_stmt = "a" * (STATEMENT_HTML_MAX_BYTES - 7)
        q_ok = CMSQuestionCreate(**_valid_mcq_payload(statement_html=f"<p>{ok_stmt}</p>"))
        assert len(q_ok.statement_html.encode("utf-8")) <= STATEMENT_HTML_MAX_BYTES

        # 3. Strips <script>, on* attributes, and javascript: img src while keeping LaTeX verbatim
        dirty = (
            '<p class="stem" onclick="alert(1)">Compute '
            r'\( a < b \land b > 0 \) and $$ \int_0^1 x\,dx $$ and $v < c$ '
            '<img src="javascript:evil()" onerror="steal()" alt="fig" /></p>'
            '<script>window.pwn = true;</script>'
        )
        cleaned = sanitize_cms_html(dirty)
        assert "<script" not in cleaned.lower()
        assert "window.pwn" not in cleaned
        assert "onclick" not in cleaned.lower()
        assert "onerror" not in cleaned.lower()
        assert "javascript:" not in cleaned.lower()
        assert r"\( a < b \land b > 0 \)" in cleaned
        assert r"$$ \int_0^1 x\,dx $$" in cleaned
        assert "$v < c$" in cleaned
        assert 'class="stem"' in cleaned
        assert 'alt="fig"' in cleaned

        # Model sanitization strips malicious HTML in options too
        sanitized_model = CMSQuestionCreate(
            **_valid_mcq_payload(
                statement_html=dirty,
                options=[
                    {"key": "A", "html": "<b>Yes</b><script>x()</script>"},
                    {"key": "B", "html": "<span onmouseover='x()'>No</span>"},
                ],
            )
        )
        assert "<script" not in sanitized_model.statement_html.lower()
        assert "<script" not in sanitized_model.options[0].html.lower()
        assert "onmouseover" not in sanitized_model.options[1].html.lower()

    def test_storage_contract_nat_bounds_and_enums(self):
        # Unknown exam / subject / type / difficulty rejected
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(exam="UPSC"))
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(subject="History"))
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(type="SUBJECTIVE"))
        with pytest.raises(ValidationError):
            CMSQuestionCreate(**_valid_mcq_payload(difficulty="impossible"))

        # Aliases normalize cleanly
        aliased = CMSQuestionCreate(**_valid_mcq_payload(exam="jee_main", subject="maths"))
        assert aliased.exam == "JEE Main"
        assert aliased.subject == "Mathematics"

        # NAT bounds: |value| <= 10^6 allowed; outside rejected; NaN/Inf rejected
        nat_base = {
            "exam": "JEE Advanced",
            "year": 2024,
            "shift": "Paper 1",
            "subject": "Chemistry",
            "chapter": "Thermodynamics",
            "topic": "Enthalpy",
            "type": "NAT",
            "statement_html": "<p>Compute $\\Delta H$ in kJ/mol.</p>",
            "correct_numeric": NAT_MAX_ABS_VALUE,
            "solution_html": "<p>Exact upper boundary.</p>",
            "difficulty": "hard",
        }
        assert CMSQuestionCreate(**nat_base).correct_numeric == 1_000_000.0
        assert CMSQuestionCreate(**{**nat_base, "correct_numeric": -1_000_000.0}).correct_numeric == -1_000_000.0

        for bad_val in (1_000_000.01, -1_000_001.0, float("nan"), float("inf"), None):
            with pytest.raises(ValidationError):
                CMSQuestionCreate(**{**nat_base, "correct_numeric": bad_val})

        with pytest.raises(ValidationError):
            CMSQuestionUpdate(correct_numeric=2_000_000.0)

        # HTTP endpoint rejects invalid HTML sizes, bad enums, and out-of-range NAT with 422
        with TestClient(app) as client:
            headers = _admin_headers()
            r_stmt = client.post(
                "/api/superadmin/questions",
                headers=headers,
                json={"statement_html": "x" * (STATEMENT_HTML_MAX_BYTES + 1), "solution_html": "ok"},
            )
            assert r_stmt.status_code == 422

            r_sol = client.post(
                "/api/superadmin/questions",
                headers=headers,
                json={"statement_html": "<p>ok</p>", "solution_html": "y" * (SOLUTION_HTML_MAX_BYTES + 1)},
            )
            assert r_sol.status_code == 422

            r_exam = client.post(
                "/api/superadmin/questions",
                headers=headers,
                json={"exam": "GATE", "statement_html": "<p>ok</p>", "solution_html": "<p>ok</p>"},
            )
            assert r_exam.status_code == 422

            r_subj = client.post(
                "/api/superadmin/questions",
                headers=headers,
                json={"subject": "Geography", "statement_html": "<p>ok</p>", "solution_html": "<p>ok</p>"},
            )
            assert r_subj.status_code == 422

            r_nat = client.post(
                "/api/superadmin/questions",
                headers=headers,
                json={
                    "type": "NAT",
                    "correct_numeric": 1_500_000.0,
                    "statement_html": "<p>ok</p>",
                    "solution_html": "<p>ok</p>",
                },
            )
            assert r_nat.status_code == 422

    def test_storage_contract_atomic_write_hot_reload_and_thread_safety(
        self, isolated_cpyqb_store
    ):
        svc, temp_json = isolated_cpyqb_store
        peer_svc = CPYQBAndCTGService()

        created = svc.cms_create_question(_valid_mcq_payload())
        for req_key in (
            "id",
            "exam",
            "year",
            "shift",
            "subject",
            "chapter",
            "topic",
            "type",
            "statement_html",
            "options",
            "correct_option",
            "correct_numeric",
            "solution_html",
            "difficulty",
            "source_ref",
            "published",
            "created_at",
            "updated_at",
        ):
            assert req_key in created

        # In-process peer service hot-reloaded automatically
        assert peer_svc.cms_get_question(created["id"])["statement_html"] == created["statement_html"]

        # No leftover .tmp files from atomic os.replace write
        tmp_leftovers = list(temp_json.parent.glob("*.tmp"))
        assert tmp_leftovers == []

        # Concurrent multi-threaded creates lose zero mutations under _DATASET_LOCK
        def _worker(idx: int) -> str:
            row = svc.cms_create_question(
                _valid_mcq_payload(
                    topic=f"Concurrent Topic {idx}",
                    statement_html=f"<p>Thread safe stem {idx}</p>",
                )
            )
            return row["id"]

        with ThreadPoolExecutor(max_workers=6) as pool:
            ids = list(pool.map(_worker, range(12)))

        assert len(set(ids)) == 12
        on_disk = json.loads(temp_json.read_text(encoding="utf-8"))
        disk_ids = {q["id"] for q in on_disk["pyq_questions"]}
        assert set(ids).issubset(disk_ids)
        assert set(ids).issubset(set(svc.questions_by_id.keys()))


def _student_headers(child_id: str = "aarav_jee2026") -> Dict[str, str]:
    tok = token_service.generate_student_access_token(
        child_id=child_id,
        username=child_id,
    )
    return {"Authorization": f"Bearer {tok}"}


@pytest.fixture()
def isolated_crud_http_store(tmp_path: Path, monkeypatch):
    """Isolate pyq_and_colleges.json + audit_events for full HTTP CRUD & CPYQB tests."""
    import re as _re
    import services.cpyqb_ctg_service as cpyqb_mod
    from routers.marks_router import get_cpyqb_service, get_ecosystem_service
    from utils.firebase_config import get_firestore_client

    temp_json = tmp_path / "pyq_and_colleges.json"
    seed = {
        "pyq_questions": [
            {
                "id": "q_seed_pub",
                "examId": "jee_main",
                "exam": "JEE Main",
                "subjectId": "physics",
                "subject": "Physics",
                "chapterId": "kinematics",
                "chapter": "Kinematics",
                "topicId": "velocity",
                "topic": "Relative Velocity",
                "year": 2024,
                "shift": "27 Jan Shift 1",
                "type": "MCQ",
                "difficulty": "easy",
                "revisionZone": "high_yield",
                "statementHtml": "<p>Seeded published kinematics question</p>",
                "options": [
                    {"key": "A", "html": "1 m/s"},
                    {"key": "B", "html": "2 m/s"},
                    {"key": "C", "html": "3 m/s"},
                    {"key": "D", "html": "4 m/s"},
                ],
                "correctOption": "A",
                "solutionHtml": "<p>Direct subtraction of vectors.</p>",
                "published": True,
            },
            {
                "id": "q_seed_unpub",
                "examId": "neet",
                "exam": "NEET-UG",
                "subjectId": "biology",
                "subject": "Biology",
                "chapterId": "cell_cycle",
                "chapter": "Cell Cycle",
                "topicId": "mitosis",
                "topic": "Mitosis Stages",
                "year": 2023,
                "shift": "Single",
                "type": "MCQ",
                "difficulty": "medium",
                "revisionZone": "high_yield",
                "statementHtml": "<p>Draft unpublished biology question</p>",
                "options": [
                    {"key": "A", "html": "Prophase"},
                    {"key": "B", "html": "Metaphase"},
                    {"key": "C", "html": "Anaphase"},
                    {"key": "D", "html": "Telophase"},
                ],
                "correctOption": "B",
                "solutionHtml": "<p>Chromosomes align at metaphase plate.</p>",
                "published": False,
            },
        ],
        "ncert_modules": [],
        "colleges": [],
    }
    temp_json.write_text(json.dumps(seed, indent=2), encoding="utf-8")
    monkeypatch.setattr(cpyqb_mod, "DATA_FILE", str(temp_json))

    db = get_firestore_client()
    audit_backup = dict(db._data.get("audit_events", {}))
    db._data["audit_events"] = {}

    get_cpyqb_service().reload_dataset()
    try:
        with TestClient(app) as client:
            yield client, db, _re
    finally:
        from routers.superadmin_router import _sync_secondary_dataset_caches

        monkeypatch.undo()
        db._data["audit_events"] = audit_backup
        get_cpyqb_service().reload_dataset()
        _sync_secondary_dataset_caches(get_cpyqb_service())


class TestCrud:
    def test_crud_and_publish_lifecycle_syncs_student_cpyqb_and_audits(
        self, isolated_crud_http_store
    ):
        client, db, re_mod = isolated_crud_http_store
        a_hdrs = _admin_headers()
        s_hdrs = _student_headers()

        # 1. GET /questions supports exam, subject, chapter, year, type, published, q + solution_html
        all_res = client.get("/api/superadmin/questions", headers=a_hdrs)
        assert all_res.status_code == 200
        assert all_res.json()["totalCount"] == 2
        assert all_res.json()["questions"][0]["solution_html"]

        unpub_admin = client.get(
            "/api/superadmin/questions?exam=neet&subject=biology&year=2023&type=MCQ&published=false&q=mitosis",
            headers=a_hdrs,
        )
        assert unpub_admin.status_code == 200
        assert [q["id"] for q in unpub_admin.json()["questions"]] == ["q_seed_unpub"]

        # Seeded unpublished question must NOT appear in student CPYQB listings
        stu_init = client.get("/api/cpyqb/questions", headers=s_hdrs)
        assert stu_init.status_code == 200
        stu_init_ids = {q["id"] for q in stu_init.json()["questions"]}
        assert "q_seed_pub" in stu_init_ids
        assert "q_seed_unpub" not in stu_init_ids

        # 2. POST /questions -> 201 with server-generated ID q_<exam>_<year>_<slug>_<hex8>
        create_res = client.post(
            "/api/superadmin/questions",
            headers=a_hdrs,
            json=_valid_mcq_payload(
                chapter="Unique Rotational Chapter",
                topic="Angular Impulse",
                statement_html="<p>Calculate angular impulse $$J = \\Delta L$$.</p>",
                solution_html="<p>Impulse equals change in angular momentum.</p>",
                difficulty="medium",
                published=True,
            ),
        )
        assert create_res.status_code == 201, create_res.text
        created = create_res.json()["question"]
        qid = created["id"]
        assert re_mod.match(r"^q_jee_main_2025_[a-z0-9_]+_[0-9a-f]{8}$", qid), qid
        assert created["published"] is True
        assert created["created_at"]
        assert created["updated_at"]

        # Collision with existing ID -> 409
        collision = client.post(
            "/api/superadmin/questions",
            headers=a_hdrs,
            json=_valid_mcq_payload(id=qid),
        )
        assert collision.status_code == 409

        # Created published question visible via admin filters and student CPYQB immediately
        admin_filtered = client.get(
            "/api/superadmin/questions?chapter=Unique%20Rotational&q=angular%20impulse",
            headers=a_hdrs,
        )
        assert admin_filtered.status_code == 200
        assert [q["id"] for q in admin_filtered.json()["questions"]] == [qid]

        stu_after_create = client.get(
            "/api/cpyqb/questions?examId=jee_main&subjectId=physics",
            headers=s_hdrs,
        )
        assert stu_after_create.status_code == 200
        assert qid in {q["id"] for q in stu_after_create.json()["questions"]}

        # 3. PUT /questions/{id} -> partial update mutates ONLY sent fields and bumps updated_at
        upd_res = client.put(
            f"/api/superadmin/questions/{qid}",
            headers=a_hdrs,
            json={"difficulty": "hard"},
        )
        assert upd_res.status_code == 200, upd_res.text
        updated = upd_res.json()["question"]
        assert updated["difficulty"] == "hard"
        assert updated["chapter"] == "Unique Rotational Chapter"
        assert updated["statement_html"] == created["statement_html"]
        assert updated["solution_html"] == created["solution_html"]
        assert updated["created_at"] == created["created_at"]
        assert updated["updated_at"] >= created["updated_at"]
        assert upd_res.json()["before_hash"] != upd_res.json()["after_hash"]

        # Invalid partial update (switching to NAT without numeric answer) -> 422, empty -> 422
        assert (
            client.put(f"/api/superadmin/questions/{qid}", headers=a_hdrs, json={}).status_code
            == 422
        )
        assert (
            client.put(
                f"/api/superadmin/questions/{qid}",
                headers=a_hdrs,
                json={"type": "NAT"},
            ).status_code
            == 422
        )

        # 4. POST /questions/{id}/publish -> false hides from student CPYQB while visible to admin
        unpub_res = client.post(
            f"/api/superadmin/questions/{qid}/publish",
            headers=a_hdrs,
            json={"published": False},
        )
        assert unpub_res.status_code == 200, unpub_res.text
        assert unpub_res.json()["published"] is False

        stu_after_unpub = client.get("/api/cpyqb/questions", headers=s_hdrs)
        assert qid not in {q["id"] for q in stu_after_unpub.json()["questions"]}
        stu_topic_unpub = client.get(
            f"/api/cpyqb/exam/{created['examId']}/subject/{created['subjectId']}"
            f"/chapter/{created['chapterId']}/topic/{created['topicId']}/questions",
            headers=s_hdrs,
        )
        assert stu_topic_unpub.status_code == 200
        assert qid not in {q["id"] for q in stu_topic_unpub.json()["questions"]}
        meta_unpub = client.get(
            f"/api/cpyqb/filter-metadata?examId={created['examId']}&subjectId={created['subjectId']}",
            headers=s_hdrs,
        )
        assert meta_unpub.status_code == 200
        assert created["chapterId"] not in {c["chapterId"] for c in meta_unpub.json()["chapters"]}

        admin_still_sees = client.get(f"/api/superadmin/questions/{qid}", headers=a_hdrs)
        assert admin_still_sees.status_code == 200
        assert admin_still_sees.json()["published"] is False

        # Re-publish restores student CPYQB visibility
        repub_res = client.post(
            f"/api/superadmin/questions/{qid}/publish",
            headers=a_hdrs,
            json={"published": True},
        )
        assert repub_res.status_code == 200
        assert repub_res.json()["published"] is True
        stu_after_repub = client.get("/api/cpyqb/questions", headers=s_hdrs)
        assert qid in {q["id"] for q in stu_after_repub.json()["questions"]}
        meta_repub = client.get(
            f"/api/cpyqb/filter-metadata?examId={created['examId']}&subjectId={created['subjectId']}",
            headers=s_hdrs,
        )
        assert created["chapterId"] in {c["chapterId"] for c in meta_repub.json()["chapters"]}

        # 5. DELETE /questions/{id} -> 204; subsequent GET -> 404; removed from student CPYQB
        del_res = client.delete(f"/api/superadmin/questions/{qid}", headers=a_hdrs)
        assert del_res.status_code == 204
        assert del_res.content == b""

        assert client.get(f"/api/superadmin/questions/{qid}", headers=a_hdrs).status_code == 404
        assert client.delete(f"/api/superadmin/questions/{qid}", headers=a_hdrs).status_code == 404
        stu_after_del = client.get("/api/cpyqb/questions", headers=s_hdrs)
        assert qid not in {q["id"] for q in stu_after_del.json()["questions"]}

        # 6. Audit events written for create, update, publish, delete with hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        by_action = {a.get("action") for a in audits}
        assert {"question.create", "question.update", "question.publish", "question.delete"}.issubset(
            by_action
        )
        for act in ("question.create", "question.update", "question.publish", "question.delete"):
            matching = [a for a in audits if a.get("action") == act and a.get("target") == qid]
            assert matching, f"Missing audit row for {act}"
            assert matching[0]["before_hash"] != matching[0]["after_hash"]


def _build_csv(rows_data: list[list[str]]) -> str:
    import csv as _csv
    import io as _io

    buf = _io.StringIO()
    writer = _csv.writer(buf)
    writer.writerow(
        [
            "exam",
            "year",
            "shift",
            "subject",
            "chapter",
            "topic",
            "type",
            "statement_html",
            "option_a",
            "option_b",
            "option_c",
            "option_d",
            "correct_option",
            "correct_numeric",
            "solution_html",
            "difficulty",
        ]
    )
    writer.writerows(rows_data)
    return buf.getvalue()


class TestCsvImport:
    def test_csv_50_rows_3_bad_dry_run_upsert_limits_and_audit(
        self, isolated_crud_http_store
    ):
        from routers.marks_router import get_cpyqb_service
        from services.superadmin_import_service import CSV_MAX_BYTES, CSV_MAX_ROWS

        client, db, _ = isolated_crud_http_store
        a_hdrs = _admin_headers()

        # Build 50 CSV data rows (CSV row numbers 2..51), injecting 3 invalid rows at CSV rows 5, 22, 40
        rows_data = []
        for idx in range(50):
            csv_row_num = idx + 2
            if csv_row_num == 5:
                # Bad exam enum
                rows_data.append(
                    [
                        "UNKNOWN_EXAM",
                        "2025",
                        "Shift 1",
                        "Physics",
                        "Kinematics",
                        "Motion",
                        "MCQ",
                        "<p>Invalid exam row</p>",
                        "1",
                        "2",
                        "3",
                        "4",
                        "A",
                        "",
                        "<p>Sol</p>",
                        "easy",
                    ]
                )
            elif csv_row_num == 22:
                # NAT value outside |value| <= 10^6
                rows_data.append(
                    [
                        "JEE Advanced",
                        "2024",
                        "Paper 1",
                        "Chemistry",
                        "Solutions",
                        "Molarity",
                        "NAT",
                        "<p>Out of bounds NAT row</p>",
                        "",
                        "",
                        "",
                        "",
                        "",
                        "2500000",
                        "<p>Sol</p>",
                        "hard",
                    ]
                )
            elif csv_row_num == 40:
                # Non-integer year
                rows_data.append(
                    [
                        "NEET-UG",
                        "twenty_twenty",
                        "Single",
                        "Biology",
                        "Genetics",
                        "DNA",
                        "MCQ",
                        "<p>Bad year row</p>",
                        "A",
                        "B",
                        "C",
                        "D",
                        "A",
                        "",
                        "<p>Sol</p>",
                        "medium",
                    ]
                )
            elif idx % 5 == 0:
                rows_data.append(
                    [
                        "JEE Main",
                        "2025",
                        f"24 Jan Shift {(idx % 2) + 1}",
                        "Mathematics",
                        "Calculus",
                        "Integrals",
                        "NAT",
                        f"<p>Evaluate $\\int_0^{{{idx}}} x\\,dx$ (item {idx}).</p>",
                        "",
                        "",
                        "",
                        "",
                        "",
                        f"{(idx * idx) / 2.0}",
                        f"<p>Answer is {(idx * idx) / 2.0}.</p>",
                        "medium",
                    ]
                )
            else:
                rows_data.append(
                    [
                        "JEE Main",
                        "2025",
                        "24 Jan Shift 1",
                        "Physics",
                        "Electrostatics",
                        "Potential",
                        "MCQ",
                        f"<p>Sample MCQ question #{idx} with $V = kq/r$.</p>",
                        "kq/r",
                        "2kq/r",
                        "kq/2r",
                        "0",
                        "A",
                        "",
                        f"<p>Standard potential formula #{idx}.</p>",
                        "easy" if idx % 2 == 0 else "hard",
                    ]
                )

        csv_text = _build_csv(rows_data)
        initial_total = len(get_cpyqb_service().questions)

        # 1. dry_run=true -> reports 47 imported, 3 errors with row numbers, writes NOTHING
        dry_res = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": csv_text, "mode": "insert", "dry_run": True},
        )
        assert dry_res.status_code == 200, dry_res.text
        dry_body = dry_res.json()
        assert dry_body["dry_run"] is True
        assert dry_body["imported"] == 47
        assert [e["row"] for e in dry_body["errors"]] == [5, 22, 40]
        assert len(get_cpyqb_service().questions) == initial_total

        # 2. Actual insert -> imports 47 valid rows, reports exact 3 error rows
        ins_res = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": csv_text, "mode": "insert", "dry_run": False},
        )
        assert ins_res.status_code == 200, ins_res.text
        ins_body = ins_res.json()
        assert ins_body["imported"] == 47
        assert ins_body["skipped"] == 0
        assert [e["row"] for e in ins_body["errors"]] == [5, 22, 40]
        assert all(isinstance(e["message"], str) and e["message"] for e in ins_body["errors"])
        after_insert_total = len(get_cpyqb_service().questions)
        assert after_insert_total == initial_total + 47

        # Re-run insert skips all 47 existing rows without duplicating
        reins_res = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": csv_text, "mode": "insert", "dry_run": False},
        )
        assert reins_res.status_code == 200
        assert reins_res.json()["imported"] == 0
        assert reins_res.json()["skipped"] == 47
        assert len(get_cpyqb_service().questions) == after_insert_total

        # 3. Upsert re-run updates cleanly in-place and NEVER duplicates rows
        rows_updated = [list(r) for r in rows_data]
        rows_updated[0][14] = "<p>Upserted solution text.</p>"
        csv_upsert = _build_csv(rows_updated)
        ups_res = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": csv_upsert, "mode": "upsert", "dry_run": False},
        )
        assert ups_res.status_code == 200, ups_res.text
        ups_body = ups_res.json()
        assert ups_body["imported"] == 0
        assert ups_body["updated"] == 47
        assert len(get_cpyqb_service().questions) == after_insert_total

        patched = client.get(
            "/api/superadmin/questions?q=Upserted%20solution%20text",
            headers=a_hdrs,
        )
        # Search matches statement/chapter/topic/id; filter Calculus + year 2025 to verify solution_html
        calc_res = client.get(
            "/api/superadmin/questions?subject=mathematics&chapter=Calculus&year=2025&type=NAT",
            headers=a_hdrs,
        )
        assert patched.status_code == 200
        assert any(
            "<p>Upserted solution text.</p>" in q["solution_html"]
            for q in calc_res.json()["questions"]
        )

        # 4. >2,000 rows -> 422; >1 MB -> 422
        row_template = rows_data[1]
        too_many_rows_csv = _build_csv([row_template] * (CSV_MAX_ROWS + 1))
        over_rows = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": too_many_rows_csv, "mode": "insert", "dry_run": False},
        )
        assert over_rows.status_code == 422

        huge_row = list(row_template)
        huge_row[7] = "<p>" + ("x" * (CSV_MAX_BYTES + 100)) + "</p>"
        oversized_csv = _build_csv([huge_row])
        over_bytes = client.post(
            "/api/superadmin/questions/import-csv",
            headers=a_hdrs,
            json={"csv_text": oversized_csv, "mode": "insert", "dry_run": False},
        )
        assert over_bytes.status_code == 422

        # 5. Audit logs recorded question.import_csv with counts
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        csv_audits = [a for a in audits if a.get("action") == "question.import_csv"]
        assert len(csv_audits) >= 3
        assert any("imported=47" in a.get("detail", "") for a in csv_audits)


@pytest.fixture()
def isolated_reports_docs_env(isolated_crud_http_store, tmp_path: Path, monkeypatch):
    """Isolate PYQ dataset, pyq_reports, pyq_documents, and upload directory."""
    import services.superadmin_import_service as imp_svc
    from services.cpyqb_ctg_service import _STATE as cpyqb_state

    client, db, _ = isolated_crud_http_store
    upload_dir = tmp_path / "pyq_documents"
    upload_dir.mkdir(parents=True, exist_ok=True)
    monkeypatch.setattr(imp_svc, "PYQ_DOCUMENTS_DIR", str(upload_dir))

    backup_cols = {
        col: dict(db._data.get(col, {}))
        for col in ("pyq_reports", "pyq_documents", "children")
    }
    backup_mem_reports = list(cpyqb_state.get("pyq_reports", []))
    db._data["pyq_reports"] = {}
    db._data["pyq_documents"] = {}
    cpyqb_state["pyq_reports"] = []
    try:
        yield client, db, upload_dir
    finally:
        for col, data in backup_cols.items():
            db._data[col] = data
        cpyqb_state["pyq_reports"] = backup_mem_reports


class TestReportsAndDocuments:
    def test_reports_docs_coverage_dedup_resolution_and_pdf_validation(
        self, isolated_reports_docs_env
    ):
        import hashlib
        from routers.marks_router import get_cpyqb_service

        client, db, upload_dir = isolated_reports_docs_env
        a_hdrs = _admin_headers()

        # 1. Seed deterministic bank snapshot to verify hand-computed coverage numbers
        cpyqb = get_cpyqb_service()
        dup_stmt = "<p>Find the kinetic energy of a rolling solid cylinder.</p>"
        dup_sha1 = hashlib.sha1(dup_stmt.encode("utf-8")).hexdigest()
        seeded_dataset = {
            "pyq_questions": [
                {
                    "id": "q_cov_1",
                    "examId": "jee_main",
                    "exam": "JEE Main",
                    "subjectId": "physics",
                    "subject": "Physics",
                    "chapterId": "rotational_motion",
                    "chapter": "Rotational Motion",
                    "topicId": "rolling",
                    "topic": "Rolling Motion",
                    "year": 2022,
                    "shift": "S1",
                    "type": "MCQ",
                    "difficulty": "easy",
                    "statementHtml": dup_stmt,
                    "options": [{"key": "A", "html": "1"}, {"key": "B", "html": "2"}],
                    "correctOption": "A",
                    "solutionHtml": "<p>Sol 1</p>",
                    "sourceRef": "NTA 2022",
                    "published": True,
                },
                {
                    "id": "q_cov_2",
                    "examId": "jee_main",
                    "exam": "JEE Main",
                    "subjectId": "physics",
                    "subject": "Physics",
                    "chapterId": "kinematics",
                    "chapter": "Kinematics",
                    "topicId": "projectile",
                    "topic": "Projectile",
                    "year": 2025,
                    "shift": "S2",
                    "type": "MCQ",
                    "difficulty": "hard",
                    "statementHtml": dup_stmt,  # duplicate statement
                    "options": [{"key": "A", "html": "1"}, {"key": "B", "html": "2"}],
                    "correctOption": "B",
                    "solutionHtml": "",  # missing solution
                    "sourceRef": "NTA 2025",
                    "published": True,
                },
                {
                    "id": "q_cov_3",
                    "examId": "jee_main",
                    "exam": "JEE Main",
                    "subjectId": "physics",
                    "subject": "Physics",
                    "chapterId": "kinematics",
                    "chapter": "Kinematics",
                    "topicId": "motion",
                    "topic": "1D Motion",
                    "year": 2023,
                    "shift": "S1",
                    "type": "MCQ",
                    "difficulty": "",  # missing difficulty tag
                    "statementHtml": "<p>Distinct kinematics problem.</p>",
                    "options": [{"key": "A", "html": "1"}, {"key": "B", "html": "2"}],
                    "correctOption": "A",
                    "solutionHtml": "<p>Sol 3</p>",
                    "sourceRef": "NTA 2023",
                    "published": True,
                },
                {
                    "id": "q_cov_4",
                    "examId": "jee_main",
                    "exam": "JEE Main",
                    "subjectId": "physics",
                    "subject": "Physics",
                    "chapterId": "optics",
                    "chapter": "Ray Optics",
                    "topicId": "refraction",
                    "topic": "Snell Law",
                    "year": 2024,
                    "shift": "S1",
                    "type": "MCQ",
                    "difficulty": "medium",
                    "statementHtml": "<p>Light enters glass of index 1.5.</p>",
                    "options": [{"key": "A", "html": "1"}, {"key": "B", "html": "2"}],
                    "correctOption": "A",
                    "solutionHtml": "",  # missing solution
                    "sourceRef": "NTA 2024",
                    "published": True,
                },
                {
                    "id": "q_cov_5",
                    "examId": "neet",
                    "exam": "NEET-UG",
                    "subjectId": "biology",
                    "subject": "Biology",
                    "chapterId": "genetics",
                    "chapter": "Genetics",
                    "topicId": "dna",
                    "topic": "DNA",
                    "year": 2024,
                    "shift": "Single",
                    "type": "MCQ",
                    "difficulty": "easy",
                    "statementHtml": "<p>Which enzyme joins Okazaki fragments?</p>",
                    "options": [{"key": "A", "html": "Ligase"}, {"key": "B", "html": "Helicase"}],
                    "correctOption": "A",
                    "solutionHtml": "<p>DNA ligase joins fragments.</p>",
                    "sourceRef": "NTA NEET 2024",
                    "published": True,
                },
            ],
            "ncert_modules": [],
            "colleges": [],
        }
        cpyqb.save_dataset(seeded_dataset)

        cov_res = client.get("/api/superadmin/pyq-coverage", headers=a_hdrs)
        assert cov_res.status_code == 200, cov_res.text
        cov = cov_res.json()
        assert cov["totalQuestions"] == 5
        by_es = {(r["exam"], r["subject"]): r for r in cov["by_exam_subject"]}

        jm_phy = by_es[("JEE Main", "Physics")]
        assert jm_phy["questions_count"] == 4
        assert jm_phy["chapters_covered"] == 3  # Rotational Motion, Kinematics, Ray Optics
        assert jm_phy["year_min"] == 2022
        assert jm_phy["year_max"] == 2025
        assert jm_phy["year_range"] == "2022-2025"
        assert jm_phy["pct_with_solutions"] == 50.0  # 2 / 4
        assert jm_phy["pct_with_difficulty"] == 75.0  # 3 / 4
        assert jm_phy["duplicate_candidates_count"] == 1
        assert jm_phy["duplicate_statement_candidates"][0]["sha1"] == dup_sha1
        assert sorted(jm_phy["duplicate_statement_candidates"][0]["question_ids"]) == [
            "q_cov_1",
            "q_cov_2",
        ]

        neet_bio = by_es[("NEET-UG", "Biology")]
        assert neet_bio["questions_count"] == 1
        assert neet_bio["pct_with_solutions"] == 100.0
        assert neet_bio["pct_with_difficulty"] == 100.0

        # 2. Student files duplicate reports -> GET /pyq-reports deduplicates newest first & paginates
        stu1 = _student_headers("stu_rep_1")
        stu2 = _student_headers("stu_rep_2")
        for hdr, note in (
            (stu1, "First report saying wrong key"),
            (stu2, "Second student also sees wrong key"),
        ):
            rf = client.post(
                "/api/cpyqb/questions/q_cov_1/report",
                headers=hdr,
                json={"reason": "wrong_answer", "note": note},
            )
            assert rf.status_code == 200, rf.text
        # Distinct issue_type on same question stays separate
        rf3 = client.post(
            "/api/cpyqb/questions/q_cov_1/report",
            headers=stu1,
            json={"reason": "typo", "note": "Typo in option B"},
        )
        assert rf3.status_code == 200

        rep_list = client.get("/api/superadmin/pyq-reports?limit=1&offset=0", headers=a_hdrs)
        assert rep_list.status_code == 200, rep_list.text
        rl_body = rep_list.json()
        assert rl_body["total"] == 2  # 3 raw reports -> 2 deduplicated (wrong_answer + typo)
        assert len(rl_body["reports"]) == 1  # paginated by limit=1
        assert rl_body["reports"][0]["issue_type"] == "typo"  # newest first

        rep_page2 = client.get("/api/superadmin/pyq-reports?limit=1&offset=1", headers=a_hdrs)
        assert rep_page2.status_code == 200
        grouped_wrong = rep_page2.json()["reports"][0]
        assert grouped_wrong["issue_type"] == "wrong_answer"
        assert grouped_wrong["occurrences"] == 2
        wrong_rep_id = grouped_wrong["report_id"]

        # Resolve without note -> 422
        assert (
            client.post(
                f"/api/superadmin/pyq-reports/{wrong_rep_id}/resolve",
                headers=a_hdrs,
                json={"resolution": "fixed", "note": ""},
            ).status_code
            == 422
        )

        # Resolve with resolution="fixed" + corrected payload updates question durably & audits both
        res_ok = client.post(
            f"/api/superadmin/pyq-reports/{wrong_rep_id}/resolve",
            headers=a_hdrs,
            json={
                "resolution": "fixed",
                "note": "Corrected answer option to B",
                "corrected": {"correct_option": "B", "difficulty": "medium"},
            },
        )
        assert res_ok.status_code == 200, res_ok.text
        res_body = res_ok.json()
        assert res_body["resolution"] == "fixed"
        assert res_body["status"] == "resolved"
        assert res_body["before_hash"] != res_body["after_hash"]
        assert res_body["corrected_question"]["correct_option"] == "B"

        # Question store updated & duplicate open reports in group closed
        q_after = client.get("/api/superadmin/questions/q_cov_1", headers=a_hdrs).json()
        assert q_after["correct_option"] == "B"
        open_after = client.get("/api/superadmin/pyq-reports?status=open", headers=a_hdrs).json()
        assert [r["issue_type"] for r in open_after["reports"]] == ["typo"]

        # 3. Document upload pre-write validation & metadata listing
        # 3a. .pdf filename with PNG magic bytes -> 422 BEFORE persisting any file or metadata
        png_disguised = b"\x89PNG\r\n\x1a\nfake-png-content"
        bad_magic = client.post(
            "/api/superadmin/pyq-documents/upload",
            headers=a_hdrs,
            data={"examId": "jee_main", "year": "2025"},
            files={"file": ("fake_paper.pdf", png_disguised, "application/pdf")},
        )
        assert bad_magic.status_code == 422
        assert list(upload_dir.iterdir()) == []
        assert len(list(db.collection("pyq_documents").stream())) == 0

        # 3b. Non-.pdf extension -> 422 BEFORE persisting
        bad_ext = client.post(
            "/api/superadmin/pyq-documents",
            headers=a_hdrs,
            data={"examId": "jee_main", "year": "2025"},
            files={"file": ("paper.txt", b"%PDF-1.4 payload", "text/plain")},
        )
        assert bad_ext.status_code == 422
        assert list(upload_dir.iterdir()) == []

        # 3c. >25 MB payload (26 MB) -> 413 BEFORE persisting
        oversized_pdf = b"%PDF-1.4\n" + (b"0" * (26 * 1024 * 1024))
        too_big = client.post(
            "/api/superadmin/pyq-documents/upload",
            headers=a_hdrs,
            data={"examId": "jee_main", "year": "2025"},
            files={"file": ("huge_paper.pdf", oversized_pdf, "application/pdf")},
        )
        assert too_big.status_code == 413
        assert list(upload_dir.iterdir()) == []
        assert len(list(db.collection("pyq_documents").stream())) == 0

        # 3d. Valid %PDF uploaded to /pyq-documents and /pyq-documents/upload
        valid_pdf = b"%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n"
        expected_sha256 = hashlib.sha256(valid_pdf).hexdigest()
        up_res = client.post(
            "/api/superadmin/pyq-documents/upload",
            headers=a_hdrs,
            data={"exam": "JEE Main", "year": "2025", "shift": "24 Jan S1"},
            files={"file": ("../jee main 2025.pdf", valid_pdf, "application/pdf")},
        )
        assert up_res.status_code == 200, up_res.text
        doc_meta = up_res.json()["document"]
        assert doc_meta["sha256"] == expected_sha256
        assert doc_meta["size"] == len(valid_pdf)
        assert doc_meta["exam"] == "JEE Main"
        assert doc_meta["year"] == 2025
        assert doc_meta["shift"] == "24 Jan S1"
        assert doc_meta["uploaded_by"] == "admin@eklavya.ai"
        assert (upload_dir / doc_meta["filename"]).exists()
        assert (upload_dir / doc_meta["filename"]).read_bytes() == valid_pdf

        # GET /pyq-documents lists metadata with sha256
        docs_list = client.get("/api/superadmin/pyq-documents", headers=a_hdrs)
        assert docs_list.status_code == 200, docs_list.text
        docs_body = docs_list.json()
        assert docs_body["totalCount"] == 1
        assert docs_body["documents"][0]["sha256"] == expected_sha256
        assert docs_body["documents"][0]["document_id"] == doc_meta["document_id"]

        # Verify audit rows exist for RESOLVE_PYQ_REPORT and UPLOAD_PYQ_DOC with hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        res_audits = [a for a in audits if a.get("action") == "RESOLVE_PYQ_REPORT"]
        doc_audits = [a for a in audits if a.get("action") == "UPLOAD_PYQ_DOC"]
        assert res_audits and res_audits[0]["before_hash"] != res_audits[0]["after_hash"]
        assert doc_audits and doc_audits[0]["target"] == doc_meta["document_id"]
