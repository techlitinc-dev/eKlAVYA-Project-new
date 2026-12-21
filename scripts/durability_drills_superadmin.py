#!/usr/bin/env python3
"""
Task 10.4 — Persistence & Durability Drills for SuperAdmin Control Plane.

Executes all 3 durability drills against real uvicorn processes (with
IN_MEMORY_PERSIST=true + canonical JSON stores backed up & restored cleanly):

  1. Restart drill:
     - Create flashcard, edit college cutoff, update system config, import 10 CSV questions.
     - Wait for snapshot flush, SIGTERM backend #1, boot fresh backend #2 on same stores.
     - Verify all 4 mutations survive restart across both SuperAdmin and Student endpoints.
  2. Audit drill:
     - Perform 5 sequential mutations and query `superadmin_audit` (`audit_logs` read surface).
     - Assert 5 rows in reverse-chronological order, plus exact SHA-256 verification of
       `before_hash` and `after_hash` against canonical JSON of each touched record.
  3. Idempotency drill:
     - Replay `POST /api/superadmin/users/action` (`award_xp`) with identical `Idempotency-Key`.
     - Verify XP is credited once, while a distinct key credits normally.

Writes machine-readable report to ``artifacts/qa/superadmin/durability_drills_report.json``.
"""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
BACKEND_DIR = ROOT / "Backend"
PYTHON_BIN = BACKEND_DIR / "venv_linux" / "bin" / "python3"
DATA_FLASHCARDS = BACKEND_DIR / "data" / "flashcards.json"
DATA_PYQ_COLLEGES = BACKEND_DIR / "data" / "pyq_and_colleges.json"
REPORT_PATH = ROOT / "artifacts" / "qa" / "superadmin" / "durability_drills_report.json"

PORT = int(os.getenv("DRILL_BACKEND_PORT", "8012"))
BASE_URL = f"http://127.0.0.1:{PORT}"
ADMIN_EMAIL = os.getenv("E2E_SUPERADMIN_EMAIL", "admin@eklavya.ai")
ADMIN_PASSWORD = os.getenv("E2E_SUPERADMIN_PASSWORD", "SuperAdmin123!")

results: List[Dict[str, Any]] = []


def canonical_hash(payload: Any) -> str:
    """Exact mirror of Backend canonical JSON SHA-256 helper."""
    encoded = json.dumps(payload, sort_keys=True, default=str, separators=(",", ":"))
    return hashlib.sha256(encoded.encode("utf-8")).hexdigest()


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append({"name": name, "status": "PASS" if ok else "FAIL", "detail": str(detail)})
    print(f"{'PASS' if ok else 'FAIL'}  {name}{f' — {detail}' if detail else ''}")
    if not ok:
        raise AssertionError(f"Drill failed: {name} ({detail})")


def http_json(
    method: str,
    path: str,
    *,
    token: Optional[str] = None,
    body: Optional[Dict[str, Any]] = None,
    headers: Optional[Dict[str, str]] = None,
) -> Tuple[int, Dict[str, Any]]:
    url = f"{BASE_URL}{path}"
    req_headers: Dict[str, str] = {"Accept": "application/json"}
    if token:
        req_headers["Authorization"] = f"Bearer {token}"
    if headers:
        req_headers.update(headers)
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        req_headers["Content-Type"] = "application/json"

    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            raw = resp.read().decode("utf-8")
            parsed = json.loads(raw) if raw.strip() else {}
            return resp.status, parsed
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8")
        try:
            parsed = json.loads(raw) if raw.strip() else {}
        except ValueError:
            parsed = {"raw": raw}
        return err.code, parsed


def wait_ready(timeout_s: float = 30.0) -> None:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        try:
            code, payload = http_json("GET", "/ready")
            if code == 200 and payload.get("status") == "ready":
                return
        except Exception:
            pass
        time.sleep(0.35)
    raise TimeoutError(f"Backend did not become ready at {BASE_URL}/ready within {timeout_s}s")


