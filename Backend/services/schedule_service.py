"""
Schedule Service for AI-Powered Study Schedule Generation - Mentor AI Platform.

This module provides the main orchestration service for complete schedule generation,
coordinating analytics retrieval, priority calculation, context building, AI generation,
parsing, validation, and storage.

Main Functions:
- generate_schedule: Complete workflow for generating personalized schedules
- get_schedule: Retrieve schedule by ID
- get_student_schedules: Get all schedules for a student
- get_schedule_history: Get schedule history for a student
- update_schedule: Update existing schedule
- delete_schedule: Soft delete (mark as abandoned)

Author: Mentor AI Team
Version: 1.0.0

Example Usage:
    >>> from services.schedule_service import ScheduleService
    >>> from models.schedule_models import ScheduleRequest
    >>> from datetime import date, timedelta
    >>> 
    >>> # Initialize service
    >>> service = ScheduleService()
    >>> 
    >>> # Create schedule request
    >>> request = ScheduleRequest(
    ...     student_id="student_123",
    ...     analytics_id="analytics_456",
    ...     exam_type="JEE_MAIN",
    ...     exam_date=date.today() + timedelta(days=75),
    ...     daily_study_hours=5.0
    ... )
    >>> 
    >>> # Generate complete schedule
    >>> schedule = service.generate_schedule(request)
    >>> print(f"Generated schedule: {schedule.schedule_id}")
    >>> print(f"Total days: {len(schedule.days)}")
    >>> 
    >>> # Retrieve schedule
    >>> retrieved = service.get_schedule(schedule.schedule_id)
    >>> print(f"Status: {retrieved.status}")
"""

import logging
import json
from datetime import datetime, date, timedelta
from typing import Dict, Any, List, Optional, Tuple
from pathlib import Path

from google.cloud import firestore
from pydantic import ValidationError

from models.schedule_models import (
    Schedule,
    ScheduleRequest,
    ScheduleDay,
    DailyTopic,
    TopicPriority as ScheduleTopicPriority,
    ExamType,
    ScheduleStatus
)
from models.analytics_models import AnalyticsReport
from services.priority_calculator import PriorityCalculator
from services.gemini_scheduler_service import GeminiSchedulerService, SchedulerParsingError
from utils.time_calculator import (
    calculate_available_days,
    calculate_total_study_hours,
    calculate_revision_days,
    calculate_practice_test_days,
    calculate_buffer_days,
    validate_time_feasibility
)
from utils.schedule_context_builder import build_complete_context
from utils.schedule_parser import parse_schedule_json
from utils.firebase_config import get_firestore_client

# Rolling-plan window: both the Gemini path and the deterministic fallback
# generate at most this many days per request.
PLAN_WINDOW_DAYS = 14

# Configure logging
logger = logging.getLogger(__name__)

# Firestore collections
SCHEDULES_COLLECTION = "schedules"
ANALYTICS_COLLECTION = "analytics_reports"
STUDENTS_COLLECTION = "children"


class ScheduleServiceError(Exception):
    """Base exception for Schedule Service errors."""
    pass


class ScheduleNotFoundError(ScheduleServiceError):
    """Exception raised when schedule is not found."""
    pass


class AnalyticsNotFoundError(ScheduleServiceError):
    """Exception raised when analytics data is not found."""
    pass


class StudentNotFoundError(ScheduleServiceError):
    """Exception raised when student profile is not found."""
    pass


class ScheduleGenerationError(ScheduleServiceError):
    """Exception raised when schedule generation fails."""
    pass


class SchedulerAIUnavailableError(ScheduleServiceError):
    """Raised when generation is requested without a configured AI provider.

    Read-only schedule endpoints work without any AI configuration (GAP-038);
    only generation/regeneration requires credentials, and a missing key is a
    documented 503 — never a silent synthesized schedule.
    """
    pass


