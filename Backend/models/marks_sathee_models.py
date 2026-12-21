"""
MARKS & SATHEE Platform Models

Pydantic data contracts for:
1. Chapter-wise PYQ Bank (CPYQB) & Single-Question Practice Mode
2. Multi-Step Custom Test Generator (CTG) & CBT Report Card
3. Revision Flash Cards (RFC) & Formula Cards
4. Smart Notebooks, Bookmarking & Automated Error Notebook
5. Teacher / Parent Homework Assignments & Classroom Analytics
6. Daily Goals, Monthly Activity Heatmaps, Daily Dose 5-Q Sprint & Weekly Leagues
7. NEET NCERT Line-by-Line Modules & Revision Zones
8. AI Hub: Vision OCR, SSE Streaming Doubt Solver, Similar Question Generator,
   AI Rank & Percentile Predictor, College Cutoffs

Author: Mentor AI Team
Version: 1.0.0
"""

import copy
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple
from pydantic import BaseModel, Field, field_validator, model_validator

from models.question_models import (
    normalize_cms_subject,
    sanitize_cms_html,
    slugify_cms_segment,
)


# ─── 1. Chapter-wise PYQ Bank (CPYQB) & Practice Mode ─────────────────────

class PYQOption(BaseModel):
    key: str
    html: str


class UserAttemptState(BaseModel):
    status: str = Field(default="unattempted", description="unattempted | correct | incorrect")
    selectedOption: Optional[str] = None
    numericalAnswer: Optional[float] = None
    isStarred: bool = False


class PYQQuestionItem(BaseModel):
    id: str
    questionNumber: int
    examId: str
    exam: str
    subjectId: str
    subject: str
    contentType: str = Field(default="practice", description="official | memory_based | practice")
    sourceRef: Optional[str] = None
    chapterId: str
    chapter: str
    topicId: str
    topic: str
    year: int
    shift: str
    type: str = Field(..., description="MCQ or NAT")
    difficulty: str = Field(default="medium", description="easy | medium | hard")
    revisionZone: str = Field(default="high_yield", description="high_yield | must_revise | trap_zone")
    ncertPages: Optional[str] = None
    statementHtml: str
    options: List[PYQOption] = Field(default_factory=list)
    hasVideoSolution: bool = False
    videoContentId: Optional[str] = None
    userAttempt: UserAttemptState = Field(default_factory=UserAttemptState)


class PYQQuestionListResponse(BaseModel):
    status: bool = True
    code: int = 200
    message: str = "Questions loaded"
    totalCount: int
    questions: List[PYQQuestionItem]


class PracticeAttemptRequest(BaseModel):
    questionId: str = Field(..., min_length=1)
    selectedOption: Optional[str] = Field(default=None, description="Option key (A, B, C, D) for MCQ")
    numericalAnswer: Optional[float] = Field(default=None, description="Decimal/integer value for NAT")
    timeSpentSeconds: int = Field(default=30, ge=0)
    mistakeTag: Optional[str] = Field(
        default=None,
        description="Optional override: formula_mixup | calculation | conceptual | silly",
    )


class PracticeAttemptResponse(BaseModel):
    status: bool = True
    code: int = 200
    message: str = "Answer verified"
    questionId: str
    isCorrect: bool
    correctOption: Optional[str] = None
    correctNumericalAnswer: Optional[float] = None
    marksAwarded: int
    solutionHtml: str
    userPointsEarned: int
    loggedToErrorNotebook: bool = False
    errorId: Optional[str] = None


# ─── 2. Custom Test Generator (CTG) ──────────────────────────────────────

class CTGSubjectSummary(BaseModel):
    id: str
    name: str
    availableQuestions: int


class CTGExamSummary(BaseModel):
    id: str
    name: str
    subjects: List[CTGSubjectSummary]


class CTGStep1Response(BaseModel):
    status: bool = True
    code: int = 200
    exams: List[CTGExamSummary]


class CTGStep2Request(BaseModel):
    examId: str = Field(default="jee_main")
    subjectIds: List[str] = Field(..., min_length=1)


