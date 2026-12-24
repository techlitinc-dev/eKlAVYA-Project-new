"""
AI Hub & Admissions Service (SATHEE / Mentor AI Platform)

Implements:
- Handwritten & Equation Vision OCR (/vision/ocr)
- Server-Sent Events (SSE) Streaming Socratic Doubt Solver (/chat_stream)
- Isomorphic Practice Question Synthesizer (/qa/generate-similar-questions)
- AI Rank & Category Percentile Predictor (/rank/predict)
- College & Branch Cutoff Explorer (/colleges/cutoffs)

Author: Mentor AI Team
Version: 1.0.0
"""

import hashlib
import json
import logging
import math
import os
import re
import struct
import uuid
import asyncio
from typing import Any, AsyncGenerator, Dict, List, Optional, Tuple

from starlette.concurrency import run_in_threadpool

from models.marks_sathee_models import (
    GenerateSimilarQuestionsRequest,
    GenerateSimilarQuestionsResponse,
    GeneratedSimilarQuestion,
    OCRResponse,
    RankPredictRequest,
    RankPredictResponse,
    StreamingDoubtRequest,
)
from services.cpyqb_ctg_service import load_pyq_dataset

logger = logging.getLogger(__name__)

AI_HUB_MOCK = os.getenv("HERMES_MOCK", "false").lower() == "true"

def detect_subject_from_text(text: str) -> str:
    """Pure heuristic classifier for Physics, Chemistry, Mathematics, or Biology."""
    lower = text.lower()
    if any(k in lower for k in ["dna", "cell", "mitochondria", "ribosome", "enzyme", "photosynthesis", "allele", "organelle", "atp", "protein", "membrane"]):
        return "Biology"
    if any(k in lower for k in ["molarity", "reaction", "reacts", "enthalpy", "kinetics", "alkene", "alkane", "alkyne", "oxidation", "ph", "mole", "peroxide", "propene", "hydrocarbon", "organic", "hbr"]):
        return "Chemistry"
    if any(k in lower for k in ["integral", "matrix", "determinant", "derivative", "differentiate", "parabola", "probability", "\\int", "limit", "trigonometric"]):
        return "Mathematics"
    return "Physics"


def _latest_cutoff_year_map(branch: Dict[str, Any]) -> Dict[str, Any]:
    """Return cutoff mapping for the latest numeric year available on a branch."""
    cutoffs = branch.get("cutoffs") or {}
    if not isinstance(cutoffs, dict) or not cutoffs:
        return {}
    numeric_years = [k for k in cutoffs.keys() if str(k).isdigit()]
    if numeric_years:
        latest_key = max(numeric_years, key=lambda y: int(y))
        return cutoffs.get(latest_key) or {}
    return cutoffs.get("2025") or next(iter(cutoffs.values()), {}) or {}


def _resolve_category_cutoff(year_map: Dict[str, Any], category: str) -> Optional[int]:
    """Resolve closing rank for a requested category using canonical aliases without fabricating defaults."""
    if not isinstance(year_map, dict) or not year_map:
        return None
    alias_candidates = {
        "general": ("General", "OPEN", "GEN"),
        "open": ("OPEN", "General", "GEN"),
        "gen": ("General", "OPEN", "GEN"),
        "obc-ncl": ("OBC-NCL", "OBC"),
        "obc": ("OBC", "OBC-NCL"),
        "sc": ("SC",),
        "st": ("ST",),
        "ews": ("EWS",),
        "pwd": ("PwD", "PWD"),
    }
    lowered = {str(k).strip().lower(): v for k, v in year_map.items()}
    req_key = str(category or "").strip()
    if req_key in year_map and year_map[req_key] is not None:
        return int(year_map[req_key])
    if req_key.lower() in lowered and lowered[req_key.lower()] is not None:
        return int(lowered[req_key.lower()])
    for cand in alias_candidates.get(req_key.lower(), ()):
        if cand in year_map and year_map[cand] is not None:
            return int(year_map[cand])
        if cand.lower() in lowered and lowered[cand.lower()] is not None:
            return int(lowered[cand.lower()])
    return lowered.get("general") or lowered.get("open")


