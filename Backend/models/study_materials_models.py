"""
Study Materials Data Models

Curated, real study materials surfaced on the Student Study Schedule page.
Materials are matched dynamically to a student's scheduled topic
(exam + subject + topic/micro-topics) and never hardcoded in the UI.

Categories:
- notes:           original topic-wise study notes (inline markdown + LaTeX)
- video:           verified external video lectures (title/source/duration)
- ncert_textbook:  official NCERT textbook chapters (class/chapter PDF links)
- ncert_exemplar:  official NCERT Exemplar problems
- practice:        MCQ / numerical question sets with solutions & difficulty
- revision:        quick revision notes, formula sheets, flashcards

Author: eKlAVYA Backend
Version: 1.0.0
"""

from datetime import datetime
from enum import Enum
from typing import Dict, List, Optional, Literal

from pydantic import BaseModel, Field, ConfigDict


class MaterialType(str, Enum):
    """Supported study material categories."""
    NOTES = "notes"
    VIDEO = "video"
    NCERT_TEXTBOOK = "ncert_textbook"
    NCERT_EXEMPLAR = "ncert_exemplar"
    PRACTICE = "practice"
    REVISION = "revision"


class PracticeOption(BaseModel):
    """One answer option for an MCQ."""
    key: str = Field(..., description="Option label, e.g. 'A'")
    html: str = Field(..., description="Option content (may contain inline LaTeX $...$)")


class PracticeQuestion(BaseModel):
    """A single practice question with solution.

    correct_option / numerical_answer are stripped before a question set is
    served to the frontend; they are only exposed through the submit endpoint
    response after the student answers.
    """
    question_id: str = Field(..., description="Stable question id")
    question_html: str = Field(..., description="Question statement (HTML-ish, inline LaTeX allowed)")
    question_type: Literal["MCQ", "NUMERICAL"] = Field(default="MCQ")
    options: List[PracticeOption] = Field(default_factory=list)
    correct_option: Optional[str] = Field(default=None, description="Correct option key (MCQ)")
    numerical_answer: Optional[str] = Field(default=None, description="Correct numerical value")
    solution_html: str = Field(..., description="Step-by-step solution")
    difficulty: Literal["easy", "medium", "hard"] = Field(default="medium")
    source_exam: str = Field(..., description="Origin, e.g. 'JEE_MAIN_2024' or 'EKLAVYA_ORIGINAL'")
    source_year: Optional[int] = Field(default=None)
    pyq_reference: Optional[str] = Field(
        default=None,
        description="Id of the corresponding question in the curated PYQ bank, when applicable",
    )

    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "question_id": "ck_orig_01",
                "question_html": "For a first order reaction, the unit of rate constant is:",
                "question_type": "MCQ",
                "options": [
                    {"key": "A", "html": "mol L$^{-1}$ s$^{-1}$"},
                    {"key": "B", "html": "s$^{-1}$"},
                    {"key": "C", "html": "L mol$^{-1}$ s$^{-1}$"},
                    {"key": "D", "html": "mol$^2$ L$^{-2}$ s$^{-1}$"},
                ],
                "correct_option": "B",
                "numerical_answer": None,
                "solution_html": "Rate = k[A]$^1$ ... hence k has units of s$^{-1}$.",
                "difficulty": "easy",
                "source_exam": "EKLAVYA_ORIGINAL",
                "source_year": None,
                "pyq_reference": None,
            }
        }
    )


class StudyMaterial(BaseModel):
    """A single curated study material record."""
    material_id: str = Field(..., description="Stable unique id")
    exam_types: List[str] = Field(
        default_factory=list,
        description="Applicable exams: JEE_MAIN, JEE_ADVANCED, NEET, MHT_CET ('ALL' = every exam)",
    )
    subject: str = Field(..., description="Subject, e.g. Chemistry")
    chapter: str = Field(..., description="Chapter name (JEE/NCERT chapter)")
    topic: str = Field(..., description="Primary topic name")
    micro_topics: List[str] = Field(
        default_factory=list,
        description="Micro-topic keywords used for dynamic matching against scheduled subtopics",
    )
    material_type: MaterialType = Field(...)
    title: str = Field(...)
    description: str = Field(default="")
    source_name: str = Field(..., description="Publisher / source, e.g. 'NCERT', 'YouTube • JEE Wallah'")
    source_url: Optional[str] = Field(
        default=None,
        description="External URL (video watch page, official NCERT PDF, etc.)",
    )
    content_format: Optional[Literal["markdown"]] = Field(default=None)
    content: Optional[str] = Field(
        default=None,
        description="Inline original content (notes / revision). Always available offline."
    )
    duration_min: Optional[int] = Field(default=None, description="Video duration in minutes")
    difficulty: Optional[Literal["easy", "medium", "hard"]] = Field(default=None)
    ncert_class: Optional[int] = Field(default=None)
    ncert_chapter_no: Optional[int] = Field(default=None)
    ncert_chapter_title: Optional[str] = Field(default=None)
    practice_questions: List[PracticeQuestion] = Field(default_factory=list)
    pyq_chapters: List[str] = Field(
        default_factory=list,
        description="Chapter names in the curated PYQ bank whose questions augment this material",
    )
    license_note: Optional[str] = Field(
        default=None,
        description="Licensing / access note, e.g. official NCERT terms or streaming-only"
    )
    verified: bool = Field(
        default=False,
        description="Source URL verified reachable at seed time (best effort)"
    )

    def public_dict(self, include_answers: bool = False, available: Optional[bool] = None) -> Dict:
        """Serialize for API responses, hiding answer keys unless requested."""
        data = self.model_dump()
        if not include_answers:
            for q in data.get("practice_questions", []):
                q.pop("correct_option", None)
                q.pop("numerical_answer", None)
        if available is not None:
            data["available"] = available
        return data


class MaterialProgress(BaseModel):
    """Per-student completion tracking for one material."""
    material_id: str
    status: Literal["viewed", "completed"] = "viewed"
    views: int = 0
    time_spent_min: int = 0
    last_opened_at: Optional[datetime] = None
    completed_at: Optional[datetime] = None


class TopicMaterialSet(BaseModel):
    """Resolved material collection for one scheduled topic."""
    exam_type: str
    subject: str
    topic: str
    matched_topics: List[str] = Field(default_factory=list)
    materials: Dict[str, List[Dict]] = Field(
        default_factory=dict,
        description="Materials grouped by MaterialType value",
    )
    unavailable_categories: List[str] = Field(
        default_factory=list,
        description="Categories with no real material for this topic (rendered as 'not available yet')"
    )
    practice_sets: List[Dict] = Field(default_factory=list)
    progress: Dict = Field(default_factory=dict)
    resume_material_id: Optional[str] = None