def fetch_analytics_from_firestore(analytics_id: str) -> Dict[str, Any]:
    """
    Fetch analytics data from Firestore.
    
    Supports both primary 'analytics_reports' and fallback 'analytics' collections.
    Normalizes nested overview fields.
    """
    logger.info(f"Fetching analytics from Firestore: {analytics_id}")
    
    try:
        db = get_firestore_client()
        # Check analytics_reports first, then fallback to analytics
        doc_ref = db.collection(ANALYTICS_COLLECTION).document(analytics_id)
        doc = doc_ref.get()
        if not doc.exists:
            doc_ref = db.collection("analytics").document(analytics_id)
            doc = doc_ref.get()
        
        if not doc.exists:
            raise AnalyticsNotFoundError(
                f"Analytics not found: {analytics_id}"
            )
        
        analytics_data = doc.to_dict()

        # Normalize nested overview fields if present
        if "overview" in analytics_data and isinstance(analytics_data["overview"], dict):
            ov = analytics_data["overview"]
            if "total_score" not in analytics_data:
                analytics_data["total_score"] = ov.get("total_score", ov.get("total_marks", 0))
            if "max_score" not in analytics_data:
                analytics_data["max_score"] = ov.get("max_score", ov.get("max_marks", 100))
            if "percentage" not in analytics_data:
                analytics_data["percentage"] = ov.get("percentage", 0.0)
            if "overall_accuracy" not in analytics_data:
                analytics_data["overall_accuracy"] = ov.get("accuracy", 0.0)

        # Normalize weak topics if missing
        if "weak_topics" not in analytics_data or not analytics_data["weak_topics"]:
            weak_topics_list = []
            if "priority_topics" in analytics_data and isinstance(analytics_data["priority_topics"], list):
                for p in analytics_data["priority_topics"]:
                    t = p.get("topic") if isinstance(p, dict) else str(p)
                    if t and t not in weak_topics_list:
                        weak_topics_list.append(t)
            analytics_data["weak_topics"] = weak_topics_list

        logger.info(f"Successfully fetched analytics: {analytics_id}")
        
        return analytics_data
        
    except AnalyticsNotFoundError:
        raise
    except Exception as e:
        logger.error(f"Error fetching analytics {analytics_id}: {str(e)}")
        raise ScheduleServiceError(f"Failed to fetch analytics: {str(e)}")


def fetch_student_profile_from_firestore(student_id: str) -> Dict[str, Any]:
    """
    Fetch student profile from Firestore.
    
    Supports both primary 'children' and fallback 'students' collections.
    """
    logger.info(f"Fetching student profile from Firestore: {student_id}")
    
    try:
        db = get_firestore_client()
        # Check children first, then fallback to students
        doc_ref = db.collection(STUDENTS_COLLECTION).document(student_id)
        doc = doc_ref.get()
        if not doc.exists:
            doc_ref = db.collection("students").document(student_id)
            doc = doc_ref.get()
        
        if not doc.exists:
            raise StudentNotFoundError(
                f"Student not found: {student_id}"
            )
        
        profile_data = doc.to_dict()
        logger.info(f"Successfully fetched student profile: {student_id}")
        
        return profile_data
        
    except StudentNotFoundError:
        raise
    except Exception as e:
        logger.error(f"Error fetching student {student_id}: {str(e)}")
        raise ScheduleServiceError(f"Failed to fetch student profile: {str(e)}")


def fetch_schedule_from_firestore(schedule_id: str) -> Dict[str, Any]:
    """
    Fetch schedule data from Firestore.
    
    Args:
        schedule_id: Schedule identifier
    
    Returns:
        Schedule data dictionary
    
    Raises:
        ScheduleNotFoundError: If schedule not found
    
    Example:
        >>> schedule_data = fetch_schedule_from_firestore("schedule_123")
        >>> print(schedule_data["total_days"])
    """
    logger.info(f"Fetching schedule from Firestore: {schedule_id}")
    
    try:
        db = get_firestore_client()
        doc_ref = db.collection(SCHEDULES_COLLECTION).document(schedule_id)
        doc = doc_ref.get()
        
        if not doc.exists:
            raise ScheduleNotFoundError(
                f"Schedule not found: {schedule_id}"
            )
        
        schedule_data = doc.to_dict()
        logger.info(f"Successfully fetched schedule: {schedule_id}")
        
        return schedule_data
        
    except ScheduleNotFoundError:
        raise
    except Exception as e:
        logger.error(f"Error fetching schedule {schedule_id}: {str(e)}")
        raise ScheduleServiceError(f"Failed to fetch schedule: {str(e)}")


def save_schedule_to_firestore(schedule: Schedule) -> bool:
    """
    Save schedule to Firestore.
    
    Args:
        schedule: Schedule Pydantic model
    
    Returns:
        True if successful
    
    Raises:
        ScheduleServiceError: If save fails
    
    Example:
        >>> success = save_schedule_to_firestore(schedule)
        >>> print(f"Saved: {success}")
    """
    logger.info(f"Saving schedule to Firestore: {schedule.schedule_id}")
    
    try:
        db = get_firestore_client()
        doc_ref = db.collection(SCHEDULES_COLLECTION).document(schedule.schedule_id)
        
        # Convert schedule to dict (using Pydantic's dict method)
        schedule_dict = schedule.model_dump(mode='json')
        
        # Save to Firestore
        doc_ref.set(schedule_dict)
        
        logger.info(f"Successfully saved schedule: {schedule.schedule_id}")
        return True
        
    except Exception as e:
        logger.error(f"Error saving schedule {schedule.schedule_id}: {str(e)}")
        raise ScheduleServiceError(f"Failed to save schedule: {str(e)}")