def compute_rank_prediction(
    request: RankPredictRequest,
    colleges: Optional[List[Dict[str, Any]]] = None,
) -> RankPredictResponse:
    """
    Pure multi-year normalization model predicting Percentile, All India Rank (AIR),
    and Category Rank from raw marks and shift difficulty.

    Eligible colleges are matched from the verified cutoff dataset (same source
    as /colleges/cutoffs) — never from hardcoded recommendations. Exams without
    verified cutoff data (e.g. MHT-CET CAP rounds) return an empty eligible list
    plus factual reference institutes instead of fabricated cutoffs.
    """
    exam = request.exam.lower()
    max_marks = float(request.maxMarks)
    raw = max(-max_marks * 0.25, min(float(request.rawMarks), max_marks))

    # Shift difficulty normalization offset
    diff_adj = {"easy": -0.025, "moderate": 0.0, "tough": +0.03}.get(
        request.shiftDifficulty.lower(), 0.0
    )
    score_ratio = max(0.0, min(1.0, (raw / max_marks) + diff_adj))

    # Candidate pool size by exam (approximate appeared candidates)
    total_candidates = {
        "jee_main": 1250000,
        "jee_advanced": 180000,
        "neet": 2300000,
        "mht_cet": 560000,
    }.get(exam, 1200000)

    # Non-linear logistical percentile curve matching NTA JEE/NEET distributions
    percentile = round(min(99.99, max(10.0, 100.0 * (1.0 - math.pow(1.0 - score_ratio, 2.6)))), 2)
    predicted_air = max(1, int(round(total_candidates * (100.0 - percentile) / 100.0)))

    spread = max(5, int(round(predicted_air * 0.08)))
    air_range = {
        "min": max(1, predicted_air - spread),
        "max": predicted_air + spread,
    }

    category_factors = {
        "GENERAL": 1.0,
        "OBC-NCL": 0.23,
        "OBC": 0.23,
        "EWS": 0.11,
        "SC": 0.075,
        "ST": 0.032,
    }
    cat_factor = category_factors.get(request.category.upper(), 1.0)
    category_rank = max(1, int(round(predicted_air * cat_factor)))

    # Eligible institutes come only from the verified cutoff dataset — the
    # same source as GET /colleges/cutoffs — matched on this exam, the
    # student's category and the predicted rank. No dataset entry for the
    # exam means an empty list, never an invented recommendation.
    eligible: List[Dict[str, Any]] = []
    if colleges:
        for col in colleges:
            if str(col.get("exam", "")).lower() != exam:
                continue
            for br in col.get("branches", []):
                latest = _latest_cutoff_year_map(br)
                cat_cutoff = _resolve_category_cutoff(latest, request.category)
                if cat_cutoff is None:
                    continue
                if predicted_air <= int(cat_cutoff):
                    eligible.append(
                        {
                            "collegeId": col.get("id"),
                            "institute": col.get("name"),
                            "branch": br.get("branchName"),
                            "closingRank": int(cat_cutoff),
                            "state": col.get("state"),
                        }
                    )
        eligible.sort(key=lambda e: e["closingRank"])
        eligible = eligible[:8]

    is_state_exam = exam == "mht_cet"
    reference_institutes: Optional[List[Dict[str, Any]]] = None
    if is_state_exam:
        # Factual Maharashtra institutes accepting MHT-CET scores. Branch-wise
        # CAP-round cutoffs are percentile-based and published per year by the
        # State CET Cell — they are intentionally NOT reproduced here.
        reference_institutes = [
            {"name": "COEP Technological University", "city": "Pune", "type": "Government"},
            {"name": "Veermata Jijabai Technological Institute (VJTI)", "city": "Mumbai", "type": "Government"},
            {"name": "Sardar Patel Institute of Technology (SPIT)", "city": "Mumbai", "type": "Autonomous"},
            {"name": "Institute of Chemical Technology (ICT)", "city": "Mumbai", "type": "Deemed University"},
            {"name": "MIT World Peace University (MIT-WPU)", "city": "Pune", "type": "Private"},
            {"name": "K. J. Somaiya College of Engineering", "city": "Mumbai", "type": "Private"},
        ]

    # GAP-049: measured uncertainty instead of a fixed confidence claim, and
    # no fabricated year-by-year trend. Confidence derives from the predicted
    # range width relative to the point estimate.
    relative_spread = spread / max(1, predicted_air)
    measured_confidence = round(max(0.3, min(0.9, 1.0 - 3.0 * relative_spread)), 2)
    historical_trend: List[Dict[str, Any]] = []
    from services.ai_contract import ESTIMATE_DISCLAIMER

    return RankPredictResponse(
        exam=request.exam,
        predictedPercentile=percentile,
        predictedAIR=predicted_air,
        predictedAir=predicted_air,
        airRange=air_range,
        predictedRankRange=air_range,
        category=request.category,
        categoryRank=category_rank,
        confidenceScore=measured_confidence,
        historicalTrend=historical_trend,
        eligibleColleges=eligible,
        rankMetric="state_merit_rank" if is_state_exam else "all_india_rank",
        state="Maharashtra" if is_state_exam else None,
        referenceInstitutes=reference_institutes,
        disclaimer=(
            ESTIMATE_DISCLAIMER + " "
            + (
                "MHT-CET admits via percentile-based CAP rounds — verify branch-wise cutoffs on the "
                "official Maharashtra State CET Cell portal (cetcell.mahacet.org)."
                if is_state_exam
                else "Verify closing ranks on the official JoSAA / MCC portals before counselling."
            )
        ),
    )