class CTGChapterInfo(BaseModel):
    id: str
    name: str
    subject: str
    totalQuestions: int


class CTGStep2Response(BaseModel):
    status: bool = True
    code: int = 200
    chapters: List[CTGChapterInfo]
    suggestedTimeDurations: List[int] = Field(default_factory=lambda: [30, 45, 60, 90, 180])


class CTGChapterAllocation(BaseModel):
    chapterId: str
    questionCount: int = Field(default=5, ge=1, le=50)


class CTGGenerateRequest(BaseModel):
    examId: str = Field(default="jee_main")
    title: Optional[str] = None
    subjectIds: List[str] = Field(default_factory=list)
    chapterAllocations: List[CTGChapterAllocation] = Field(default_factory=list)
    durationMinutes: int = Field(default=60, ge=10, le=240)
    difficulty: Optional[str] = Field(default=None, description="easy | medium | hard | mixed")
    years: Optional[str] = Field(default=None, description="Comma-separated exam years, e.g. '2023,2024'")

    @model_validator(mode="before")
    @classmethod
    def normalize_fields(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "exam" in data and not data.get("examId"):
                data["examId"] = str(data["exam"]).lower()
            if "subjects" in data and not data.get("subjectIds"):
                subjs = data["subjects"]
                if isinstance(subjs, list):
                    data["subjectIds"] = [str(s).lower() for s in subjs]
                elif isinstance(subjs, str):
                    data["subjectIds"] = [subjs.lower()]
            elif "subject" in data and not data.get("subjectIds"):
                data["subjectIds"] = [str(data["subject"]).lower()]
            elif not data.get("subjectIds"):
                data["subjectIds"] = ["physics"]
        return data


class CTGGeneratedTestResponse(BaseModel):
    status: bool = True
    code: int = 200
    message: str = "Custom test synthesized"
    testId: str
    title: str
    examId: str
    durationMinutes: int
    totalQuestions: int
    totalMarks: int
    questions: List[PYQQuestionItem]


class CTGQuestionResponseItem(BaseModel):
    questionId: str
    selectedOption: Optional[str] = None
    numericalValue: Optional[float] = None
    status: str = Field(default="answered", description="answered | marked_for_review | unattempted")
    timeTaken: int = Field(default=60, ge=0)

    @model_validator(mode="before")
    @classmethod
    def map_aliases(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "selectedOption" not in data and "selectedAnswer" in data:
                data["selectedOption"] = data["selectedAnswer"]
            if "timeTaken" not in data and "timeSpentSeconds" in data:
                data["timeTaken"] = data["timeSpentSeconds"]
        return data


class CTGSubmitRequest(BaseModel):
    testId: str
    timeTakenSeconds: int = Field(default=120, ge=0)
    responses: List[CTGQuestionResponseItem]

    @model_validator(mode="before")
    @classmethod
    def map_time(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "timeTakenSeconds" not in data:
                data["timeTakenSeconds"] = data.get("timeSpentSeconds", 120)
        return data


class CTGSubmitResponse(BaseModel):
    status: bool = True
    code: int = 200
    message: str = "Custom test graded"
    attemptId: str
    testId: str
    totalMarks: int
    score: int
    totalQuestions: int
    attempted: int
    correct: int
    incorrect: int
    unattempted: int
    accuracy: float
    percentile: float
    subjectBreakdown: Dict[str, Dict[str, Any]]
    weakTopics: List[Dict[str, Any]]
    strongTopics: List[Dict[str, Any]]


# ─── 3. Revision Flash Cards (RFC) & Formula Cards ───────────────────────

class FlashCardItem(BaseModel):
    cardId: str
    subjectId: str
    chapterId: str
    chapterName: str
    topicName: str
    title: str
    frontText: str
    backFormulaHtml: str
    keyTakeaways: List[str]
    userMasteryLevel: str = Field(default="unseen", description="unseen | needs_revision | mastered")


class FlashCardDeckResponse(BaseModel):
    status: bool = True
    code: int = 200
    subjectId: str
    chapterId: str
    totalCards: int
    masteredCount: int
    needsRevisionCount: int
    cards: List[FlashCardItem]


class FlashCardMasteryRequest(BaseModel):
    cardId: str
    masteryLevel: str = Field(..., pattern="^(mastered|needs_revision)$")


class FlashCardMasteryStats(BaseModel):
    mastered: int = 0
    needs_revision: int = 0
    unseen: int = 0
    total_tracked: int = 0


class FlashCardCreateCMS(BaseModel):
    """Canonical + legacy-compatible flashcard CMS create model (Phase 06 Task 6.1)."""

    card_id: Optional[str] = Field(default=None, min_length=1, max_length=128)
    deck: str = Field(default="curated", min_length=1, max_length=100)
    subject: str = Field(default="Physics", min_length=1, max_length=64)
    chapter: str = Field(default="Electrostatics", min_length=1, max_length=160)
    topic_name: str = Field(default="Concept Review", min_length=1, max_length=160)
    title: Optional[str] = Field(default=None, max_length=200)
    front_text: str = Field(..., min_length=1, max_length=4000)
    back_formula_html: str = Field(..., min_length=1, max_length=20000)
    key_takeaways: List[str] = Field(default_factory=list)

    @model_validator(mode="before")
    @classmethod
    def _remap_aliases(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        d = dict(data)
        if "card_id" not in d and d.get("cardId"):
            d["card_id"] = d.get("cardId")
        if ("subject" not in d or not str(d.get("subject") or "").strip()) and d.get("subjectId"):
            d["subject"] = d.get("subjectId")
        if "chapter" not in d or not str(d.get("chapter") or "").strip():
            d["chapter"] = d.get("chapterName") or d.get("chapterId") or "Electrostatics"
        if "topic_name" not in d and d.get("topicName"):
            d["topic_name"] = d.get("topicName")
        if "front_text" not in d and d.get("frontText") is not None:
            d["front_text"] = d.get("frontText")
        if "back_formula_html" not in d and d.get("backFormulaHtml") is not None:
            d["back_formula_html"] = d.get("backFormulaHtml")
        if "key_takeaways" not in d and d.get("keyTakeaways") is not None:
            d["key_takeaways"] = d.get("keyTakeaways")
        return d

    @field_validator("subject")
    @classmethod
    def _validate_subject(cls, v: str) -> str:
        return normalize_cms_subject(v)[0]

    @field_validator("deck", "chapter", "topic_name")
    @classmethod
    def _strip_label(cls, v: str) -> str:
        cleaned = str(v).strip()
        if not cleaned:
            raise ValueError("Field cannot be empty")
        return cleaned

    @field_validator("front_text")
    @classmethod
    def _sanitize_front(cls, v: str) -> str:
        cleaned = sanitize_cms_html(str(v))
        if not cleaned:
            raise ValueError("front_text cannot be empty")
        return cleaned

    @field_validator("back_formula_html")
    @classmethod
    def _sanitize_back(cls, v: str) -> str:
        cleaned = sanitize_cms_html(str(v))
        if not cleaned:
            raise ValueError("back_formula_html cannot be empty")
        return cleaned

    @field_validator("key_takeaways")
    @classmethod
    def _sanitize_takeaways(cls, v: List[str]) -> List[str]:
        out: List[str] = []
        for item in v or []:
            cleaned = sanitize_cms_html(str(item))
            if cleaned:
                out.append(cleaned)
        return out


def flashcard_to_cms_dict(
    raw: Dict[str, Any],
    mastery_stats: Optional[Dict[str, int]] = None,
) -> Dict[str, Any]:
    """Normalize a stored flashcard into canonical Task 6.1 + legacy RFC keys."""
    cid = str(raw.get("cardId") or raw.get("card_id") or "")
    raw_subj = str(raw.get("subject") or raw.get("subjectId") or "Physics")
    try:
        subj_label, subj_id = normalize_cms_subject(raw_subj, raw.get("subjectId"))
    except ValueError:
        subj_label = raw_subj
        subj_id = slugify_cms_segment(raw_subj, "physics")
    ch_name = str(raw.get("chapterName") or raw.get("chapter") or raw.get("chapterId") or "General")
    ch_id = str(raw.get("chapterId") or slugify_cms_segment(ch_name, "general"))
    top_name = str(raw.get("topicName") or raw.get("topic_name") or ch_name)
    front = str(raw.get("frontText") if raw.get("frontText") is not None else (raw.get("front_text") or ""))
    back = str(raw.get("backFormulaHtml") if raw.get("backFormulaHtml") is not None else (raw.get("back_formula_html") or ""))
    takeaways = list(raw.get("keyTakeaways") if raw.get("keyTakeaways") is not None else (raw.get("key_takeaways") or []))
    title = str(raw.get("title") or (front[:80] if front else ch_name))
    deck = str(raw.get("deck") or ("syllabus" if raw.get("is_seeded") and cid.startswith("rfc_") else "curated"))
    is_seeded = bool(raw.get("is_seeded", False))
    created_at = str(raw.get("created_at") or "")
    created_by = raw.get("created_by")

    return {
        "card_id": cid,
        "cardId": cid,
        "deck": deck,
        "subject": subj_label,
        "subjectId": subj_id,
        "chapter": ch_name,
        "chapterId": ch_id,
        "chapterName": ch_name,
        "topicName": top_name,
        "title": title,
        "front_text": front,
        "frontText": front,
        "back_formula_html": back,
        "backFormulaHtml": back,
        "key_takeaways": takeaways,
        "keyTakeaways": takeaways,
        "is_seeded": is_seeded,
        "created_at": created_at,
        "created_by": created_by,
        "mastery_stats": mastery_stats
        or {"mastered": 0, "needs_revision": 0, "unseen": 0, "total_tracked": 0},
    }


# ─── 4. Smart Notebooks & Error Notebook ─────────────────────────────────

class CreateNotebookRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=100)
    colorHex: str = Field(default="#1589EE")
    subjectId: Optional[str] = None


class UpdateNotebookRequest(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=100)
    colorHex: Optional[str] = None
    isPinned: Optional[bool] = None
    isArchived: Optional[bool] = None


class NotebookItem(BaseModel):
    notebookId: str
    title: str
    colorHex: str
    subjectId: Optional[str] = None
    questionCount: int = 0
    isPinned: bool = False
    isArchived: bool = False
    createdAt: str


class BookmarkToNotebookRequest(BaseModel):
    questionId: str
    notebookIds: List[str] = Field(default_factory=list)
    notebookId: Optional[str] = None
    studentNote: Optional[str] = None
    personalNote: Optional[str] = None
    studentId: Optional[str] = None

    @model_validator(mode="before")
    @classmethod
    def normalize_fields(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "notebookId" in data and not data.get("notebookIds"):
                data["notebookIds"] = [str(data["notebookId"])]
            elif "notebookIds" in data and isinstance(data["notebookIds"], str):
                data["notebookIds"] = [str(data["notebookIds"])]
            elif not data.get("notebookIds"):
                data["notebookIds"] = ["nb_rotational_traps"]
            if not data.get("studentNote"):
                data["studentNote"] = data.get("personalNote") or ""
        return data


class ErrorNotebookEntry(BaseModel):
    errorId: str
    questionId: str
    testName: str
    subject: str
    chapter: str
    topic: str
    questionText: str
    studentSelectedOption: Optional[str] = None
    correctOption: Optional[str] = None
    solutionText: str
    mistakeType: str = Field(default="conceptual", description="formula_mixup | calculation | conceptual | silly")
    attemptCount: int = 1
    isMastered: bool = False
    createdAt: str


class ErrorNotebookListResponse(BaseModel):
    success: bool = True
    status: int = 200
    totalCount: int
    page: int
    items: List[ErrorNotebookEntry]


# ─── 5. Teacher / Parent Homework Assignments ────────────────────────────

class CreateAssignmentRequest(BaseModel):
    title: str = Field(default="Classroom Homework Drill", min_length=1, max_length=150)
    subjectId: str = "physics"
    questionIds: List[str] = Field(default_factory=list)
    questionCount: int = Field(default=4, ge=1, le=50)
    dueDate: str = ""
    timeLimitMinutes: int = Field(default=45, ge=5, le=240)

    @model_validator(mode="before")
    @classmethod
    def populate_defaults(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "subjectId" not in data and "subject" in data:
                data["subjectId"] = str(data["subject"]).lower()
            if not data.get("subjectId"):
                data["subjectId"] = "physics"
            if not data.get("dueDate"):
                from datetime import datetime, timezone, timedelta
                data["dueDate"] = (datetime.now(timezone.utc) + timedelta(days=7)).strftime("%Y-%m-%d")
        return data


class CreateAssignmentResponse(BaseModel):
    status: bool = True
    code: int = 200
    message: str = "Assignment created"
    assignmentId: str
    joinCode: str
    shareUrl: str
    title: str
    questionCount: int
    timeLimitMinutes: int
    dueDate: str


class AssignmentSubmitRequest(BaseModel):
    timeTakenSeconds: int = Field(..., ge=0)
    responses: List[CTGQuestionResponseItem]


class AssignmentClassroomAnalytics(BaseModel):
    status: bool = True
    code: int = 200
    assignmentId: str
    title: str
    joinCode: str
    totalSubmissions: int
    averageScore: float
    highestScore: int
    averageTimeSeconds: float
    questionErrorRates: List[Dict[str, Any]]
    leaderboard: List[Dict[str, Any]]


# ─── 6. Daily Goals, Monthly Heatmap, Daily Dose & Leagues ───────────────

class UpdateDailyGoalRequest(BaseModel):
    dailyTargetQuestions: int = Field(..., ge=5, le=200)


class HeatmapDayItem(BaseModel):
    date: str
    solvedCount: int
    targetMet: bool


class MonthlyHeatmapResponse(BaseModel):
    status: bool = True
    code: int = 200
    month: str
    dailyTargetQuestions: int
    days: List[HeatmapDayItem]
    longestStreak: int
    currentStreak: int
    totalSolvedInMonth: int


class DailyDoseSubmitRequest(BaseModel):
    date: Optional[str] = None
    responses: List[CTGQuestionResponseItem]


class LeaderboardLeaguesResponse(BaseModel):
    status: bool = True
    code: int = 200
    currentLeague: str = Field(..., description="Bronze | Silver | Gold | Diamond | Master")
    userRank: int
    totalCompetitors: int
    weeklyPoints: int
    nextLeagueThreshold: Optional[int] = None
    topRankers: List[Dict[str, Any]]


# ─── 7. NEET NCERT Line-by-Line Modules ──────────────────────────────────

class NcertModuleItem(BaseModel):
    moduleId: str
    subjectId: str
    book: str
    chapterId: str
    chapterName: str
    ncertPages: str
    totalQuestions: int
    completedQuestions: int
    highYieldCount: int
    mustReviseCount: int
    trapZoneCount: int


class NcertModuleListResponse(BaseModel):
    status: bool = True
    code: int = 200
    subjectId: str
    modules: List[NcertModuleItem]


# ─── 8. AI Hub & Admissions (SATHEE / Mentor AI) ─────────────────────────

class OCRResponse(BaseModel):
    success: bool = True
    status: int = 200
    message: str = "OCR text extraction completed."
    ocrText: str
    confidence: float
    hasEquations: bool
    detectedSubject: str
    boundingBoxes: List[Dict[str, Any]] = Field(default_factory=list)
    requestId: Optional[str] = None
    imageSha256: Optional[str] = None


class StreamingDoubtRequest(BaseModel):
    query: str = Field(..., min_length=1)
    subject: str = Field(default="Physics")
    exam: str = Field(default="jee")
    language: str = Field(default="en")
    conversationId: Optional[str] = None
    mode: str = Field(default="step_by_step", description="step_by_step | socratic_hint")


class GenerateSimilarQuestionsRequest(BaseModel):
    questionText: Optional[str] = None
    statement: Optional[str] = None
    questionId: Optional[str] = None
    subject: str = Field(default="Physics")
    topic: Optional[str] = None
    chapter: Optional[str] = None
    difficulty: str = Field(default="medium")
    count: int = Field(default=3, ge=1, le=5)

    @model_validator(mode="before")
    @classmethod
    def populate_question_text(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if not data.get("questionText"):
                data["questionText"] = data.get("statement") or data.get("questionId") or "Solve for parameters in problem."
            if not data.get("topic"):
                data["topic"] = data.get("chapter") or "Mechanics"
        return data


class GeneratedSimilarQuestion(BaseModel):
    id: str
    questionText: str
    options: List[Dict[str, str]]
    correctOption: str
    explanation: str


class GenerateSimilarQuestionsResponse(BaseModel):
    success: bool = True
    status: int = 200
    message: str = "Similar questions generated successfully."
    # GAP-019/049: mock/dev generations are explicitly labeled.
    mock: bool = False
    questions: List[GeneratedSimilarQuestion] = Field(default_factory=list)
    generatedQuestions: List[GeneratedSimilarQuestion] = Field(default_factory=list)

    @model_validator(mode="before")
    @classmethod
    def sync_generated_questions(cls, data: Any) -> Any:
        if isinstance(data, dict):
            qs = data.get("questions") or data.get("generatedQuestions") or []
            data["questions"] = qs
            data["generatedQuestions"] = qs
        return data


class RankPredictRequest(BaseModel):
    exam: str = Field(default="jee_main", description="jee_main | jee_advanced | neet | mht_cet")
    rawMarks: float = Field(default=150.0, ge=-75, le=720)
    expectedScore: Optional[float] = None
    maxMarks: float = Field(default=300, gt=0)
    maxScore: Optional[float] = None
    category: str = Field(default="General", description="General | OBC-NCL | SC | ST | EWS")
    state: Optional[str] = Field(default="Maharashtra")
    homeState: Optional[str] = None
    shiftDifficulty: str = Field(default="moderate", description="easy | moderate | tough")
    session: str = Field(default="session_1")

    @model_validator(mode="before")
    @classmethod
    def map_aliases(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "expectedScore" in data and ("rawMarks" not in data or data["rawMarks"] is None):
                data["rawMarks"] = float(data["expectedScore"])
            if "maxScore" in data and ("maxMarks" not in data or data["maxMarks"] is None):
                data["maxMarks"] = float(data["maxScore"])
            if "homeState" in data and not data.get("state"):
                data["state"] = data["homeState"]
        return data


class RankPredictResponse(BaseModel):
    success: bool = True
    status: int = 200
    message: str = "Rank prediction successful."
    exam: str
    predictedPercentile: float
    predictedAIR: int
    predictedAir: Optional[int] = None
    airRange: Dict[str, int]
    predictedRankRange: Optional[Dict[str, int]] = None
    category: str
    categoryRank: int
    confidenceScore: float
    historicalTrend: List[Dict[str, Any]]
    eligibleColleges: List[Dict[str, Any]] = Field(default_factory=list)
    rankMetric: Optional[str] = None
    state: Optional[str] = None
    referenceInstitutes: Optional[List[Dict[str, Any]]] = None
    disclaimer: Optional[str] = None

    @model_validator(mode="before")
    @classmethod
    def sync_aliases(cls, data: Any) -> Any:
        if isinstance(data, dict):
            air = data.get("predictedAIR") or data.get("predictedAir") or 1000
            data["predictedAIR"] = air
            data["predictedAir"] = air
            rg = data.get("airRange") or data.get("predictedRankRange") or {"min": 900, "max": 1100}
            data["airRange"] = rg
            data["predictedRankRange"] = rg
        return data


# ─── 9. SuperAdmin College Cutoff Matrix Models (Phase 06 Task 6.2) ──────

ALLOWED_COLLEGE_TYPES = ("IIT", "NIT", "IIIT", "AIIMS", "GFTI")
ALLOWED_CUTOFF_CATEGORIES: Dict[str, str] = {
    "open": "OPEN",
    "general": "OPEN",
    "gen": "OPEN",
    "obc": "OBC",
    "obc-ncl": "OBC",
    "obc_ncl": "OBC",
    "sc": "SC",
    "st": "ST",
    "ews": "EWS",
    "pwd": "PwD",
}
_STORAGE_CATEGORY_MAP: Dict[str, str] = {
    "OPEN": "General",
    "OBC": "OBC-NCL",
    "SC": "SC",
    "ST": "ST",
    "EWS": "EWS",
    "PwD": "PwD",
}
ALLOWED_CUTOFF_QUOTAS = ("AI", "HS")
MIN_CUTOFF_RANK = 1
MAX_CUTOFF_RANK = 500_000
MIN_CUTOFF_YEAR = 2015


def max_cutoff_year() -> int:
    return datetime.now(timezone.utc).year + 1


def infer_college_type(col: Dict[str, Any]) -> str:
    explicit = str(col.get("type") or "").strip().upper()
    if explicit in ALLOWED_COLLEGE_TYPES:
        return explicit
    cid = str(col.get("id") or "").lower()
    name = str(col.get("name") or "").lower()
    if cid.startswith("iit_") or "indian institute of technology" in name:
        return "IIT"
    if cid.startswith("nit_") or "national institute of technology" in name:
        return "NIT"
    if cid.startswith("iiit_") or "information technology" in name:
        return "IIIT"
    if cid.startswith("aiims_") or "all india institute of medical sciences" in name:
        return "AIIMS"
    return "GFTI"


def normalize_cutoff_category(raw: Any) -> str:
    key = str(raw or "").strip().lower()
    if key not in ALLOWED_CUTOFF_CATEGORIES:
        raise ValueError(
            f"Unsupported category '{raw}'. Allowed: {sorted(set(ALLOWED_CUTOFF_CATEGORIES.values()))}"
        )
    return ALLOWED_CUTOFF_CATEGORIES[key]


def _validate_rank_int(val: Any) -> int:
    if isinstance(val, bool) or not isinstance(val, int):
        raise ValueError(f"closing_rank must be an integer, got {val!r}")
    if val < MIN_CUTOFF_RANK or val > MAX_CUTOFF_RANK:
        raise ValueError(
            f"closing_rank must be between {MIN_CUTOFF_RANK} and {MAX_CUTOFF_RANK}, got {val}"
        )
    return val


def _validate_cutoff_year(raw: Any) -> int:
    if isinstance(raw, bool):
        raise ValueError("year must be an integer")
    try:
        yr = int(raw)
    except (TypeError, ValueError) as exc:
        raise ValueError(f"year must be an integer, got {raw!r}") from exc
    upper = max_cutoff_year()
    if yr < MIN_CUTOFF_YEAR or yr > upper:
        raise ValueError(f"year must be between {MIN_CUTOFF_YEAR} and {upper}, got {yr}")
    return yr


class CollegeCutoffUpsertRequest(BaseModel):
    """Validates both single-cell Task 6.2 upserts and legacy branch dict updates."""

    # Task 6.2 single-cell payload
    branch: Optional[str] = None
    category: Optional[str] = None
    quota: str = "AI"
    closing_rank: Optional[int] = None
    year: Any = 2025

    # Legacy bulk-row payload
    branchCode: Optional[str] = None
    cutoffs: Optional[Dict[str, int]] = None
    seats: Optional[int] = Field(default=None, ge=1, le=5000)

    @field_validator("quota")
    @classmethod
    def _validate_quota(cls, v: str) -> str:
        norm = str(v or "").strip().upper()
        if norm not in ALLOWED_CUTOFF_QUOTAS:
            raise ValueError(f"Unsupported quota '{v}'. Allowed: {ALLOWED_CUTOFF_QUOTAS}")
        return norm

    @field_validator("year")
    @classmethod
    def _validate_year_field(cls, v: Any) -> int:
        return _validate_cutoff_year(v)

    @model_validator(mode="after")
    def _validate_payload_shape(self) -> "CollegeCutoffUpsertRequest":
        eff_branch = (self.branch if self.branch is not None else self.branchCode) or ""
        if not str(eff_branch).strip():
            raise ValueError("Provide 'branch' or 'branchCode'")

        if self.cutoffs is not None:
            cleaned_cutoffs: Dict[str, int] = {}
            for raw_cat, raw_rank in self.cutoffs.items():
                norm_cat = normalize_cutoff_category(raw_cat)
                rank_val = _validate_rank_int(raw_rank)
                cleaned_cutoffs[norm_cat] = rank_val
            if not cleaned_cutoffs:
                raise ValueError("cutoffs cannot be empty")
            self.cutoffs = cleaned_cutoffs
            self.branchCode = str(eff_branch).strip()
            return self

        if self.category is None or self.closing_rank is None:
            raise ValueError(
                "Provide {branch, category, closing_rank, year} or {branchCode, year, cutoffs}"
            )
        self.branch = str(eff_branch).strip()
        self.category = normalize_cutoff_category(self.category)
        self.closing_rank = _validate_rank_int(self.closing_rank)
        return self


def college_to_cms_dict(col: Dict[str, Any]) -> Dict[str, Any]:
    """Normalize a pyq_and_colleges.json college record into Task 6.2 + legacy API shape."""
    col_id = str(col.get("id") or col.get("college_id") or "")
    col_type = infer_college_type(col)
    location = str(
        col.get("location")
        or ", ".join(p for p in (col.get("city"), col.get("state")) if p)
        or ""
    )

    branches_out: List[Dict[str, Any]] = []
    years_seen: List[int] = []
    cutoff_rows: List[Dict[str, Any]] = []

    for br in col.get("branches", []):
        br_copy = copy.deepcopy(br)
        bcode = str(br_copy.get("branchCode") or br_copy.get("branch") or "")
        bname = str(br_copy.get("branchName") or bcode)
        br_copy.setdefault("branch", bcode)

        # Collect years & build normalized rows from both `quota_cutoffs` and `cutoffs`
        seen_row_keys = set()
        for qrow in (br_copy.get("quota_cutoffs") or {}).values():
            try:
                yr = int(qrow["year"])
                cat = normalize_cutoff_category(qrow["category"])
                quota = str(qrow.get("quota") or "AI").upper()
                rank = int(qrow["closing_rank"])
            except Exception:
                continue
            years_seen.append(yr)
            r_key = (bcode, cat, quota, yr)
            seen_row_keys.add(r_key)
            cutoff_rows.append(
                {
                    "branch": bcode,
                    "branchCode": bcode,
                    "branchName": bname,
                    "category": cat,
                    "quota": quota,
                    "closing_rank": rank,
                    "year": yr,
                }
            )

        for yr_str, cat_map in (br_copy.get("cutoffs") or {}).items():
            if not str(yr_str).isdigit() or not isinstance(cat_map, dict):
                continue
            yr = int(yr_str)
            years_seen.append(yr)
            for raw_cat, raw_rank in cat_map.items():
                if not isinstance(raw_rank, int):
                    continue
                try:
                    cat = normalize_cutoff_category(raw_cat)
                except ValueError:
                    cat = str(raw_cat)
                r_key = (bcode, cat, "AI", yr)
                if r_key in seen_row_keys:
                    continue
                seen_row_keys.add(r_key)
                cutoff_rows.append(
                    {
                        "branch": bcode,
                        "branchCode": bcode,
                        "branchName": bname,
                        "category": cat,
                        "quota": "AI",
                        "closing_rank": raw_rank,
                        "year": yr,
                    }
                )

        for mrec in br_copy.get("mhtCetCutoffs") or []:
            if isinstance(mrec, dict) and str(mrec.get("year") or "").isdigit():
                years_seen.append(int(mrec["year"]))

        branches_out.append(br_copy)

    year_min = min(years_seen) if years_seen else None
    year_max = max(years_seen) if years_seen else None
    year_range = (
        str(year_min)
        if (year_min is not None and year_min == year_max)
        else (f"{year_min}-{year_max}" if year_min is not None else None)
    )

    return {
        "id": col_id,
        "college_id": col_id,
        "name": str(col.get("name") or col_id),
        "type": col_type,
        "exam": str(col.get("exam") or ""),
        "location": location,
        "city": col.get("city"),
        "state": col.get("state"),
        "nirfRank": col.get("nirfRank"),
        "branch_count": len(branches_out),
        "year_min": year_min,
        "year_max": year_max,
        "year_range": year_range,
        "branches": branches_out,
        "cutoff_matrix": cutoff_rows,
    }