def load_syllabus_weightages(exam_type: str) -> Dict[Tuple[str, str], Dict[str, Any]]:
    """
    Load syllabus weightages for exam type.
    
    Args:
        exam_type: Exam type (JEE_MAIN, JEE_ADVANCED, NEET)
    
    Returns:
        Dictionary mapping (subject, topic) to weightage info
    
    Example:
        >>> weightages = load_syllabus_weightages("JEE_MAIN")
        >>> physics_thermo = weightages[("Physics", "Thermodynamics")]
        >>> print(physics_thermo["weightage"])
    """
    logger.info(f"Loading syllabus weightages for {exam_type}")
    
    # Determine subjects based on exam type
    if exam_type == "NEET":
        subjects = ["Physics", "Chemistry", "Biology"]
    else:  # JEE_MAIN, JEE_ADVANCED, JEE_COMBO, MHT_CET
        subjects = ["Physics", "Chemistry", "Mathematics"]
    
    weightages = {}
    data_dir = Path(__file__).parent.parent / "data" / "syllabus"
    
    for subject in subjects:
        file_path = data_dir / f"{exam_type}_{subject}.json"
        if not file_path.exists() and (
            (exam_type == "NEET" and subject in ("Physics", "Chemistry"))
            or exam_type in ("MHT_CET", "JEE_COMBO")
        ):
            file_path = data_dir / f"JEE_MAIN_{subject}.json"
        
        if not file_path.exists():
            logger.warning(f"Syllabus file not found: {file_path}")
            continue
        
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                syllabus_data = json.load(f)
            
            # Extract weightages
            for chapter in syllabus_data.get("chapters", []):
                for topic in chapter.get("topics", []):
                    key = (subject, topic.get("topic_name"))
                    weightages[key] = {
                        "weightage": float(topic.get("weightage", 0.0)),
                        "difficulty": topic.get("difficulty", "medium"),
                        "chapter": chapter.get("chapter_name")
                    }
            
            logger.debug(f"Loaded {len(weightages)} weightages from {subject}")
            
        except Exception as e:
            logger.error(f"Error loading syllabus for {subject}: {str(e)}")
    
    logger.info(f"Loaded total {len(weightages)} topic weightages for {exam_type}")
    return weightages


