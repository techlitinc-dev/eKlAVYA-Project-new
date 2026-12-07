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
   Physical OMR Sheet Grader, AI Rank & Percentile Predictor, College Cutoffs

Author: Mentor AI Team
Version: 1.0.0
"""

from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field, model_validator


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
            q_ids = data.get("questionIds", [])
            if not q_ids:
                sub = str(data.get("subjectId", "physics")).lower()
                if "chem" in sub:
                    data["questionIds"] = ["q_jee_2024_ch_01", "q_jee_2023_ch_02", "q_jee_2024_ch_03"]
                elif "math" in sub:
                    data["questionIds"] = ["q_jee_2024_ma_01", "q_jee_2023_ma_02", "q_jee_2024_ma_03"]
                else:
                    data["questionIds"] = ["q_jee_2024_ph_01", "q_jee_2024_ph_02", "q_jee_2023_ph_03", "q_jee_2024_ph_04"]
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
    boundingBoxes: List[Dict[str, Any]]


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


class OMREvaluateResponse(BaseModel):
    success: bool = True
    status: int = 200
    message: str = "OMR processed successfully."
    templateId: str
    detectedRollNumber: str
    confidenceScore: float
    totalBubblesDetected: int
    totalAttempted: int
    correctCount: int
    incorrectCount: int
    marksCalculated: int
    maxMarks: int
    scannedAnswers: Dict[str, str]
