"""
Study Materials Service

Curated study materials for the Student Study Schedule page. Materials are
stored in Backend/data/study_materials.json (seeded by
scripts/generate_study_materials_seed.py), matched dynamically to a student's
scheduled topic (exam + subject + topic/micro-topics), and augmented with
questions from the curated PYQ bank (Backend/data/pyq_and_colleges.json).

Source URLs are re-checked at serve time; materials whose URLs cannot be
opened are flagged unavailable so the UI shows "Material not available yet"
instead of a dead link.

Completion tracking mirrors the cpyqb pattern: in-memory state, persisted to
Firestore when initialized.

Author: eKlAVYA Backend
Version: 1.0.0
"""

import json
import logging
import os
import re
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple

from models.study_materials_models import StudyMaterial, MaterialType

logger = logging.getLogger(__name__)

DATA_FILE = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "data",
    "study_materials.json",
)

PYQ_DATA_FILE = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "data",
    "pyq_and_colleges.json",
)

STATE: Dict[str, Any] = {
    "material_progress": {},   # {student_id: {material_id: progress dict}}
}

URL_CHECK_TIMEOUT_S = 4
URL_CHECK_TTL_S = 600        # cache availability results for 10 minutes
_url_cache: Dict[str, Tuple[bool, float]] = {}
_url_cache_lock = threading.Lock()


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _try_get_db():
    """Return Firestore client if initialized and reachable, else None."""
    try:
        from utils.firebase_config import get_firestore_client, is_firebase_initialized
        if is_firebase_initialized():
            return get_firestore_client()
    except Exception as exc:
        logger.debug(f"Firestore unavailable, using in-memory store: {exc}")
    return None