class ScheduleService:
    """
    Main service for orchestrating AI-powered schedule generation.
    
    This service coordinates all components including analytics retrieval,
    priority calculation, context building, AI generation, parsing, and storage.
    
    Attributes:
        gemini_service: Gemini AI service for schedule generation
        priority_calculator: Service for calculating topic priorities
    
    Example:
        >>> service = ScheduleService()
        >>> schedule = service.generate_schedule(request)
        >>> print(f"Generated {len(schedule.days)} day schedule")
    """
    
    def __init__(self, gemini_api_key: Optional[str] = None):
        """
        Initialize Schedule Service.
        
        Args:
            gemini_api_key: Optional Google API key for Gemini
        """
        logger.info("Initializing ScheduleService")

        # Lazily initialize the AI adapter so read-only schedule endpoints do
        # not require provider credentials or perform provider setup.
        self._gemini_api_key = gemini_api_key
        self._gemini_service = None

        # Priority calculator will be initialized per request based on exam type
        self.priority_calculator = None

        logger.info("ScheduleService initialized successfully")

    @property
    def gemini_service(self) -> GeminiSchedulerService:
        if self._gemini_service is None:
            self._gemini_service = GeminiSchedulerService(api_key=self._gemini_api_key)
        return self._gemini_service

    def _require_ai_configuration(self) -> None:
        """Fail generation honestly when no AI provider key is configured.

        GAP-038: reads must work with AI disabled; generation must return a
        documented 503 instead of a silently synthesized schedule.
        """
        import os as _os
        if not (self._gemini_api_key or _os.getenv("GOOGLE_API_KEY")):
            raise SchedulerAIUnavailableError(
                "Schedule generation requires a configured AI provider. "
                "Set the GOOGLE_API_KEY environment variable."
            )
    
    def validate_schedule_request(
        self,
        request: ScheduleRequest
    ) -> Tuple[bool, List[str]]:
        """
        Validate schedule request before processing.
        
        Args:
            request: ScheduleRequest model
        
        Returns:
            Tuple of (is_valid, list_of_errors)
        
        Example:
            >>> is_valid, errors = service.validate_schedule_request(request)
            >>> if not is_valid:
            ...     print(f"Errors: {errors}")
        """
        errors = []
        
        # Check exam_date is in future
        if request.exam_date <= date.today():
            errors.append(
                f"Exam date must be in the future. "
                f"Got: {request.exam_date}, Today: {date.today()}"
            )
        
        # Check daily_hours is reasonable
        if not 2.0 <= request.daily_study_hours <= 8.0:
            errors.append(
                f"Daily study hours must be between 2 and 8. "
                f"Got: {request.daily_study_hours}"
            )
        
        # Check analytics exists — typed not-found errors surface as 404 via
        # the router; only genuine fetch failures degrade to a 400 message.
        try:
            fetch_analytics_from_firestore(request.analytics_id)
        except AnalyticsNotFoundError:
            raise
        except Exception as e:
            errors.append(f"Error validating analytics: {str(e)}")

        # Check student exists
        try:
            fetch_student_profile_from_firestore(request.student_id)
        except StudentNotFoundError:
            raise
        except Exception as e:
            errors.append(f"Error validating student: {str(e)}")
        
        is_valid = len(errors) == 0
        
        if is_valid:
            logger.info(f"Schedule request validation passed for student {request.student_id}")
        else:
            logger.warning(f"Schedule request validation failed: {len(errors)} errors")
        
        return is_valid, errors
    
    def generate_schedule(self, request: ScheduleRequest) -> Schedule:
        """
        Generate complete personalized study schedule.
        
        This is the main orchestration function that coordinates all steps:
        1. Validate request
        2. Fetch analytics and student data
        3. Load syllabus weightages
        4. Calculate topic priorities
        5. Calculate time constraints
        6. Build context for Gemini
        7. Generate schedule with AI
        8. Parse and validate response
        9. Save to Firestore
        10. Return Schedule object
        
        Args:
            request: ScheduleRequest with student info and preferences
        
        Returns:
            Complete Schedule object
        
        Raises:
            ScheduleGenerationError: If any step fails
        
        Example:
            >>> request = ScheduleRequest(...)
            >>> schedule = service.generate_schedule(request)
            >>> print(f"Schedule ID: {schedule.schedule_id}")
        """
        logger.info(
            f"Starting schedule generation for student {request.student_id}, "
            f"exam: {request.exam_type}, date: {request.exam_date}"
        )

        # GAP-038 preflight: generation requires a configured AI provider. A
        # missing key is a documented 503, not a silently synthesized schedule.
        self._require_ai_configuration()

        
        start_time = datetime.now()
        
        try:
            # Step 1: Validate request — field problems are client-fixable and
            # surface as 400; not-found conditions raise their typed errors.
            logger.info("Step 1: Validating schedule request")
            is_valid, validation_errors = self.validate_schedule_request(request)
            if not is_valid:
                error_msg = f"Invalid request: {'; '.join(validation_errors)}"
                raise ValueError(error_msg)
            
            # Step 2: Fetch analytics from Firestore
            logger.info("Step 2: Fetching analytics data")
            analytics_data = fetch_analytics_from_firestore(request.analytics_id)
            
            # Step 3: Fetch student profile
            logger.info("Step 3: Fetching student profile")
            student_profile = fetch_student_profile_from_firestore(request.student_id)
            
            # Step 4: Load syllabus weightages
            logger.info("Step 4: Loading syllabus weightages")
            weightages = load_syllabus_weightages(request.exam_type.value)
            
            # Step 5: Initialize priority calculator for exam type
            logger.info("Step 5: Initializing priority calculator")
            self.priority_calculator = PriorityCalculator(exam_type=request.exam_type.value)
            
            # Step 6: Calculate topic priorities from analytics
            logger.info("Step 6: Calculating topic priorities")
            topic_performances = analytics_data.get("topic_analysis", [])
            
            priority_topics = []
            for topic_data in topic_performances:
                try:
                    priority = self.priority_calculator.calculate_topic_priority(
                        topic_name=topic_data.get("topic"),
                        subject=topic_data.get("subject"),
                        current_accuracy=topic_data.get("accuracy", 0.0),
                        difficulty=topic_data.get("difficulty", "medium")
                    )
                    # Convert to dict for context builder
                    priority_topics.append({
                        "topic": priority.topic,
                        "subject": priority.subject,
                        "priority_score": priority.priority_score,
                        "priority_level": priority.priority_label.value,
                        "current_accuracy": priority.current_accuracy,
                        "weightage": priority.weightage,
                        "estimated_hours": priority.estimated_hours
                    })
                except Exception as e:
                    logger.warning(f"Failed to calculate priority for topic: {str(e)}")
            
            # Sort by priority score
            priority_topics.sort(key=lambda x: x["priority_score"], reverse=True)

            # Ensure all subjects of the target exam are represented from syllabus weightages
            seen_keys = {
                (str(t.get("subject", "")).lower(), str(t.get("topic", "")).lower())
                for t in priority_topics
            }
            syllabus_extras = sorted(
                weightages.items(),
                key=lambda kv: float(kv[1].get("weightage", 0.0)),
                reverse=True,
            )
            for (subj, tname), info in syllabus_extras:
                if not tname or (subj.lower(), tname.lower()) in seen_keys:
                    continue
                seen_keys.add((subj.lower(), tname.lower()))
                w = float(info.get("weightage", 4.0))
                priority_topics.append({
                    "topic": tname,
                    "subject": subj,
                    "priority_score": round(min(70.0, 30.0 + w * 4.0), 1),
                    "priority_level": "HIGH" if w >= 6.0 else "MEDIUM",
                    "current_accuracy": 0.0,
                    "weightage": w,
                    "estimated_hours": max(1.5, min(4.0, round(w * 0.4, 1))),
                })
            logger.info(f"Calculated priorities for {len(priority_topics)} topics")
            
            # Step 7: Calculate time constraints
            logger.info("Step 7: Calculating time constraints")
            days_until_exam = (request.exam_date - date.today()).days
            available_days = calculate_available_days(
                date.today(),
                request.exam_date,
                exclude_weekends=False
            )
            
            total_hours = calculate_total_study_hours(
                available_days,
                request.daily_study_hours,
                apply_buffer=True
            )
            
            revision_days = calculate_revision_days(available_days)
            practice_test_days = calculate_practice_test_days(available_days)
            buffer_days = calculate_buffer_days(available_days)
            
            # Validate feasibility
            is_feasible, deficit, recommendations = validate_time_feasibility(
                priority_topics,
                total_hours
            )
            
            if not is_feasible:
                logger.warning(f"Schedule may not be feasible: {deficit}h deficit")
                logger.warning(f"Recommendations: {recommendations}")
            
            # The plan is a rolling window: at most PLAN_WINDOW_DAYS days are
            # produced per generation (the deterministic fallback uses the
            # same cap below). Asking the model to emit the entire exam
            # horizon (frequently 100+ days) in a single response reliably
            # failed validation — its metadata total_days never matched the
            # handful of days actually generated.
            plan_window_days = min(available_days, PLAN_WINDOW_DAYS)
            plan_window_hours = calculate_total_study_hours(
                plan_window_days,
                request.daily_study_hours,
                apply_buffer=True
            )

            constraints = {
                "total_days": plan_window_days,
                "daily_hours": request.daily_study_hours,
                "total_hours": plan_window_hours,
                "revision_days": calculate_revision_days(plan_window_days),
                "practice_test_days": calculate_practice_test_days(plan_window_days),
                "buffer_days": calculate_buffer_days(plan_window_days),
                "must_cover_critical": True,
                "balance_subjects": True
            }
            
            logger.info(
                f"Time constraints: {available_days} days, "
                f"{total_hours:.1f}h total, feasible: {is_feasible}"
            )
            
            # Step 8: Build context for Gemini
            logger.info("Step 8: Building context for Gemini")
            
            # Prepare student profile for context
            profile_for_context = {
                "student_id": request.student_id,
                "exam_type": request.exam_type.value,
                "exam_date": request.exam_date,
                "daily_study_hours": request.daily_study_hours,
                "preferences": request.preferences or {}
            }
            
            # Prepare analytics for context
            analytics_for_context = {
                "overall_score": analytics_data.get("total_score", 0),
                "max_score": analytics_data.get("max_score", 100),
                "percentage": analytics_data.get("percentage", 0.0),
                "accuracy": analytics_data.get("overall_accuracy", 0.0),
                "subject_scores": analytics_data.get("subject_scores", {}),
                "strong_topics": analytics_data.get("strong_topics", [])[:5],
                "weak_topics": analytics_data.get("weak_topics", [])[:10]
            }
            
            context = build_complete_context(
                student_profile=profile_for_context,
                analytics_data=analytics_for_context,
                priority_topics=priority_topics,
                weightages=weightages,
                constraints=constraints
            )
            
            logger.info(f"Built context: {len(context)} characters")
            
            # Step 9: Generate schedule with Gemini (with deterministic optimization fallback if API key is invalid)
            logger.info("Step 9: Generating schedule with Gemini AI")
            try:
                schedule = self.gemini_service.generate_schedule(
                    context=context,
                    student_id=request.student_id,
                    analytics_id=request.analytics_id,
                    exam_type=request.exam_type.value,
                    exam_date=request.exam_date,
                    daily_study_hours=request.daily_study_hours,
                    enable_refinement=True
                )
            except Exception as gemini_err:
                err_text = str(gemini_err).lower()
                if (
                    isinstance(gemini_err, SchedulerParsingError)
                    or "api key" in err_text
                    or "api_key" in err_text
                    or "400" in err_text
                    or "quota" in err_text
                    or "404" in err_text
                    or "no longer available" in err_text
                    or "deprecated" in err_text
                    or "not found" in err_text
                    or "invalid json" in err_text
                    or "parsing" in err_text
                    or "expecting value" in err_text
                    or "refinement attempts failed" in err_text
                ):
                    logger.warning(
                        f"Gemini API unavailable or returned unusable output ({gemini_err}); synthesizing personalized schedule from computed priorities and time constraints."
                    )
                    schedule = self._build_deterministic_schedule(
                        request=request,
                        priority_topics=priority_topics,
                        constraints=constraints
                    )
                else:
                    raise
            
            logger.info(
                f"Generated schedule: {schedule.schedule_id}, "
                f"{len(schedule.days)} days"
            )
            
            # Step 10: Save to Firestore
            logger.info("Step 10: Saving schedule to Firestore")
            save_schedule_to_firestore(schedule)
            
            # Calculate total time
            elapsed_time = (datetime.now() - start_time).total_seconds()
            
            logger.info(
                f"Schedule generation completed successfully in {elapsed_time:.2f}s: "
                f"{schedule.schedule_id}"
            )
            
            return schedule
            
        except (AnalyticsNotFoundError, StudentNotFoundError, ScheduleGenerationError):
            raise
        except Exception as e:
            elapsed_time = (datetime.now() - start_time).total_seconds()
            logger.error(
                f"Schedule generation failed after {elapsed_time:.2f}s: {str(e)}",
                exc_info=True
            )
            raise ScheduleGenerationError(f"Failed to generate schedule: {str(e)}")

    def _build_deterministic_schedule(
        self,
        request: ScheduleRequest,
        priority_topics: List[Dict[str, Any]],
        constraints: Dict[str, Any]
    ) -> Schedule:
        """
        Synthesize an optimized schedule from computed topic priorities and time constraints
        when the external LLM is offline or has invalid credentials.
        """
        from datetime import timezone
        today = date.today()
        total_days = min(constraints.get("total_days", PLAN_WINDOW_DAYS), PLAN_WINDOW_DAYS)
        daily_study_hours = float(request.daily_study_hours)
        exam_date = request.exam_date
        schedule_id = f"schedule_{request.student_id}_{int(datetime.now().timestamp())}"

        days = []
        topic_idx = 0
        num_priorities = len(priority_topics)

        for day_num in range(1, total_days + 1):
            day_date = today + timedelta(days=day_num - 1)
            # Every 7th day is a buffer day
            if day_num % 7 == 0:
                day_type = "buffer"
                day_topics = [
                    DailyTopic(
                        topic="Weekly Review & Consolidation",
                        subject="General",
                        priority="low",
                        difficulty="easy",
                        estimated_hours=daily_study_hours,
                        subtopics=["Catch-up on pending topics", "Review flashcards & error notebook"],
                        resources=["Revision Notes", "Formula Sheets"]
                    )
                ]
                goal = "Consolidate the past week's topics and address doubts."
                milestone = "Review all flashcards and revise key formulas."
            # Every 5th day is practice drill
            elif day_num % 5 == 0 and priority_topics:
                day_type = "practice"
                curr = priority_topics[topic_idx % num_priorities]
                day_topics = [
                    DailyTopic(
                        topic=f"Practice Drill: {curr['topic']}",
                        subject=curr.get("subject", "General"),
                        priority="high",
                        difficulty="medium",
                        estimated_hours=daily_study_hours,
                        subtopics=["Timed PYQ problem set", "Error analysis & weak-link review"],
                        resources=["PYQ 2020-2024", "Standard Test Series"]
                    )
                ]
                goal = f"Solve 25 timed problems on {curr['topic']} with >80% accuracy."
                milestone = f"Score at least 80% on {curr['topic']} drill."
            else:
                day_type = "revision"
                day_topics = []
                hours_left = daily_study_hours
                # Pack 1-2 topics into the day
                while hours_left >= 1.0 and priority_topics:
                    curr = priority_topics[topic_idx % num_priorities]
                    topic_idx += 1
                    t_hours = min(hours_left, max(1.5, curr.get("estimated_hours", 2.0)))
                    t_prio = curr.get("priority_level", "medium").lower()
                    t_diff = "hard" if t_prio == "critical" else "medium"

                    day_topics.append(
                        DailyTopic(
                            topic=curr["topic"],
                            subject=curr.get("subject", "General"),
                            priority=t_prio,
                            difficulty=t_diff,
                            estimated_hours=t_hours,
                            subtopics=["Core concept review", "Formula derivations", "Practice problems"],
                            resources=["NCERT Textbook", "NCERT Exemplar", "PYQ Bank"]
                        )
                    )
                    hours_left -= t_hours
                    if len(day_topics) >= 2:
                        break

                if not day_topics:
                    day_topics.append(
                        DailyTopic(
                            topic="Formula Revision & Problem Solving",
                            subject="General",
                            priority="medium",
                            difficulty="medium",
                            estimated_hours=daily_study_hours,
                            subtopics=["Formula sheets", "Error log review"],
                            resources=["Formula Book"]
                        )
                    )
                goal = f"Master {day_topics[0].topic} core concepts and solve target problems."
                milestone = f"Complete all subtopics for Day {day_num}."

            schedule_day = ScheduleDay(
                day_number=day_num,
                schedule_date=day_date,
                day_type=day_type,
                total_hours=daily_study_hours,
                completed=False,
                completion_percentage=0.0,
                topics=day_topics,
                daily_goal=goal,
                milestone=milestone
            )
            days.append(schedule_day)

        return Schedule(
            schedule_id=schedule_id,
            student_id=request.student_id,
            analytics_id=request.analytics_id,
            exam_type=request.exam_type,
            status=ScheduleStatus.ACTIVE,
            start_date=today,
            exam_date=exam_date,
            daily_study_hours=daily_study_hours,
            completion_percentage=0.0,
            days=days,
            total_days=len(days),
            created_at=datetime.now(timezone.utc),
            updated_at=datetime.now(timezone.utc)
        )
    
    def get_schedule(self, schedule_id: str) -> Schedule:
        """
        Retrieve schedule by ID.
        
        Args:
            schedule_id: Schedule identifier
        
        Returns:
            Schedule object
        
        Raises:
            ScheduleNotFoundError: If schedule not found
        
        Example:
            >>> schedule = service.get_schedule("schedule_123")
            >>> print(f"Status: {schedule.status}")
        """
        logger.info(f"Retrieving schedule: {schedule_id}")
        
        try:
            # Fetch from Firestore
            schedule_data = fetch_schedule_from_firestore(schedule_id)
            
            # Parse to Schedule model
            # Note: We need to handle dates and datetimes
            if "exam_date" in schedule_data and isinstance(schedule_data["exam_date"], str):
                schedule_data["exam_date"] = datetime.fromisoformat(
                    schedule_data["exam_date"]
                ).date()
            
            if "generated_date" in schedule_data and isinstance(schedule_data["generated_date"], str):
                schedule_data["generated_date"] = datetime.fromisoformat(
                    schedule_data["generated_date"]
                )
            
            # Parse days
            if "days" in schedule_data:
                for day in schedule_data["days"]:
                    if "schedule_date" in day and isinstance(day["schedule_date"], str):
                        day["schedule_date"] = datetime.fromisoformat(
                            day["schedule_date"]
                        ).date()
            
            schedule = Schedule(**schedule_data)
            
            logger.info(f"Successfully retrieved schedule: {schedule_id}")
            return schedule
            
        except ScheduleNotFoundError:
            raise
        except Exception as e:
            logger.error(f"Error retrieving schedule {schedule_id}: {str(e)}")
            raise ScheduleServiceError(f"Failed to retrieve schedule: {str(e)}")
    
    def get_student_schedules(
        self,
        student_id: str,
        status_filter: Optional[str] = None
    ) -> List[Schedule]:
        """
        Get all schedules for a student.
        
        Args:
            student_id: Student identifier
            status_filter: Optional filter by status (active, completed, abandoned)
        
        Returns:
            List of Schedule objects
        
        Example:
            >>> schedules = service.get_student_schedules("student_123")
            >>> active = service.get_student_schedules("student_123", "active")
        """
        logger.info(f"Retrieving schedules for student: {student_id}")
        
        try:
            db = get_firestore_client()
            # Single-equality query only: composite where+order_by combinations
            # require custom indexes in real Firestore. Status filtering and
            # newest-first sorting happen client-side below (result sets per
            # student are small, and the sort is applied there anyway).
            query = db.collection(SCHEDULES_COLLECTION).where(
                "student_id", "==", student_id
            )

            docs = query.stream()

            schedules = []
            for doc in docs:
                schedule_data = doc.to_dict()

                if status_filter and schedule_data.get("status") != status_filter:
                    continue
                
                # Parse dates
                if "exam_date" in schedule_data and isinstance(schedule_data["exam_date"], str):
                    schedule_data["exam_date"] = datetime.fromisoformat(
                        schedule_data["exam_date"]
                    ).date()
                
                if "generated_date" in schedule_data and isinstance(schedule_data["generated_date"], str):
                    schedule_data["generated_date"] = datetime.fromisoformat(
                        schedule_data["generated_date"]
                    )
                
                # Parse days
                if "days" in schedule_data:
                    for day in schedule_data["days"]:
                        if "schedule_date" in day and isinstance(day["schedule_date"], str):
                            day["schedule_date"] = datetime.fromisoformat(
                                day["schedule_date"]
                            ).date()
                
                try:
                    schedule = Schedule(**schedule_data)
                    # Sort by the STORED generated_date — never the model's
                    # default_factory=utcnow value, which legacy/fixture docs
                    # without a stored date would inherit as "now" and sort
                    # ahead of real schedules.
                    raw_gen = schedule_data.get("generated_date")
                    if isinstance(raw_gen, str):
                        try:
                            raw_gen = datetime.fromisoformat(raw_gen)
                        except ValueError:
                            raw_gen = None
                    schedules.append(
                        (raw_gen if isinstance(raw_gen, datetime) else datetime.min, schedule)
                    )
                except Exception as e:
                    logger.warning(f"Failed to parse schedule {doc.id}: {str(e)}")

            # Newest-first MUST hold on every backend: the local in-memory
            # Firestore fallback ignores order_by(), and legacy docs without
            # generated_date sort last instead of hijacking slot 0.
            schedules.sort(key=lambda item: item[0], reverse=True)
            schedules = [s for _, s in schedules]

            logger.info(f"Retrieved {len(schedules)} schedules for student {student_id}")
            return schedules
            
        except Exception as e:
            logger.error(f"Error retrieving student schedules: {str(e)}")
            raise ScheduleServiceError(f"Failed to retrieve student schedules: {str(e)}")
    
    def get_schedule_history(
        self,
        student_id: str,
        limit: int = 10
    ) -> List[Schedule]:
        """
        Get schedule history for a student.
        
        Args:
            student_id: Student identifier
            limit: Maximum number of schedules to return
        
        Returns:
            List of Schedule objects (newest first)
        
        Example:
            >>> history = service.get_schedule_history("student_123", limit=5)
            >>> print(f"Total schedules: {len(history)}")
        """
        logger.info(f"Retrieving schedule history for student: {student_id}")
        
        try:
            schedules = self.get_student_schedules(student_id)
            
            # Already sorted by generated_date (newest first)
            # Limit results
            return schedules[:limit]
            
        except Exception as e:
            logger.error(f"Error retrieving schedule history: {str(e)}")
            raise ScheduleServiceError(f"Failed to retrieve schedule history: {str(e)}")
    
    def update_schedule(
        self,
        schedule_id: str,
        updates: Dict[str, Any]
    ) -> Schedule:
        """
        Update existing schedule.
        
        Args:
            schedule_id: Schedule identifier
            updates: Dictionary of fields to update
        
        Returns:
            Updated Schedule object
        
        Example:
            >>> updates = {"status": "completed"}
            >>> schedule = service.update_schedule("schedule_123", updates)
        """
        logger.info(f"Updating schedule: {schedule_id}")
        
        try:
            # Fetch existing schedule
            schedule_data = fetch_schedule_from_firestore(schedule_id)
            
            # Merge updates
            schedule_data.update(updates)
            
            # Parse to Schedule model to validate
            # Handle date conversions
            if "exam_date" in schedule_data and isinstance(schedule_data["exam_date"], str):
                schedule_data["exam_date"] = datetime.fromisoformat(
                    schedule_data["exam_date"]
                ).date()
            
            if "generated_date" in schedule_data and isinstance(schedule_data["generated_date"], str):
                schedule_data["generated_date"] = datetime.fromisoformat(
                    schedule_data["generated_date"]
                )
            
            if "days" in schedule_data:
                for day in schedule_data["days"]:
                    if "schedule_date" in day and isinstance(day["schedule_date"], str):
                        day["schedule_date"] = datetime.fromisoformat(
                            day["schedule_date"]
                        ).date()
            
            schedule = Schedule(**schedule_data)
            
            # Save to Firestore
            save_schedule_to_firestore(schedule)
            
            logger.info(f"Successfully updated schedule: {schedule_id}")
            return schedule
            
        except Exception as e:
            logger.error(f"Error updating schedule {schedule_id}: {str(e)}")
            raise ScheduleServiceError(f"Failed to update schedule: {str(e)}")
    
    def delete_schedule(self, schedule_id: str) -> bool:
        """
        Soft delete schedule (mark as abandoned).
        
        Args:
            schedule_id: Schedule identifier
        
        Returns:
            True if successful
        
        Example:
            >>> success = service.delete_schedule("schedule_123")
            >>> print(f"Deleted: {success}")
        """
        logger.info(f"Deleting schedule (soft): {schedule_id}")
        
        try:
            # Update status to abandoned
            updates = {
                "status": ScheduleStatus.ABANDONED.value
            }
            
            self.update_schedule(schedule_id, updates)
            
            logger.info(f"Successfully deleted schedule: {schedule_id}")
            return True
            
        except Exception as e:
            logger.error(f"Error deleting schedule {schedule_id}: {str(e)}")
            raise ScheduleServiceError(f"Failed to delete schedule: {str(e)}")