def start_backend(snapshot_dir: Path) -> subprocess.Popen[bytes]:
    env = dict(os.environ)
    env.update(
        {
            "ENVIRONMENT": "development",
            "TESTING_MODE": "false",
            "REPOSITORY_BACKEND": "memory",
            "IN_MEMORY_PERSIST": "true",
            "IN_MEMORY_SNAPSHOT_DIR": str(snapshot_dir),
            "FIREBASE_CREDENTIALS_PATH": str(snapshot_dir / "nonexistent-sa.json"),
            "FIREBASE_SERVICE_ACCOUNT_PATH": str(snapshot_dir / "nonexistent-sa.json"),
            "DEMO_SEEDING": "true",
            "SEED_ON_STARTUP": "true",
            "MOCK_PROVIDERS": "true",
            "HERMES_MOCK": "true",
        }
    )
    proc = subprocess.Popen(
        [
            str(PYTHON_BIN),
            "-m",
            "uvicorn",
            "main:app",
            "--host",
            "127.0.0.1",
            "--port",
            str(PORT),
            "--log-level",
            "warning",
        ],
        cwd=str(BACKEND_DIR),
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    wait_ready()
    return proc


def stop_backend(proc: Optional[subprocess.Popen[bytes]]) -> None:
    if proc is None or proc.poll() is not None:
        return
    try:
        os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
    except Exception:
        proc.terminate()
    try:
        proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except Exception:
            proc.kill()
        proc.wait(timeout=5)


def build_10_csv_questions(stamp: int, unique_year: int) -> str:
    header = (
        "exam,year,shift,subject,chapter,topic,type,statement_html,"
        "option_a,option_b,option_c,option_d,correct_option,correct_numeric,solution_html,difficulty"
    )
    rows = [header]
    for idx in range(1, 11):
        rows.append(
            f"JEE Main,{unique_year},Shift 1,Physics,Drill Chapter {stamp},"
            f"Drill Topic {idx},MCQ,"
            f"\"<p>Drill104-{stamp}-Q{idx}: A particle moves with $v={idx}t$.</p>\","
            f"\"{idx} m/s\",\"{idx + 1} m/s\",\"{idx + 2} m/s\",\"{idx + 3} m/s\","
            f"A,,\"<p>Direct evaluation gives ${idx}$ m/s.</p>\",medium"
        )
    return "\n".join(rows) + "\n"


def run_drills() -> None:
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    tmp_dir = Path(tempfile.mkdtemp(prefix="eklavya_drill_104_"))
    snapshot_dir = tmp_dir / "snapshot"
    snapshot_dir.mkdir(parents=True, exist_ok=True)

    backup_flashcards = tmp_dir / "flashcards.json.bak"
    backup_pyq = tmp_dir / "pyq_and_colleges.json.bak"
    shutil.copy2(DATA_FLASHCARDS, backup_flashcards)
    shutil.copy2(DATA_PYQ_COLLEGES, backup_pyq)

    proc: Optional[subprocess.Popen[bytes]] = None
    stamp = int(time.time())
    unique_year = 2043

    try:
        # ── Boot Process #1 ──────────────────────────────────────────────────
        proc = start_backend(snapshot_dir)
        check("Boot #1: uvicorn started and /ready responded 200", True)

        code, admin_login = http_json(
            "POST",
            "/api/superadmin/login",
            body={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
        )
        admin_token = admin_login.get("token")
        check("Boot #1: SuperAdmin login succeeded", code == 200 and bool(admin_token))

        # Provision an isolated free parent + child so config turn-cap reflects cleanly
        p_email = f"drill104.parent.{stamp}@example.com"
        p_pass = "DrillParent123!"
        c_email = f"drill104.child.{stamp}@example.com"
        c_pass = "DrillChild123!"
        c_user = f"drill104_{stamp}"

        code, _ = http_json(
            "POST",
            "/api/auth/register/parent/email",
            body={"email": p_email, "password": p_pass, "language": "en"},
        )
        check("Fixture: isolated parent registered", code == 201, f"HTTP {code}")
        code, p_login = http_json(
            "POST",
            "/api/auth/login/email",
            body={"email": p_email, "password": p_pass},
        )
        p_token = p_login["token"]

        code, c_res = http_json(
            "POST",
            "/api/parent/children/create",
            token=p_token,
            body={
                "name": f"Drill Child {stamp}",
                "email": c_email,
                "age": 16,
                "grade": 11,
                "current_level": "beginner",
                "username": c_user,
                "password": c_pass,
            },
        )
        check("Fixture: isolated free student created", code in (200, 201), f"HTTP {code}")
        child_id = c_res["child_id"]

        # ── DRILL 1 (Writes before restart) ──────────────────────────────────
        fc_title = f"Drill104 Torque Card {stamp}"
        code, fc_res = http_json(
            "POST",
            "/api/superadmin/flashcards",
            token=admin_token,
            body={
                "subject": "Physics",
                "chapter": "Rotational Motion",
                "topic_name": f"Drill Topic {stamp}",
                "title": fc_title,
                "front_text": f"Drill104-{stamp}: Define angular momentum $L$.",
                "back_formula_html": "<p>$L = I\\omega$</p>",
                "key_takeaways": ["Vector conserved when net external torque is zero"],
            },
        )
        check("Drill 1 (write 1/4): create flashcard", code == 201, f"card_id={fc_res.get('card', {}).get('card_id')}")
        fc_card = fc_res["card"]
        fc_id = fc_card["card_id"]
        fc_subject_id = fc_card["subjectId"]
        fc_chapter_id = fc_card["chapterId"]

        code, col_res = http_json(
            "PUT",
            "/api/superadmin/colleges/iit_bombay",
            token=admin_token,
            body={"branch": "CSE", "category": "General", "year": 2025, "closing_rank": 77},
        )
        check("Drill 1 (write 2/4): update college cutoff", code == 200 and col_res.get("status") is True)

        code, cfg_res = http_json(
            "PUT",
            "/api/superadmin/system-config",
            token=admin_token,
            body={"hermes_free_daily_turns": 11, "mastery_threshold_pct": 86.0},
        )
        check(
            "Drill 1 (write 3/4): update system config",
            code == 200 and cfg_res.get("config", {}).get("hermes_free_daily_turns") == 11,
        )

        csv_text = build_10_csv_questions(stamp, unique_year)
        code, imp_res = http_json(
            "POST",
            "/api/superadmin/questions/import-csv",
            token=admin_token,
            body={"csv_text": csv_text, "mode": "insert", "dry_run": False},
        )
        check(
            "Drill 1 (write 4/4): import 10 CSV questions",
            code in (200, 201) and imp_res.get("imported") == 10 and not imp_res.get("errors"),
            f"imported={imp_res.get('imported')}, errors={len(imp_res.get('errors') or [])}",
        )

        # Wait >1.0s so _SnapshotStore flushes system/config, users & audit_events to disk
        time.sleep(1.5)
        stop_backend(proc)
        proc = None

        # ── Boot Process #2 & Verify Persistence ───────────────────────────────
        proc = start_backend(snapshot_dir)
        check("Boot #2: backend restarted cleanly on persisted stores", True)

        code, admin_login2 = http_json(
            "POST",
            "/api/superadmin/login",
            body={"email": ADMIN_EMAIL, "password": ADMIN_PASSWORD},
        )
        admin_token2 = admin_login2.get("token")
        check("Boot #2: SuperAdmin re-authenticated", code == 200 and bool(admin_token2))

        code, child_login2 = http_json(
            "POST",
            "/api/auth/login/child",
            body={"email": c_email, "password": c_pass},
        )
        student_token = child_login2.get("token")
        check("Boot #2: isolated free student re-authenticated across restart", code == 200 and bool(student_token))

        # Verify Flashcard persisted on Admin & Student endpoints
        code, adm_fc = http_json(
            "GET",
            f"/api/superadmin/flashcards?chapter={urllib.parse.quote('Rotational Motion')}&limit=200",
            token=admin_token2,
        )
        fc_admin_found = any(item.get("card_id") == fc_id for item in adm_fc.get("items", []))
        code, stu_fc = http_json(
            "GET",
            f"/api/rfc/subject/{fc_subject_id}/chapter/{fc_chapter_id}/cards",
            token=student_token,
        )
        fc_stu_found = any(c.get("cardId") == fc_id for c in stu_fc.get("cards", []))
        check(
            "Drill 1 (verify 1/4): flashcard persists after restart on admin & student RFC surface",
            fc_admin_found and fc_stu_found,
            f"admin={fc_admin_found}, student={fc_stu_found}",
        )

        # Verify College Cutoff persisted on Admin & Student endpoints
        code, adm_cols = http_json("GET", "/api/superadmin/colleges?q=iit_bombay", token=admin_token2)
        iitb_admin = next((c for c in adm_cols.get("items", []) if c.get("id") == "iit_bombay"), {})
        cse_admin = next((b for b in iitb_admin.get("branches", []) if b.get("branchCode") == "CSE"), {})
        admin_rank = cse_admin.get("cutoffs", {}).get("2025", {}).get("General")

        code, stu_cols = http_json(
            "GET",
            "/api/ai-hub/colleges/cutoffs?collegeId=iit_bombay&category=General&studentAir=77",
            token=student_token,
        )
        iitb_stu = next((c for c in stu_cols.get("colleges", []) if c.get("id") == "iit_bombay"), {})
        cse_stu = next((b for b in iitb_stu.get("branches", []) if b.get("branchCode") == "CSE"), {})
        stu_rank = cse_stu.get("cutoffs", {}).get("2025", {}).get("General")
        check(
            "Drill 1 (verify 2/4): college cutoff (77) persists after restart on admin & student explorer",
            admin_rank == 77 and stu_rank == 77 and cse_stu.get("cutoffForCategory") == 77 and cse_stu.get("isEligible") is True,
            f"admin_rank={admin_rank}, stu_rank={stu_rank}, eligible={cse_stu.get('isEligible')}",
        )

        # Verify System Config persisted on Admin & Student runtime
        code, adm_cfg = http_json("GET", "/api/superadmin/system-config", token=admin_token2)
        persisted_turns = adm_cfg.get("config", {}).get("hermes_free_daily_turns")
        persisted_mastery = adm_cfg.get("config", {}).get("mastery_threshold_pct")
        code, stu_ent = http_json("GET", "/api/hermes/entitlements", token=student_token)
        code, stu_today = http_json("GET", "/api/hermes/today", token=student_token)
        check(
            "Drill 1 (verify 3/4): system config persists after restart and enforces on student surfaces",
            persisted_turns == 11
            and persisted_mastery == 86.0
            and stu_ent.get("hermes_chat_daily_cap") == 11
            and stu_today.get("chat_daily_cap") == 11,
            f"config_turns={persisted_turns}, ent_cap={stu_ent.get('hermes_chat_daily_cap')}, today_cap={stu_today.get('chat_daily_cap')}",
        )

        # Verify 10 imported CSV questions persisted on Admin & Student CPYQB
        code, adm_qs = http_json(
            "GET", f"/api/superadmin/questions?year={unique_year}&limit=50", token=admin_token2
        )
        code, stu_qs = http_json(
            "GET",
            f"/api/cpyqb/questions?examId=jee_main&subjectId=physics&years={unique_year}&limit=50",
            token=student_token,
        )
        check(
            "Drill 1 (verify 4/4): 10 imported CSV questions persist after restart on admin & student CPYQB",
            adm_qs.get("total") == 10 and stu_qs.get("totalCount") == 10,
            f"admin_total={adm_qs.get('total')}, student_totalCount={stu_qs.get('totalCount')}",
        )

        # ── DRILL 2 (Audit Drill: 5 mutations, ordering, canonical hashes) ─────
        expected_audit_chain: List[Dict[str, str]] = []

        # Mutation 1: Create flashcard
        code, m1 = http_json(
            "POST",
            "/api/superadmin/flashcards",
            token=admin_token2,
            body={
                "subject": "Chemistry",
                "chapter": "Thermodynamics",
                "topic_name": f"Entropy {stamp}",
                "title": f"Audit Card {stamp}",
                "front_text": "Second law of thermodynamics for isolated system",
                "back_formula_html": "<p>$\\Delta S_{univ} \\ge 0$</p>",
            },
        )
        check("Drill 2 (mutation 1/5): create audit flashcard", code == 201)
        audit_card = m1["card"]
        expected_audit_chain.append(
            {
                "action": "flashcard.create",
                "before_hash": canonical_hash(None),
                "after_hash": canonical_hash(audit_card),
            }
        )

        # Mutation 2: Update college cutoff
        code, cols_pre = http_json("GET", "/api/superadmin/colleges?q=iit_delhi", token=admin_token2)
        before_iitd = next(c for c in cols_pre["items"] if c["id"] == "iit_delhi")
        code, m2 = http_json(
            "PUT",
            "/api/superadmin/colleges/iit_delhi",
            token=admin_token2,
            body={"branch": "CSE", "category": "General", "year": 2025, "closing_rank": 125},
        )
        check("Drill 2 (mutation 2/5): update IIT Delhi cutoff", code == 200)
        after_iitd = m2["college"]
        expected_audit_chain.append(
            {
                "action": "college.cutoff.update",
                "before_hash": canonical_hash(before_iitd),
                "after_hash": canonical_hash(after_iitd),
            }
        )

        # Mutation 3: Update system config
        code, cfg_pre = http_json("GET", "/api/superadmin/system-config", token=admin_token2)
        before_cfg = cfg_pre["config"]
        code, m3 = http_json(
            "PUT",
            "/api/superadmin/system-config",
            token=admin_token2,
            body={"hermes_free_daily_turns": 7},
        )
        check("Drill 2 (mutation 3/5): update system config", code == 200)
        after_cfg = m3["config"]
        expected_audit_chain.append(
            {
                "action": "config.update",
                "before_hash": canonical_hash(before_cfg),
                "after_hash": canonical_hash(after_cfg),
            }
        )

        # Mutation 4: Award XP to student
        code, gam_pre = http_json("GET", "/api/hermes/gamification", token=student_token)
        xp_start = int(gam_pre.get("xp", 0))
        code, m4 = http_json(
            "POST",
            "/api/superadmin/users/action",
            token=admin_token2,
            body={
                "action": "award_xp",
                "target_id": child_id,
                "target_role": "student",
                "amount": 25,
                "reason": "audit drill xp",
            },
        )
        check("Drill 2 (mutation 4/5): award_xp", code == 200 and m4.get("xp_total") == xp_start + 25)
        expected_audit_chain.append(
            {
                "action": "AWARD_XP",
                "before_hash": canonical_hash({"xp": xp_start}),
                "after_hash": canonical_hash({"xp": xp_start + 25}),
            }
        )

        # Mutation 5: Delete audit flashcard
        code, _ = http_json(
            "DELETE",
            f"/api/superadmin/flashcards/{audit_card['card_id']}",
            token=admin_token2,
        )
        check("Drill 2 (mutation 5/5): delete audit flashcard", code in (200, 204))
        expected_audit_chain.append(
            {
                "action": "flashcard.delete",
                "before_hash": canonical_hash(audit_card),
                "after_hash": canonical_hash(None),
            }
        )

        # Query audit read surface (`audit_logs` from /api/superadmin/system-config)
        code, audit_surface = http_json("GET", "/api/superadmin/system-config", token=admin_token2)
        audit_items = audit_surface.get("audit_logs", {}).get("items", [])
        top5 = audit_items[:5]
        expected_newest_first = list(reversed(expected_audit_chain))

        order_ok = [e.get("action") for e in top5] == [e["action"] for e in expected_newest_first]
        timestamps_ok = all(
            str(top5[i].get("timestamp", "")) >= str(top5[i + 1].get("timestamp", ""))
            for i in range(4)
        )
        mismatches = []
        for i in range(min(5, len(top5))):
            act = top5[i].get("action")
            exp = expected_newest_first[i]
            b_ok = top5[i].get("before_hash") == exp["before_hash"]
            a_ok = top5[i].get("after_hash") == exp["after_hash"]
            if not (b_ok and a_ok):
                mismatches.append(f"idx={i} {act}: before_ok={b_ok} after_ok={a_ok}")
        hashes_ok = len(top5) == 5 and len(mismatches) == 0
        check(
            "Drill 2 (verify): superadmin_audit read surface returns 5 rows in newest-first order with canonical SHA-256 hashes",
            len(top5) == 5 and order_ok and timestamps_ok and hashes_ok,
            f"actions={[e.get('action') for e in top5]}, mismatches={mismatches}",
        )

        # ── DRILL 3 (Idempotency Drill: double-click award_xp replay) ─────────
        code, gam_before_idem = http_json("GET", "/api/hermes/gamification", token=student_token)
        xp_before_idem = int(gam_before_idem["xp"])
        idem_key = f"drill104-idem-{uuid.uuid4().hex}"
        idem_body = {
            "action": "award_xp",
            "target_id": child_id,
            "target_role": "student",
            "amount": 50,
            "reason": "double click idempotency drill",
        }

        code1, res1 = http_json(
            "POST",
            "/api/superadmin/users/action",
            token=admin_token2,
            headers={"Idempotency-Key": idem_key},
            body=idem_body,
        )
        code2, res2 = http_json(
            "POST",
            "/api/superadmin/users/action",
            token=admin_token2,
            headers={"Idempotency-Key": idem_key},
            body=idem_body,
        )
        code, gam_after_replay = http_json("GET", "/api/hermes/gamification", token=student_token)
        xp_after_replay = int(gam_after_replay["xp"])

        # Distinct key should apply normally
        code3, res3 = http_json(
            "POST",
            "/api/superadmin/users/action",
            token=admin_token2,
            headers={"Idempotency-Key": f"drill104-fresh-{uuid.uuid4().hex}"},
            body=idem_body,
        )
        code, gam_after_distinct = http_json("GET", "/api/hermes/gamification", token=student_token)
        xp_after_distinct = int(gam_after_distinct["xp"])

        check(
            "Drill 3: replayed award_xp with same Idempotency-Key credits XP once; distinct key credits again",
            code1 == 200
            and code2 == 200
            and code3 == 200
            and res1.get("xp_total") == xp_before_idem + 50
            and res2.get("xp_total") == xp_before_idem + 50
            and xp_after_replay == xp_before_idem + 50
            and xp_after_distinct == xp_before_idem + 100,
            f"before={xp_before_idem}, after_replay={xp_after_replay}, after_distinct={xp_after_distinct}",
        )
    finally:
        stop_backend(proc)
        shutil.copy2(backup_flashcards, DATA_FLASHCARDS)
        shutil.copy2(backup_pyq, DATA_PYQ_COLLEGES)
        shutil.rmtree(tmp_dir, ignore_errors=True)


if __name__ == "__main__":
    started = time.monotonic()
    exit_code = 0
    try:
        run_drills()
    except Exception as exc:
        results.append({"name": "Durability drills suite", "status": "FAIL", "detail": str(exc)})
        print(f"FAIL  {exc}", file=sys.stderr)
        exit_code = 1

    report = {
        "suite": "superadmin-durability-drills-task-10-4",
        "durationSeconds": round(time.monotonic() - started, 2),
        "passed": sum(1 for r in results if r["status"] == "PASS"),
        "failed": sum(1 for r in results if r["status"] == "FAIL"),
        "results": results,
    }
    REPORT_PATH.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"\nDurability Drills Summary: {report['passed']} passed, {report['failed']} failed ({report['durationSeconds']}s)")
    sys.exit(exit_code)