def _normalize(text: str) -> str:
    """Lowercase, strip punctuation, collapse whitespace."""
    text = text.lower()
    text = re.sub(r"[^a-z0-9\s]", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def _split_topic_phrases(topic: str, subtopics: List[str]) -> List[str]:
    """Split a scheduled topic like 'Chemical Kinetics & Equilibrium' into
    atomic phrases using separators, and append the subtopics verbatim."""
    parts = re.split(r"\s*(?:&|,|\bvs\b|\band\b|\+\s*)\s*", topic, flags=re.IGNORECASE)
    phrases = [_normalize(p) for p in parts if p and p.strip()]
    phrases.append(_normalize(topic))
    for st in subtopics or []:
        n = _normalize(st)
        if n:
            phrases.append(n)
    # de-duplicate, keep order
    seen, out = set(), []
    for p in phrases:
        if p and p not in seen:
            seen.add(p)
            out.append(p)
    return out


class StudyMaterialsService:
    """Curated study material resolution, practice grading and progress."""

    def __init__(self):
        self._lock = threading.Lock()
        self._materials: List[StudyMaterial] = []
        self._by_id: Dict[str, StudyMaterial] = {}
        self._pyq_questions: List[Dict[str, Any]] = []
        self.reload()

    def reload(self) -> None:
        with self._lock:
            try:
                with open(DATA_FILE, "r", encoding="utf-8") as f:
                    payload = json.load(f)
                self._materials = [StudyMaterial(**m) for m in payload.get("materials", [])]
                self._by_id = {m.material_id: m for m in self._materials}
            except Exception as exc:
                logger.error(f"Failed to load study materials from {DATA_FILE}: {exc}")
                self._materials, self._by_id = [], {}
            try:
                with open(PYQ_DATA_FILE, "r", encoding="utf-8") as f:
                    bank = json.load(f)
                self._pyq_questions = bank.get("pyq_questions", [])
            except Exception as exc:
                logger.error(f"Failed to load PYQ bank: {exc}")
                self._pyq_questions = []
        logger.info(
            f"StudyMaterialsService loaded {len(self._materials)} materials, "
            f"{len(self._pyq_questions)} PYQ questions"
        )

    # ── availability ──────────────────────────────────────────────────────

    @staticmethod
    def _check_url(url: str) -> bool:
        """HEAD-check a URL with short timeout; cached per URL for TTL."""
        with _url_cache_lock:
            cached = _url_cache.get(url)
            if cached and time.time() - cached[1] < URL_CHECK_TTL_S:
                return cached[0]
        ok = False
        try:
            import httpx
            with httpx.Client(timeout=URL_CHECK_TIMEOUT_S, follow_redirects=True) as client:
                resp = client.head(url)
                if resp.status_code >= 400:
                    resp = client.get(url)
                ok = resp.status_code < 400
        except Exception:
            ok = False
        with _url_cache_lock:
            _url_cache[url] = (ok, time.time())
        return ok

    def _annotate_availability(self, materials: List[StudyMaterial]) -> Dict[str, bool]:
        """Return {material_id: available}. Content-only materials are always available."""
        urls: Dict[str, str] = {}
        available: Dict[str, bool] = {}
        for m in materials:
            if not m.source_url:
                available[m.material_id] = True
            else:
                urls[m.material_id] = m.source_url
        if urls:
            with ThreadPoolExecutor(max_workers=8) as pool:
                results = list(pool.map(self._check_url, urls.values()))
            available.update({mid: ok for mid, ok in zip(urls.keys(), results)})
        return available

    # ── matching ──────────────────────────────────────────────────────────

    @staticmethod
    def _normalize_exam(exam_type: str) -> str:
        raw = (exam_type or "").strip().upper().replace("-", "_").replace(" ", "_")
        if raw in ("ALL", ""):
            return "ALL"
        if "NEET" in raw:
            return "NEET"
        if "MHT" in raw or "CET" in raw:
            return "MHT_CET"
        if "ADVANCED" in raw:
            return "JEE_ADVANCED"
        if "JEE" in raw:
            return "JEE_MAIN"
        return raw

    @classmethod
    def _exam_ok(cls, material: StudyMaterial, exam_type: str) -> bool:
        exams = material.exam_types or []
        norm_exam = cls._normalize_exam(exam_type)
        if norm_exam == "ALL" or "ALL" in exams:
            return True
        return norm_exam in exams

    @staticmethod
    def _subject_ok(material: StudyMaterial, subject: str) -> bool:
        if material.subject == "General":
            return True
        return _normalize(material.subject) == _normalize(subject)

    @staticmethod
    def _score(material: StudyMaterial, phrases: List[str]) -> int:
        haystacks = {
            "topic": _normalize(material.topic),
            "chapter": _normalize(material.chapter),
            "micro": [_normalize(t) for t in material.micro_topics],
            "title": _normalize(material.title),
        }
        score = 0
        for phrase in phrases:
            if not phrase:
                continue
            if phrase in haystacks["topic"] or phrase in haystacks["title"]:
                score += 3
            elif any(phrase in m or m in phrase for m in haystacks["micro"] if len(phrase) > 3):
                score += 2
            elif phrase in haystacks["chapter"] or haystacks["chapter"] in phrase:
                score += 2
            elif len(phrase) > 6 and phrase in haystacks["title"]:
                score += 1
        return score

    def resolve_topic_materials(
        self,
        exam_type: str,
        subject: str,
        topic: str,
        subtopics: Optional[List[str]] = None,
        student_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Resolve the material collection for one scheduled topic."""
        phrases = _split_topic_phrases(topic, subtopics or [])
        matched: List[Tuple[int, StudyMaterial]] = []
        subject_fallbacks: List[StudyMaterial] = []
        for m in self._materials:
            if not self._exam_ok(m, exam_type) or not self._subject_ok(m, subject):
                continue
            if m.subject != "General":
                subject_fallbacks.append(m)
            s = self._score(m, phrases)
            if m.subject == "General":
                # universal references (e.g. the NCERT Exemplar portal) are
                # relevant to every topic
                s = max(s, 2)
            if s >= 2:
                matched.append((s, m))

        # If no subject-specific material matched the exact topic phrasing (e.g.,
        # broad topic titles like 'Genetics'), include curated subject-level
        # materials for that exam + subject so students still get real resources.
        has_subject_match = any(m.subject != "General" for _, m in matched)
        if not has_subject_match and subject_fallbacks:
            for m in subject_fallbacks[:6]:
                matched.append((1, m))

        # rank: score desc, prefer richer matches
        matched.sort(key=lambda t: -t[0])
        # de-duplicate by id, cap per-type to keep payloads reasonable
        seen, ordered = set(), []
        per_type: Dict[str, int] = {}
        for s, m in matched:
            if m.material_id in seen:
                continue
            if per_type.get(m.material_type.value, 0) >= 12:
                continue
            seen.add(m.material_id)
            per_type[m.material_type.value] = per_type.get(m.material_type.value, 0) + 1
            ordered.append(m)

        availability = self._annotate_availability(ordered)

        grouped: Dict[str, List[Dict]] = {t.value: [] for t in MaterialType}
        for m in ordered:
            card = m.public_dict(available=availability[m.material_id])
            if m.material_type == MaterialType.PRACTICE:
                # the interactive runner reads questions from practice_sets;
                # the card only needs the count
                card["question_count"] = len(card.get("practice_questions", []))
                card["practice_questions"] = []
            grouped[m.material_type.value].append(card)

        # practice augmentation from the curated PYQ bank
        practice_sets = self._build_practice_sets(ordered, subject, phrases)

        categories = [t.value for t in MaterialType]
        unavailable = [c for c in categories if not grouped.get(c) and not (
            c == "practice" and practice_sets
        )]

        progress = self.get_progress(student_id) if student_id else {}
        matched_ids = [m.material_id for m in ordered]
        completed = [mid for mid in matched_ids if progress.get(mid, {}).get("status") == "completed"]
        resume_id = self._resume_id(matched_ids, progress)

        return {
            "exam_type": exam_type,
            "subject": subject,
            "topic": topic,
            "matched_topics": sorted({m.topic for m in ordered}),
            "materials": grouped,
            "practice_sets": practice_sets,
            "unavailable_categories": unavailable,
            "progress": {
                "completed_material_ids": completed,
                "completed_count": len(completed),
                "total_count": len(matched_ids),
                "percent": round(100 * len(completed) / len(matched_ids)) if matched_ids else 0,
            },
            "resume_material_id": resume_id,
        }

    # ── practice ──────────────────────────────────────────────────────────

    def _bank_questions_for_chapters(self, chapters: List[str], subject: str) -> List[Dict]:
        """Bank questions whose chapter matches, restricted to the material's subject."""
        if not chapters:
            return []
        norm = {_normalize(c) for c in chapters}
        subj = _normalize(subject)
        out = []
        for q in self._pyq_questions:
            if _normalize(q.get("chapter", "")) in norm and _normalize(q.get("subject", "")) == subj:
                out.append(q)
        return out

    def _build_practice_sets(
        self, matched: List[StudyMaterial], subject: str, phrases: List[str]
    ) -> List[Dict]:
        sets: List[Dict] = []
        seen_bank_ids = set()
        for m in matched:
            if m.material_type != MaterialType.PRACTICE:
                continue
            questions = [dict(q.model_dump()) for q in m.practice_questions]
            for qq in questions:
                qq.pop("correct_option", None)
                qq.pop("numerical_answer", None)
            bank = self._bank_questions_for_chapters(m.pyq_chapters, m.subject)
            bank_items = []
            for b in bank:
                if b.get("id") in seen_bank_ids:
                    continue
                seen_bank_ids.add(b.get("id"))
                opts = [{"key": o.get("key"), "html": o.get("html")} for o in b.get("options", [])]
                bank_items.append({
                    "question_id": f"bank_{b.get('id')}",
                    "question_html": b.get("statementHtml", ""),
                    "question_type": "NUMERICAL" if not opts else "MCQ",
                    "options": opts,
                    "difficulty": b.get("difficulty", "medium"),
                    "source_exam": f"{b.get('exam', '')}_{b.get('year', '')}".strip("_"),
                    "source_year": b.get("year"),
                    "pyq_reference": b.get("id"),
                })
            sets.append({
                "set_id": m.material_id,
                "title": m.title,
                "description": m.description,
                "question_count": len(questions) + len(bank_items),
                "original_questions": questions,
                "pyq_questions": bank_items,
            })

        # direct bank-only set when no seeded practice material matched but the
        # scheduled topic text overlaps a bank chapter
        if not sets:
            phrase_list = [p for p in phrases if len(p) > 4]
            bank = []
            for q in self._pyq_questions:
                ch = _normalize(q.get("chapter", ""))
                if not ch or _normalize(q.get("subject", "")) != _normalize(subject):
                    continue
                if any(ch == ph or ph in ch or ch in ph for ph in phrase_list):
                    bank.append(q)
            if bank:
                items = []
                for b in bank[:10]:
                    opts = [{"key": o.get("key"), "html": o.get("html")} for o in b.get("options", [])]
                    items.append({
                        "question_id": f"bank_{b.get('id')}",
                        "question_html": b.get("statementHtml", ""),
                        "question_type": "NUMERICAL" if not opts else "MCQ",
                        "options": opts,
                        "difficulty": b.get("difficulty", "medium"),
                        "source_exam": f"{b.get('exam', '')}_{b.get('year', '')}".strip("_"),
                        "source_year": b.get("year"),
                        "pyq_reference": b.get("id"),
                    })
                sets.append({
                    "set_id": "pyq_bank_auto",
                    "title": f"{topic_title(phrases)} — Previous-Year Questions",
                    "description": "Previous-year questions from the curated eKlAVYA question bank for this chapter.",
                    "question_count": len(items),
                    "original_questions": [],
                    "pyq_questions": items,
                })
        return sets

    def grade_practice_set(self, set_id: str, answers: Dict[str, Any]) -> Dict[str, Any]:
        """Grade a submitted practice set; returns per-question results + solutions."""
        material = self._by_id.get(set_id)
        if not material or material.material_type != MaterialType.PRACTICE:
            raise KeyError(f"Practice set not found: {set_id}")

        original = {q.question_id: q for q in material.practice_questions}
        bank_ids = {f"bank_{q.get('id')}": q for q in self._pyq_questions}

        results = []
        correct_count = 0
        total = 0
        for qid, given in (answers or {}).items():
            total += 1
            correct_opt = None
            numerical = None
            solution = ""
            statement = ""
            if qid in original:
                q = original[qid]
                correct_opt = q.correct_option
                numerical = q.numerical_answer
                solution = q.solution_html
                statement = q.question_html
            elif qid in bank_ids:
                b = bank_ids[qid]
                correct_opt = b.get("correctOption")
                solution = b.get("solutionHtml", "")
                statement = b.get("statementHtml", "")
            else:
                continue

            is_correct = False
            if correct_opt is not None:
                is_correct = str(given).strip().upper() == str(correct_opt).strip().upper()
            elif numerical is not None:
                try:
                    is_correct = abs(float(given) - float(numerical)) < 1e-6
                except (TypeError, ValueError):
                    is_correct = False
            if is_correct:
                correct_count += 1
            results.append({
                "question_id": qid,
                "question_html": statement,
                "given_answer": given,
                "correct_option": correct_opt,
                "numerical_answer": numerical,
                "is_correct": is_correct,
                "solution_html": solution,
            })

        return {
            "set_id": set_id,
            "total": total,
            "correct": correct_count,
            "score_percent": round(100 * correct_count / total) if total else 0,
            "results": results,
        }

    # ── progress ──────────────────────────────────────────────────────────

    def _progress_ref(self):
        return STATE.setdefault("material_progress", {})

    def get_progress(self, student_id: Optional[str]) -> Dict[str, Dict]:
        if not student_id:
            return {}
        db = _try_get_db()
        if db is not None:
            try:
                doc = db.collection("study_material_progress").document(str(student_id)).get()
                if doc.exists:
                    return doc.to_dict().get("progress", {})
            except Exception as exc:
                logger.warning(f"Firestore progress read failed for {student_id}: {exc}")
        return self._progress_ref().get(str(student_id), {})

    def update_progress(
        self,
        student_id: str,
        material_id: str,
        action: str = "view",
        time_spent_min: int = 0,
    ) -> Dict[str, Any]:
        if material_id not in self._by_id:
            raise KeyError(f"Unknown material: {material_id}")
        progress = dict(self.get_progress(student_id))
        entry = dict(progress.get(material_id, {}))
        now = _now_iso()
        entry["material_id"] = material_id
        entry["views"] = int(entry.get("views", 0)) + (1 if action == "view" else 0)
        entry["time_spent_min"] = int(entry.get("time_spent_min", 0)) + max(0, int(time_spent_min or 0))
        entry["last_opened_at"] = now
        if action == "complete":
            entry["status"] = "completed"
            entry["completed_at"] = entry.get("completed_at") or now
        elif action == "uncomplete":
            entry["status"] = "viewed"
            entry["completed_at"] = None
        else:
            entry.setdefault("status", "viewed")
        progress[material_id] = entry
        self._progress_ref()[str(student_id)] = progress

        db = _try_get_db()
        if db is not None:
            try:
                db.collection("study_material_progress").document(str(student_id)).set({
                    "progress": progress, "updated_at": now,
                })
            except Exception as exc:
                logger.warning(f"Firestore progress write failed for {student_id}: {exc}")
        return entry

    @staticmethod
    def _resume_id(matched_ids: List[str], progress: Dict[str, Dict]) -> Optional[str]:
        best, best_ts = None, None
        for mid in matched_ids:
            ts = progress.get(mid, {}).get("last_opened_at")
            if ts and (best_ts is None or ts > best_ts):
                best, best_ts = mid, ts
        return best


def topic_title(phrases: List[str]) -> str:
    return " / ".join(p.title() for p in phrases[:2]) or "Topic"


_SERVICE: Optional[StudyMaterialsService] = None
_SERVICE_LOCK = threading.Lock()


def get_study_materials_service() -> StudyMaterialsService:
    global _SERVICE
    with _SERVICE_LOCK:
        if _SERVICE is None:
            _SERVICE = StudyMaterialsService()
    return _SERVICE