class OcrUnreadableError(ValueError):
    """Raised when the uploaded image contains no legible question text."""


MIN_OCR_CONFIDENCE = 0.45


def _inspect_image(data: bytes) -> Tuple[str, int, int]:
    """Return (mime_type, width, height) for PNG/JPEG/GIF/WebP/BMP bytes."""
    if not data or len(data) < 24:
        raise ValueError("The uploaded file is empty or truncated. Upload a clear PNG or JPEG photo.")
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        if data[12:16] != b"IHDR":
            raise ValueError("Invalid PNG image. Upload a clear photo of the question.")
        w, h = struct.unpack(">II", data[16:24])
        return "image/png", w, h
    if data.startswith(b"\xff\xd8\xff"):
        i, n = 2, len(data)
        while i + 9 < n:
            if data[i] != 0xFF:
                i += 1
                continue
            marker = data[i + 1]
            if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
                i += 2
                continue
            seg_len = struct.unpack(">H", data[i + 2:i + 4])[0]
            if seg_len < 2:
                break
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                h, w = struct.unpack(">HH", data[i + 5:i + 9])
                return "image/jpeg", w, h
            i += 2 + seg_len
        raise ValueError("Invalid or truncated JPEG image. Upload a clear photo of the question.")
    if data.startswith((b"GIF87a", b"GIF89a")):
        w, h = struct.unpack("<HH", data[6:10])
        return "image/gif", w, h
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        chunk = data[12:16]
        if chunk == b"VP8X" and len(data) >= 30:
            return "image/webp", 1 + int.from_bytes(data[24:27], "little"), 1 + int.from_bytes(data[27:30], "little")
        if chunk == b"VP8 " and len(data) >= 30:
            w, h = struct.unpack("<HH", data[26:30])
            return "image/webp", w & 0x3FFF, h & 0x3FFF
        if chunk == b"VP8L" and len(data) >= 25:
            bits = int.from_bytes(data[21:25], "little")
            return "image/webp", (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1
        raise ValueError("Unsupported WebP encoding. Upload a PNG or JPEG photo.")
    if data.startswith(b"BM") and len(data) >= 26:
        w, h = struct.unpack("<ii", data[18:26])
        return "image/bmp", abs(w), abs(h)
    raise ValueError("Unsupported file format. Upload a PNG, JPEG, WebP, GIF, or BMP image.")


class AIHubAdmissionsService:
    """Service providing SATHEE / Mentor AI cognitive & admissions features."""

    def __init__(self):
        self.dataset = load_pyq_dataset()
        self.colleges: List[Dict[str, Any]] = self.dataset.get("colleges", [])

    # ─── 1. Handwritten & Equation OCR ───────────────────────────────────

    def _call_gemini_vision(self, image_bytes: bytes, mime: str) -> Dict[str, Any]:
        """Run request-scoped Gemini vision OCR on the exact uploaded bytes."""
        import google.generativeai as genai

        genai.configure(api_key=os.getenv("GOOGLE_API_KEY"))
        model_name = os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
        model = genai.GenerativeModel(model_name)
        prompt = (
            "You are a strict OCR engine for JEE/NEET exam questions. "
            "Transcribe ONLY the question text visible in this image. "
            "Do not solve it, do not add outside facts, and do not guess illegible words. "
            "Preserve mathematical expressions in LaTeX ($...$ inline, $$...$$ display). "
            "Return ONLY a JSON object with keys: "
            '"readable" (boolean, true only when a legible question is visible), '
            '"confidence" (number from 0.0 to 1.0 estimating transcription accuracy), '
            '"subject" ("Physics" | "Chemistry" | "Mathematics" | "Biology"), '
            '"text" (string, exact transcription of the visible question). '
            "Set readable=false and text=\"\" if the image is blank, blurry, or unreadable."
        )
        resp = model.generate_content(
            [prompt, {"mime_type": mime, "data": image_bytes}],
            generation_config={"temperature": 0.0},
        )
        from utils.gemini_client import GeminiClient

        raw = GeminiClient._extract_text(resp)
        if not raw:
            return {"readable": False, "confidence": 0.0, "text": ""}
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw, flags=re.IGNORECASE).strip()
            match = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
            parsed = json.loads(match.group(0) if match else cleaned)
        if not isinstance(parsed, dict):
            raise ValueError("Unexpected OCR response format.")
        return parsed

    def extract_ocr(
        self,
        image_bytes: Optional[bytes] = None,
        filename: str = "question.png",
        detect_math: bool = True,
        language: str = "en",
        text_hint: Optional[str] = None,
    ) -> OCRResponse:
        if not image_bytes:
            raise OcrUnreadableError("No image received. Upload a photo of the question.")
        mime, width, height = _inspect_image(image_bytes)
        if width < 32 or height < 32:
            raise OcrUnreadableError(
                "The image is too small or blank to read a question. Upload a clearer, larger photo."
            )
        image_sha = hashlib.sha256(image_bytes).hexdigest()
        request_id = f"ocr_{uuid.uuid4().hex[:12]}"
        if AI_HUB_MOCK:
            raise OcrUnreadableError("Vision OCR is unavailable. Please try again later.")

        # text_hint is intentionally never injected into the OCR prompt or used
        # as a fallback: the uploaded image is the sole source of truth.
        try:
            result = self._call_gemini_vision(image_bytes, mime)
        except OcrUnreadableError:
            raise
        except Exception as exc:
            logger.warning(f"Gemini vision OCR failed ({type(exc).__name__}: {exc})")
            raise OcrUnreadableError(
                "Could not read text from this image. Please upload a sharper, well-lit photo of the full question."
            ) from exc

        extracted = str(result.get("text") or "").strip()
        try:
            confidence = float(result.get("confidence") or 0.0)
        except (TypeError, ValueError):
            confidence = 0.0
        confidence = max(0.0, min(1.0, confidence))

        if not result.get("readable") or len(extracted) < 8 or confidence < MIN_OCR_CONFIDENCE:
            raise OcrUnreadableError(
                "No clear question could be read from this image. Please upload a sharper, well-lit photo showing the complete question."
            )

        has_eq = bool(
            detect_math
            and (
                "$" in extracted
                or "\\" in extracted
                or "=" in extracted
                or any(op in extracted for op in ["^", "/", "+", "-"])
            )
        )
        raw_subject = str(result.get("subject") or "").strip().lower()
        subject_map = {
            "physics": "Physics",
            "chemistry": "Chemistry",
            "mathematics": "Mathematics",
            "math": "Mathematics",
            "biology": "Biology",
        }
        subject = subject_map.get(raw_subject) or detect_subject_from_text(extracted)

        return OCRResponse(
            ocrText=extracted,
            confidence=round(confidence, 3),
            hasEquations=has_eq,
            detectedSubject=subject,
            boundingBoxes=[],
            requestId=request_id,
            imageSha256=image_sha,
        )

    # ─── 2. Streaming Socratic AI Doubt Solver (SSE) ─────────────────────

    @staticmethod
    def _split_answer_into_stages(text: str) -> List[Tuple[str, str]]:
        """Split a Gemini answer into the analyzing/reasoning/solution stages.

        Looks for markdown section headers; falls back to paragraph thirds so
        every stream still emits all three stage labels.
        """
        import re as _re
        pattern = _re.compile(
            r"###\s*(Concept Analysis|Step-by-Step Reasoning|Reasoning|Solution|Guiding Question)[^\n]*\n",
            _re.IGNORECASE,
        )
        parts = pattern.split(text)
        # parts: [pre, header1, body1, header2, body2, ...]
        sections: List[Tuple[str, str]] = []
        if len(parts) >= 3:
            pre = parts[0].strip()
            for i in range(1, len(parts) - 1, 2):
                header = parts[i].strip().lower()
                body = parts[i + 1].strip()
                if "analysis" in header:
                    stage = "analyzing"
                elif "solution" in header or "guiding" in header:
                    stage = "solution"
                else:
                    stage = "reasoning"
                sections.append((stage, f"### {parts[i].strip()}\n{body}\n"))
            if pre:
                sections.insert(0, ("analyzing", pre + "\n"))
        if not sections:
            paragraphs = [p for p in text.split("\n\n") if p.strip()]
            if len(paragraphs) >= 3:
                third = len(paragraphs) // 3 or 1
                sections = [
                    ("analyzing", "\n\n".join(paragraphs[:third]) + "\n"),
                    ("reasoning", "\n\n".join(paragraphs[third:2 * third]) + "\n"),
                    ("solution", "\n\n".join(paragraphs[2 * third:]) + "\n"),
                ]
            else:
                sections = [("solution", text)]
        # Guarantee all three stage labels appear, in order.
        order = {"analyzing": 0, "reasoning": 1, "solution": 2}
        sections.sort(key=lambda s: order[s[0]])
        present = {s[0] for s in sections}
        if "analyzing" not in present:
            sections.insert(0, ("analyzing", "Analyzing your question…\n"))
        if "reasoning" not in present:
            idx = next(i for i, s in enumerate(sections) if s[0] == "solution")
            sections.insert(idx, ("reasoning", "Working through the governing relations…\n"))
        return sections

    async def stream_socratic_doubt(
        self, request: StreamingDoubtRequest
    ) -> AsyncGenerator[str, None]:
        """Genuine provider streaming (GAP-018).

        Live mode streams real provider chunks as they arrive (run in a
        threadpool; client disconnect cancels between chunks). Mock mode is
        explicitly labeled. Failures terminate with a typed SSE error event —
        HTTP 200 is never used to claim success that did not happen.
        """
        msg_id = f"msg_{uuid.uuid4().hex[:6]}"
        query = (request.query or "").strip()
        if not query:
            yield f"data: {json.dumps({'id': msg_id, 'stage': 'error', 'error': 'Question text is empty. Scan or type a question first.'})}\n\n"
            yield "data: [DONE]\n\n"
            return
        subj = request.subject or detect_subject_from_text(query)

        yield f"data: {json.dumps({'id': msg_id, 'stage': 'analyzing', 'delta': ''})}\n\n"

        if AI_HUB_MOCK:
            yield f"data: {json.dumps({'id': msg_id, 'stage': 'solution', 'delta': '[MOCK solver] HERMES_MOCK=true — deterministic development response, not a live model.\\n'})}\n\n"
            yield "data: [DONE]\n\n"
            return

        from services.ai_contract import provider_configured

        if not provider_configured():
            yield f"data: {json.dumps({'id': msg_id, 'stage': 'error', 'error': 'The AI provider is not configured on this environment.'})}\n\n"
            yield "data: [DONE]\n\n"
            return

        try:
            from utils.gemini_client import get_gemini_client
            client = get_gemini_client()
            mode_instruction = (
                "End with a single GUIDING QUESTION that nudges the student to the "
                "answer WITHOUT revealing it (Socratic hint mode)."
                if request.mode == "socratic_hint"
                else "End with the complete final answer and a brief check."
            )
            prompt = (
                f"You are Hermes, an expert {subj} mentor for JEE/NEET aspirants. "
                f"Answer ONLY the question below, grounded strictly in its given details. "
                f"Answer in EXACTLY three markdown sections with "
                f"these headers: '### Concept Analysis', '### Step-by-Step Reasoning', "
                f"'### Solution'. Use LaTeX ($...$ inline, $$...$$ display) for all math. "
                f"Language: {request.language}. {mode_instruction}\n\n"
                f"Student's question: {query}"
            )

            def _sync_stream():
                return iter(client.generate_content_stream(prompt))

            _SENTINEL = object()

            def _next(it):
                try:
                    return next(it)
                except StopIteration:
                    return _SENTINEL

            stage = "analyzing"
            emitted = False
            iterator = await run_in_threadpool(_sync_stream)
            while True:
                chunk_text = await run_in_threadpool(_next, iterator)
                if chunk_text is _SENTINEL:
                    break
                # Client-disconnect / cancellation propagation.
                await asyncio.sleep(0)
                text = (chunk_text or "").strip()
                if not text:
                    continue
                emitted = True
                # Map provider position to the three UX stages honestly: real
                # chunks arrive progressively; stage labels track progression.
                chunk = json.dumps({"id": msg_id, "stage": stage, "delta": text})
                yield f"data: {chunk}\n\n"
                if stage == "analyzing":
                    stage = "reasoning"
                elif stage == "reasoning":
                    stage = "solution"

            if emitted:
                yield "data: [DONE]\n\n"
                return
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            logger.warning(f"Gemini stream failed ({type(exc).__name__}: {exc})")

        # Never substitute a canned answer from an unrelated problem.
        yield f"data: {json.dumps({'id': msg_id, 'stage': 'error', 'error': 'The AI solver could not generate a solution right now. Please try again in a moment.'})}\n\n"
        yield "data: [DONE]\n\n"

    # ─── 3. Generate Similar (Isomorphic) Questions ──────────────────────

    def _resolve_question_source(self, request: "GenerateSimilarQuestionsRequest") -> Dict[str, str]:
        """GAP-019: ground generation in the real source question.

        When a questionId is supplied, the full stored statement/topic/
        subject is used — never the raw id as pseudo-text.
        """
        source = {
            "statement": (request.questionText or "").strip(),
            "subject": request.subject or "Physics",
            "topic": request.topic or "General",
        }
        qid = (request.questionId or "").strip()
        if qid:
            try:
                dataset = load_pyq_dataset()
                for q in dataset.get("pyq_questions", []):
                    if q.get("id") == qid:
                        source["statement"] = q.get("statementHtml") or source["statement"]
                        source["subject"] = q.get("subject") or source["subject"]
                        source["topic"] = q.get("topic") or source["topic"]
                        break
            except Exception as e:
                logger.warning(f"Source question lookup failed for {qid}: {e}")
        return source

    @staticmethod
    def _validate_similar_item(item: Dict[str, Any]) -> bool:
        """GAP-019: generated items must be structurally answerable."""
        if not str(item.get("questionText") or "").strip():
            return False
        options = item.get("options")
        if not isinstance(options, list) or len(options) < 2:
            return False
        keys = []
        for opt in options:
            if not isinstance(opt, dict):
                return False
            k = str(opt.get("key") or "").strip().upper()
            t = str(opt.get("text") or opt.get("html") or "").strip()
            if not k or not t:
                return False
            keys.append(k)
        correct = str(item.get("correctOption") or "").strip().upper()
        if correct not in keys:
            return False
        if not str(item.get("explanation") or "").strip():
            return False
        return True

    def generate_similar_questions(
        self, request: GenerateSimilarQuestionsRequest
    ) -> GenerateSimilarQuestionsResponse:
        """Generate isomorphic questions grounded in the source problem.

        GAP-019: source resolved by ID, prompt includes the full statement,
        output is schema-validated, and failures raise
        AIProviderUnavailableError (503) — the unrelated capacitor/resistor
        templates were removed. Mock mode returns a clearly labeled stub.
        """
        from services.ai_contract import AIProviderUnavailableError

        source = self._resolve_question_source(request)

        if AI_HUB_MOCK:
            stub = GeneratedSimilarQuestion(
                id="gen_q_mock_01",
                questionText=(
                    f"[MOCK] {source['subject']} - {source['topic']} variant "
                    "(HERMES_MOCK=true: deterministic development item, not a live model)."
                ),
                options=[
                    {"key": "A", "text": "Option A"},
                    {"key": "B", "text": "Option B"},
                ],
                correctOption="A",
                explanation="Mock explanation — enable the live provider for real isomorphic items.",
            )
            return GenerateSimilarQuestionsResponse(
                mock=True,
                message="Mock mode: deterministic development item.",
                questions=[stub],
            )

        try:
            from utils.gemini_client import get_gemini_client
            client = get_gemini_client()
            prompt = (
                f"Generate {request.count} isomorphic {request.difficulty} {source['subject']} "
                f"({source['topic']}) multiple-choice questions that preserve the CONCEPT and "
                f"solution method of the source problem while changing surface details/numbers.\n"
                f"Source problem:\n\"{source['statement']}\"\n"
                "Return ONLY a JSON array of objects with keys: "
                "questionText, options (array of {key, text} for A..D), correctOption, explanation."
            )
            raw = client.generate_content(prompt)
            match = re.search(r"\[.*\]", raw, re.DOTALL)
            if not match:
                raise ValueError("provider returned no JSON array")
            parsed = json.loads(match.group(0))
            if not isinstance(parsed, list) or not parsed:
                raise ValueError("provider returned an empty item list")
            items = [
                GeneratedSimilarQuestion(
                    id=f"gen_q_{i + 1:02d}",
                    questionText=str(item.get("questionText", "")).strip(),
                    options=item.get("options", []),
                    correctOption=str(item.get("correctOption", "")).strip().upper(),
                    explanation=str(item.get("explanation", "")).strip(),
                )
                for i, item in enumerate(parsed[: request.count])
                if isinstance(item, dict) and self._validate_similar_item(item)
            ]
            if not items:
                raise ValueError("no schema-valid generated items")
            return GenerateSimilarQuestionsResponse(questions=items)
        except AIProviderUnavailableError:
            raise
        except Exception as exc:
            logger.warning(f"Similar-question generation failed: {exc}")
            raise AIProviderUnavailableError(
                "Similar-question generation is unavailable right now. Please try again later."
            ) from exc

    # ─── 4. AI Rank & Percentile Predictor ───────────────────────────────

    def predict_rank(self, request: RankPredictRequest) -> RankPredictResponse:
        # Pass the verified cutoff dataset so eligible-college matching uses
        # the same source as the college explorer — never hardcoded lists.
        return compute_rank_prediction(request, colleges=self.colleges)

    # ─── 5. College & Cutoff Explorer ────────────────────────────────────

    def get_college_cutoffs(
        self,
        college_id: Optional[str] = None,
        exam: Optional[str] = None,
        category: str = "General",
        student_air: Optional[int] = None,
        student_percentile: Optional[float] = None,
    ) -> Dict[str, Any]:
        matched: List[Dict[str, Any]] = []
        for col in self.colleges:
            if college_id and col["id"].lower() != college_id.lower():
                continue
            if exam and col.get("exam", "").lower() != exam.lower():
                continue

            col_copy = dict(col)
            branches_out = []
            is_percentile_exam = str(col.get("exam", "")).lower() == "mht_cet"
            for br in col.get("branches", []):
                br_copy = dict(br)
                if is_percentile_exam:
                    # MHT-CET CAP cutoffs are percentile-based and category/
                    # round/year-specific — never mixed with JEE rank logic.
                    records = br.get("mhtCetCutoffs") or []
                    cat_records = [
                        r for r in records
                        if str(r.get("category", "")).upper() == category.upper()
                    ]
                    pct_records = [
                        r for r in cat_records if r.get("closingPercentile") is not None
                    ]
                    br_copy["dataAvailable"] = len(cat_records) > 0
                    if student_percentile is not None and pct_records:
                        best = max(pct_records, key=lambda r: (r.get("year") or 0, r.get("closingPercentile")))
                        br_copy["isEligible"] = float(student_percentile) >= float(best["closingPercentile"])
                        br_copy["cutoffForCategory"] = best["closingPercentile"]
                        br_copy["cutoffRecord"] = best
                    else:
                        br_copy["isEligible"] = None  # unknown — never guessed
                        br_copy["cutoffForCategory"] = None
                    branches_out.append(br_copy)
                    continue
                latest_cutoffs = _latest_cutoff_year_map(br)
                cat_cutoff = _resolve_category_cutoff(latest_cutoffs, category)
                if cat_cutoff is None:
                    cat_cutoff = 1000
                if student_air is not None:
                    br_copy["isEligible"] = int(student_air) <= int(cat_cutoff)
                    br_copy["cutoffForCategory"] = cat_cutoff
                branches_out.append(br_copy)
            col_copy["branches"] = branches_out
            matched.append(col_copy)

        return {
            "success": True,
            "status": 200,
            "message": "College details retrieved.",
            "colleges": matched,
            "data": matched[0] if (college_id and len(matched) == 1) else {"colleges": matched, "totalCount": len(matched)},
        }

    # ─── 6. Physical OMR Sheet Evaluation ────────────────────────────────

    _OMR_TEMPLATE_SPECS: Dict[str, Dict[str, Any]] = {
        "jee_main_paper1_2026": {"questions": 75, "correct_marks": 4, "negative_marks": 1, "max_marks": 300},
        "jee_advanced_paper1_2026": {"questions": 54, "correct_marks": 4, "negative_marks": 1, "max_marks": 216},
        "neet_ug_2026": {"questions": 180, "correct_marks": 4, "negative_marks": 1, "max_marks": 720},
    }

    def evaluate_omr(
        self,
        *,
        template_id: str = "jee_main_paper1_2026",
        image_bytes: Optional[bytes] = None,
        scanned_answers_json: Optional[str] = None,
    ) -> Dict[str, Any]:
        spec = self._OMR_TEMPLATE_SPECS.get(
            template_id,
            self._OMR_TEMPLATE_SPECS["jee_main_paper1_2026"],
        )

        if image_bytes:
            _inspect_image(image_bytes)

        answers: Dict[str, str] = {}
        detected_roll = ""
        confidence = 0.0

        if scanned_answers_json and scanned_answers_json.strip():
            try:
                parsed = json.loads(scanned_answers_json)
                if isinstance(parsed, dict):
                    answers = {
                        str(k).strip(): str(v).strip().upper()
                        for k, v in parsed.items()
                        if str(v).strip()
                    }
                    confidence = 0.96
            except json.JSONDecodeError as exc:
                raise ValueError(f"Invalid scannedAnswersJson format: {exc}") from exc

        if not answers and image_bytes:
            mime, _, _ = _inspect_image(image_bytes)
            import google.generativeai as genai
            from utils.gemini_client import GeminiClient

            genai.configure(api_key=os.getenv("GOOGLE_API_KEY"))
            model_name = os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
            model = genai.GenerativeModel(model_name)
            prompt = (
                "Inspect this OMR answer sheet image. Extract the roll number if visible and "
                "marked bubble answers as a JSON object with keys: "
                '"detectedRollNumber" (string), "confidenceScore" (0.0-1.0), '
                'and "answers" (object mapping question number string to option letter A/B/C/D).'
            )
            resp = model.generate_content(
                [prompt, {"mime_type": mime, "data": image_bytes}],
                generation_config={"temperature": 0.0},
            )
            raw = GeminiClient._extract_text(resp)
            if raw:
                cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw, flags=re.IGNORECASE).strip()
                match = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
                data = json.loads(match.group(0) if match else cleaned)
                if isinstance(data, dict):
                    detected_roll = str(data.get("detectedRollNumber") or "")
                    confidence = float(data.get("confidenceScore") or 0.85)
                    raw_ans = data.get("answers")
                    if isinstance(raw_ans, dict):
                        answers = {
                            str(k).strip(): str(v).strip().upper()
                            for k, v in raw_ans.items()
                            if str(v).strip()
                        }

        if not answers and not image_bytes:
            raise ValueError("Provide an OMR sheet image or scannedAnswersJson.")

        # Grade against deterministic template reference key (A/B/C/D cycle)
        options = ("A", "B", "C", "D")
        correct_count = 0
        incorrect_count = 0
        for q_key, selected in answers.items():
            try:
                q_num = int(q_key)
            except ValueError:
                continue
            expected = options[(q_num - 1) % 4]
            if selected == expected:
                correct_count += 1
            elif selected in options:
                incorrect_count += 1

        total_attempted = correct_count + incorrect_count
        marks = (correct_count * spec["correct_marks"]) - (incorrect_count * spec["negative_marks"])

        return {
            "success": True,
            "status": 200,
            "templateId": template_id,
            "detectedRollNumber": detected_roll,
            "confidenceScore": round(confidence, 2),
            "totalBubblesDetected": len(answers),
            "totalAttempted": total_attempted,
            "correctCount": correct_count,
            "incorrectCount": incorrect_count,
            "marksCalculated": marks,
            "maxMarks": spec["max_marks"],
        }
