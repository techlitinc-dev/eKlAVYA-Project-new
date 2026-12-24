"""
Parent Dashboard Service

This service provides dashboard and reporting functionality for parents
to monitor their child's progress and performance.

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
from datetime import datetime, date, timedelta
from typing import Dict, List, Optional, Any

from models.parent_models import (
    ChildDashboard,
    WeeklyReport,
    NotificationSettings,
    Goal,
    GoalRequest,
    GoalUpdateRequest
)
from utils.firebase_config import get_firestore_client

logger = logging.getLogger(__name__)


class ParentDashboardService:
    """Service for parent dashboard and reporting."""
    
    def __init__(self):
        """Initialize the service."""
        self.db = get_firestore_client()
    
    def get_child_dashboard(self, child_id: str) -> ChildDashboard:
        """
        Get dashboard overview for a child.
        
        Args:
            child_id: Child identifier
        
        Returns:
            ChildDashboard with current status
        """
        logger.info(f"Getting dashboard for child: {child_id}")
        
        try:
            # Get child profile
            child_doc = self.db.collection("children").document(child_id).get()
            if not child_doc.exists:
                raise ValueError(f"Child not found: {child_id}")
            
            child_data = child_doc.to_dict()
            
            # Get active schedule. Single-equality query only: multi-field
            # where requires composite indexes in real Firestore, so the
            # status filter is applied while scanning (per-student sets are tiny).
            schedule_query = self.db.collection("schedules")\
                .where("student_id", "==", child_id)\
                .stream()

            schedule_data = None
            for doc in schedule_query:
                doc_data = doc.to_dict()
                if doc_data and doc_data.get("status") == "active":
                    schedule_data = doc_data
                    break
            
            # Get recent analytics. Single-equality query only (equality +
            # order_by on different fields needs composite indexes in real
            # Firestore); recency sorting happens client-side.
            analytics_query = sorted(
                self.db.collection("analytics_reports")
                .where("student_id", "==", child_id)
                .stream(),
                key=lambda d: str((d.to_dict() or {}).get("created_at") or ""),
                reverse=True,
            )[:1]
            
            analytics_data = None
            for doc in analytics_query:
                analytics_data = doc.to_dict()
                break
            
            if not analytics_data:
                fallback_query = sorted(
                    self.db.collection("analytics")
                    .where("student_id", "==", child_id)
                    .stream(),
                    key=lambda d: str((d.to_dict() or {}).get("created_at") or ""),
                    reverse=True,
                )[:1]
                for doc in fallback_query:
                    analytics_data = doc.to_dict()
                    break
            
            # Get progress data
            # Get progress data. Single-equality query only; recency sorting
            # happens client-side (no composite index needed).
            progress_query = sorted(
                self.db.collection("progress")
                .where("student_id", "==", child_id)
                .stream(),
                key=lambda d: str((d.to_dict() or {}).get("date") or ""),
                reverse=True,
            )[:7]
            
            progress_entries = [doc.to_dict() for doc in progress_query]
            
            # Aggregate real study hours across progress, schedule_progress,
            # diagnostic_tests, custom_attempts, and hermes_usage.
            hours_by_date = self._collect_study_hours_by_date(child_id, progress_entries)
            today_str = date.today().isoformat()
            week_cutoff = (date.today() - timedelta(days=6)).isoformat()

            current_streak = self._resolve_streak(child_id, progress_entries, hours_by_date)
            hours_today = round(hours_by_date.get(today_str, 0.0), 2)
            hours_week = round(
                sum(h for d, h in hours_by_date.items() if d >= week_cutoff),
                2,
            )
            
            # Determine schedule status
            schedule_status = "on_track"
            days_until_exam = 0
            overall_progress = 0.0
            
            if schedule_data:
                overall_progress = schedule_data.get("completion_percentage", 0.0)
                exam_date = schedule_data.get("exam_date")
                if isinstance(exam_date, str):
                    exam_date = datetime.fromisoformat(exam_date).date()
                days_until_exam = (exam_date - date.today()).days
                
                # Determine if on track
                expected_progress = (1 - (days_until_exam / schedule_data.get("total_days", 1))) * 100
                if overall_progress < expected_progress - 10:
                    schedule_status = "behind"
                elif overall_progress > expected_progress + 10:
                    schedule_status = "ahead"
            
            # Get weak areas from analytics
            weak_areas = []
            if analytics_data:
                weak_topics = analytics_data.get("weak_topics", [])[:3]
                for topic in weak_topics:
                    weak_areas.append({
                        "subject": topic.get("subject", "Unknown"),
                        "topic": topic.get("topic", "Unknown"),
                        "accuracy": f"{topic.get('accuracy', 0):.0f}%"
                    })
            
            # Get upcoming tasks from schedule
            upcoming_tasks = []
            if schedule_data and "days" in schedule_data:
                today = date.today()
                for day in schedule_data["days"][:5]:  # Next 5 days
                    day_date = day.get("schedule_date")
                    if isinstance(day_date, str):
                        day_date = datetime.fromisoformat(day_date).date()
                    
                    if day_date >= today:
                        for topic in day.get("topics", [])[:2]:  # First 2 topics
                            upcoming_tasks.append({
                                "date": day_date.isoformat(),
                                "topic": f"{topic.get('subject')} - {topic.get('topic')}",
                                "duration": f"{topic.get('estimated_hours', 0)} hours"
                            })
            
            # Get recent test score
            recent_test_score = None
            if analytics_data:
                recent_test_score = analytics_data.get("percentage", None)
            
            # Get last active time
            last_active = datetime.utcnow()
            if progress_entries:
                last_active = progress_entries[0].get("timestamp", datetime.utcnow())
                if isinstance(last_active, str):
                    last_active = datetime.fromisoformat(last_active)
            
            dashboard = ChildDashboard(
                child_id=child_id,
                child_name=child_data.get("name", "Unknown"),
                overall_progress=overall_progress,
                current_streak=current_streak,
                hours_studied_today=hours_today,
                hours_studied_week=hours_week,
                schedule_status=schedule_status,
                days_until_exam=days_until_exam,
                weak_areas=weak_areas,
                upcoming_tasks=upcoming_tasks,
                recent_test_score=recent_test_score,
                last_active=last_active
            )
            
            logger.info(f"Dashboard generated for child: {child_id}")
            return dashboard
            
        except Exception as e:
            logger.error(f"Error getting dashboard: {e}")
            raise
    
    def get_weekly_report(self, child_id: str, week_start: Optional[date] = None) -> WeeklyReport:
        """
        Get weekly progress report for a child.
        
        Args:
            child_id: Child identifier
            week_start: Week start date (defaults to current week)
        
        Returns:
            WeeklyReport with weekly metrics
        """
        logger.info(f"Getting weekly report for child: {child_id}")
        
        if week_start is None:
            # Get current week start (Monday)
            today = date.today()
            week_start = today - timedelta(days=today.weekday())
        
        week_end = week_start + timedelta(days=6)
        
        try:
            # Single-equality query only; the date range filter runs
            # client-side (equality+range would need a composite index the
            # service account cannot create). Fetch once, filter both weeks.
            all_progress = [
                doc.to_dict()
                for doc in self.db.collection("progress")
                .where("student_id", "==", child_id)
                .stream()
            ]

            def _in_week(entry: Dict, start: date, end: date) -> bool:
                entry_date = entry.get("date")
                if entry_date is None:
                    return False
                entry_date = str(entry_date)[:10]
                return start.isoformat() <= entry_date <= end.isoformat()

            progress_entries = [e for e in all_progress if _in_week(e, week_start, week_end)]

            # Get previous week for comparison
            prev_week_start = week_start - timedelta(days=7)
            prev_week_end = week_start - timedelta(days=1)

            prev_progress_entries = [e for e in all_progress if _in_week(e, prev_week_start, prev_week_end)]

            # Get tests taken this week (test_submissions + completed diagnostic_tests fallback)
            all_submissions: List[Dict[str, Any]] = []
            seen_test_ids = set()
            for doc in (
                self.db.collection("test_submissions")
                .where("student_id", "==", child_id)
                .stream()
            ):
                d = doc.to_dict() or {}
                if d.get("test_id"):
                    seen_test_ids.add(str(d["test_id"]))
                all_submissions.append(d)

            for doc in (
                self.db.collection("diagnostic_tests")
                .where("student_id", "==", child_id)
                .stream()
            ):
                dt = doc.to_dict() or {}
                tid = str(dt.get("test_id") or doc.id)
                if tid in seen_test_ids or str(dt.get("status") or "").lower() != "completed":
                    continue
                res = dt.get("results") if isinstance(dt.get("results"), dict) else {}
                all_submissions.append({
                    "test_id": tid,
                    "student_id": child_id,
                    "percentage": res.get("percentage", 0),
                    "section_scores": res.get("section_scores", {}),
                    "submission_time": dt.get("submission_time") or res.get("submission_time") or dt.get("updated_at"),
                })

            def _submitted_in_week(entry: Dict, start: date, end: date) -> bool:
                submitted = (
                    entry.get("submission_date")
                    or entry.get("submitted_at")
                    or entry.get("submission_time")
                )
                if submitted is None:
                    return False
                submitted = str(submitted)[:10]
                return start.isoformat() <= submitted <= end.isoformat()

            test_submissions = [t for t in all_submissions if _submitted_in_week(t, week_start, week_end)]
            tests_taken = len(test_submissions)

            # Calculate metrics (merging legacy progress + real test/schedule/hermes activity)
            hours_by_date = self._collect_study_hours_by_date(child_id, all_progress)
            w_start_str = week_start.isoformat()
            w_end_str = week_end.isoformat()
            pw_start_str = prev_week_start.isoformat()
            pw_end_str = prev_week_end.isoformat()

            total_hours = round(
                sum(h for d, h in hours_by_date.items() if w_start_str <= d <= w_end_str),
                2,
            )
            previous_week_hours = round(
                sum(h for d, h in hours_by_date.items() if pw_start_str <= d <= pw_end_str),
                2,
            )

            topics_completed = sum(
                len(entry.get("topics_completed", [])) for entry in progress_entries
            )

            average_test_score = None
            if test_submissions:
                scores = [float(test.get("percentage") or 0) for test in test_submissions]
                average_test_score = round(sum(scores) / len(scores), 2)
            
            # Calculate attendance rate
            active_dates_in_week = {
                d for d, h in hours_by_date.items() if w_start_str <= d <= w_end_str and h > 0
            }
            for t in test_submissions:
                sub = str(t.get("submission_date") or t.get("submitted_at") or t.get("submission_time") or "")[:10]
                if w_start_str <= sub <= w_end_str:
                    active_dates_in_week.add(sub)
            days_with_activity = len(active_dates_in_week)
            attendance_rate = round((days_with_activity / 7) * 100, 1)
            
            # Subject breakdown
            subject_breakdown: Dict[str, Dict[str, float]] = {}
            for entry in progress_entries:
                for topic in entry.get("topics_completed", []):
                    subject = topic.get("subject", "Unknown")
                    if subject not in subject_breakdown:
                        subject_breakdown[subject] = {"hours": 0.0, "score": 0.0}
                    subject_breakdown[subject]["hours"] += topic.get("hours", 0)
            
            # Add scores from tests (supports both subject_scores floats and section_scores dicts)
            for test in test_submissions:
                raw_scores = test.get("subject_scores") or test.get("section_scores") or {}
                if isinstance(raw_scores, dict):
                    for subject, val in raw_scores.items():
                        if subject not in subject_breakdown:
                            subject_breakdown[subject] = {"hours": 0.0, "score": 0.0}
                        if isinstance(val, dict):
                            pct = val.get("percentage")
                            if pct is None and val.get("total_marks"):
                                pct = round(
                                    max(0.0, float(val.get("score", 0)))
                                    / max(1.0, float(val.get("total_marks", 1)))
                                    * 100,
                                    2,
                                )
                            if pct is not None:
                                subject_breakdown[subject]["score"] = float(pct)
                        elif isinstance(val, (int, float)):
                            subject_breakdown[subject]["score"] = float(val)
            
            # Achievements this week
            achievements = []
            if days_with_activity >= 7:
                achievements.append("Perfect attendance - 7 days!")
            if total_hours >= 35:
                achievements.append("Study champion - 35+ hours!")
            if topics_completed >= 10:
                achievements.append(f"Completed {topics_completed} topics")
            
            # Areas of concern
            areas_of_concern = []
            if attendance_rate < 70:
                areas_of_concern.append("Low study attendance")
            if average_test_score and average_test_score < 60:
                areas_of_concern.append("Test scores need improvement")
            if total_hours < previous_week_hours * 0.8:
                areas_of_concern.append("Study hours decreased significantly")
            
            report = WeeklyReport(
                child_id=child_id,
                week_start=week_start,
                week_end=week_end,
                total_hours_studied=total_hours,
                previous_week_hours=previous_week_hours,
                topics_completed=topics_completed,
                tests_taken=tests_taken,
                average_test_score=average_test_score,
                attendance_rate=attendance_rate,
                subject_breakdown=subject_breakdown,
                achievements=achievements,
                areas_of_concern=areas_of_concern
            )
            
            logger.info(f"Weekly report generated for child: {child_id}")
            return report
            
        except Exception as e:
            logger.error(f"Error getting weekly report: {e}")
            raise
    
    def _calculate_streak(self, progress_entries: List[Dict]) -> int:
        """Calculate current study streak."""
        if not progress_entries:
            return 0
        
        # Sort by date descending
        sorted_entries = sorted(
            progress_entries,
            key=lambda x: x.get("date", ""),
            reverse=True
        )
        
        streak = 0
        expected_date = date.today()
        
        for entry in sorted_entries:
            entry_date = entry.get("date")
            if isinstance(entry_date, str):
                entry_date = datetime.fromisoformat(entry_date).date()
            
            if entry_date == expected_date:
                streak += 1
                expected_date -= timedelta(days=1)
            else:
                break
        
        return streak
    
    def _calculate_hours_today(self, progress_entries: List[Dict]) -> float:
        """Calculate hours studied today."""
        today = date.today().isoformat()
        
        for entry in progress_entries:
            if entry.get("date") == today:
                return entry.get("hours_studied", 0.0)
        
        return 0.0
    
    def _calculate_hours_week(self, progress_entries: List[Dict]) -> float:
        """Calculate hours studied this week."""
        week_start = date.today() - timedelta(days=date.today().weekday())
        
        total_hours = 0.0
        for entry in progress_entries:
            entry_date = entry.get("date")
            if isinstance(entry_date, str):
                entry_date = datetime.fromisoformat(entry_date).date()
            
            if entry_date >= week_start:
                total_hours += entry.get("hours_studied", 0.0)
        
        return total_hours
    
    def get_notification_settings(self, parent_id: str) -> NotificationSettings:
        """Get notification settings for a parent."""
        logger.info(f"Getting notification settings for parent: {parent_id}")
        
        try:
            doc = self.db.collection("notification_settings").document(parent_id).get()
            
            if doc.exists:
                data = doc.to_dict()
                return NotificationSettings(**data)
            else:
                # Return default settings
                return NotificationSettings(parent_id=parent_id)
                
        except Exception as e:
            logger.error(f"Error getting notification settings: {e}")
            raise
    
    def update_notification_settings(
        self,
        parent_id: str,
        settings: NotificationSettings
    ) -> NotificationSettings:
        """Update notification settings for a parent."""
        logger.info(f"Updating notification settings for parent: {parent_id}")
        
        try:
            self.db.collection("notification_settings").document(parent_id).set(
                settings.model_dump()
            )
            
            logger.info(f"Notification settings updated for parent: {parent_id}")
            return settings
            
        except Exception as e:
            logger.error(f"Error updating notification settings: {e}")
            raise
    
    def _compute_goal_metrics(self, child_id: str) -> Dict[str, float]:
        """Compute live student progress metrics for each supported goal_type."""
        best_score = 0.0
        completed_test_ids = set()
        custom_test_count = 0

        try:
            for doc in self.db.collection("test_submissions").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                tid = str(d.get("test_id") or doc.id)
                completed_test_ids.add(tid)
                pct = float(d.get("percentage") or 0)
                if pct > best_score:
                    best_score = pct
        except Exception:
            pass

        try:
            for doc in self.db.collection("diagnostic_tests").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                if str(d.get("status") or "").lower() != "completed":
                    continue
                tid = str(d.get("test_id") or doc.id)
                completed_test_ids.add(tid)
                res = d.get("results") if isinstance(d.get("results"), dict) else {}
                pct = float(res.get("percentage") or d.get("percentage") or 0)
                if pct > best_score:
                    best_score = pct
        except Exception:
            pass

        try:
            for field_name in ("student_id", "overview.student_id"):
                for doc in self.db.collection("analytics_reports").where(field_name, "==", child_id).stream():
                    d = doc.to_dict() or {}
                    ov = d.get("overview") if isinstance(d.get("overview"), dict) else {}
                    pct = float(ov.get("percentage") or d.get("percentage") or 0)
                    if pct > best_score:
                        best_score = pct
        except Exception:
            pass

        try:
            for _ in self.db.collection("custom_attempts").where("studentId", "==", child_id).stream():
                custom_test_count += 1
        except Exception:
            pass

        progress_entries: List[Dict[str, Any]] = []
        legacy_topics = 0
        try:
            for doc in self.db.collection("progress").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                progress_entries.append(d)
                tc = d.get("topics_completed")
                if isinstance(tc, list):
                    legacy_topics += len(tc)
                elif isinstance(tc, (int, float)):
                    legacy_topics += int(tc)
        except Exception:
            pass

        schedule_topics = 0
        try:
            for doc in self.db.collection("schedule_progress").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                if str(d.get("status") or "").lower() == "completed" or d.get("completed") is True:
                    schedule_topics += 1
        except Exception:
            pass

        hours_by_date = self._collect_study_hours_by_date(child_id, progress_entries)
        today_hours = round(hours_by_date.get(date.today().isoformat(), 0.0), 2)

        return {
            "target_score": round(best_score, 1),
            "daily_hours": today_hours,
            "topic_completion": float(schedule_topics + legacy_topics),
            "test_count": float(len(completed_test_ids) + custom_test_count),
        }

    def create_goal(self, parent_id: str, request: GoalRequest) -> Goal:
        """Create a new goal for a child with live initial progress."""
        logger.info(f"Creating goal for child: {request.child_id}")
        
        try:
            goal_id = f"goal_{request.child_id}_{int(datetime.utcnow().timestamp())}"
            metrics = self._compute_goal_metrics(request.child_id)
            initial_value = float(metrics.get(request.goal_type, 0.0))
            is_done = request.target_value > 0 and initial_value >= request.target_value
            now = datetime.utcnow()
            
            goal = Goal(
                goal_id=goal_id,
                child_id=request.child_id,
                goal_type=request.goal_type,
                target_value=request.target_value,
                current_value=initial_value,
                deadline=request.deadline,
                status="completed" if is_done else "active",
                created_at=now,
                completed_at=now if is_done else None,
            )
            
            self.db.collection("goals").document(goal_id).set(
                goal.model_dump(mode="json")
            )
            
            logger.info(f"Goal created: {goal_id}")
            return goal
            
        except Exception as e:
            logger.error(f"Error creating goal: {e}")
            raise
    
    def get_goals(self, child_id: str) -> List[Goal]:
        """Get all goals for a child, syncing live progress for active goals."""
        logger.info(f"Getting goals for child: {child_id}")
        
        try:
            # Single-equality query only; recency sorting client-side (no
            # composite index needed on real Firestore).
            query = sorted(
                self.db.collection("goals")
                .where("child_id", "==", child_id)
                .stream(),
                key=lambda d: str((d.to_dict() or {}).get("created_at") or ""),
                reverse=True,
            )
            
            metrics = self._compute_goal_metrics(child_id)
            today_iso = date.today().isoformat()
            goals = []
            for doc in query:
                data = dict(doc.to_dict() or {})
                if data.get("status") == "active":
                    gtype = data.get("goal_type")
                    live_val = float(metrics.get(gtype, data.get("current_value") or 0.0))
                    stored_val = float(data.get("current_value") or 0.0)
                    new_val = live_val if gtype == "daily_hours" else max(stored_val, live_val)
                    target_val = float(data.get("target_value") or 0.0)
                    deadline_str = str(data.get("deadline") or "")[:10]

                    patch: Dict[str, Any] = {}
                    if abs(new_val - stored_val) > 1e-6:
                        data["current_value"] = new_val
                        patch["current_value"] = new_val
                    if target_val > 0 and new_val >= target_val:
                        now_iso = datetime.utcnow().isoformat()
                        data["status"] = "completed"
                        data["completed_at"] = now_iso
                        patch["status"] = "completed"
                        patch["completed_at"] = now_iso
                    elif deadline_str and deadline_str < today_iso:
                        data["status"] = "failed"
                        patch["status"] = "failed"

                    if patch:
                        try:
                            self.db.collection("goals").document(doc.id).update(patch)
                        except Exception:
                            pass

                goals.append(Goal(**data))
            
            logger.info(f"Found {len(goals)} goals for child: {child_id}")
            return goals
            
        except Exception as e:
            logger.error(f"Error getting goals: {e}")
            raise
    
    def update_goal(
        self,
        goal_id: str,
        updates: GoalUpdateRequest
    ) -> Goal:
        """Update a goal."""
        logger.info(f"Updating goal: {goal_id}")
        
        try:
            doc_ref = self.db.collection("goals").document(goal_id)
            doc = doc_ref.get()
            
            if not doc.exists:
                raise ValueError(f"Goal not found: {goal_id}")
            
            goal_data = doc.to_dict()
            
            # Apply updates (use JSON mode so datetime.date serializes as ISO str for Firestore)
            update_dict = updates.model_dump(mode="json", exclude_none=True)
            goal_data.update(update_dict)

            # If status changed to completed, set completion timestamp
            if updates.status == "completed" and goal_data.get("status") != "completed":
                goal_data["completed_at"] = datetime.utcnow().isoformat()

            doc_ref.update(goal_data)
            
            logger.info(f"Goal updated: {goal_id}")
            return Goal(**goal_data)
            
        except Exception as e:
            logger.error(f"Error updating goal: {e}")
            raise

    def _collect_study_hours_by_date(
        self,
        child_id: str,
        progress_entries: List[Dict[str, Any]],
    ) -> Dict[str, float]:
        """Aggregate study hours per YYYY-MM-DD date from all student activity collections."""
        by_date: Dict[str, float] = {}

        def _add(date_val: Any, hours: float) -> None:
            if not date_val or hours <= 0:
                return
            d_str = str(date_val)[:10]
            if len(d_str) == 10:
                by_date[d_str] = by_date.get(d_str, 0.0) + hours

        for entry in progress_entries:
            _add(entry.get("date"), float(entry.get("hours_studied") or 0))

        try:
            for doc in self.db.collection("schedule_progress").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                mins = float(d.get("time_spent_minutes") or 0)
                hrs = float(d.get("actual_hours") or 0) or (mins / 60.0)
                _add(d.get("date") or d.get("completed_at") or d.get("updated_at"), hrs)
        except Exception:
            pass

        try:
            for doc in self.db.collection("diagnostic_tests").where("student_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                if str(d.get("status") or "").lower() != "completed":
                    continue
                res = d.get("results") if isinstance(d.get("results"), dict) else {}
                sec = float(res.get("time_taken") or d.get("time_taken") or 0)
                if sec > 0:
                    _add(d.get("submission_time") or d.get("updated_at"), sec / 3600.0)
        except Exception:
            pass

        try:
            for doc in self.db.collection("custom_attempts").where("studentId", "==", child_id).stream():
                d = doc.to_dict() or {}
                sec = float(d.get("timeTakenSeconds") or 0)
                if sec > 0:
                    _add(d.get("submittedAt") or d.get("createdAt"), sec / 3600.0)
        except Exception:
            pass

        try:
            for doc in self.db.collection("hermes_usage").where("child_id", "==", child_id).stream():
                d = doc.to_dict() or {}
                hrs = (float(d.get("chat_turns") or 0) * 0.05) + (float(d.get("quiz_attempts") or 0) * 0.15)
                if hrs > 0:
                    _add(d.get("date"), hrs)
        except Exception:
            pass

        return by_date

    def _resolve_streak(
        self,
        child_id: str,
        progress_entries: List[Dict[str, Any]],
        hours_by_date: Dict[str, float],
    ) -> int:
        legacy_streak = self._calculate_streak(progress_entries)
        hermes_streak = 0
        try:
            doc = self.db.collection("hermes_gamification").document(child_id).get()
            if doc.exists:
                hermes_streak = int((doc.to_dict() or {}).get("streak_days") or 0)
        except Exception:
            pass

        calc_streak = 0
        today = date.today()
        cursor = today if hours_by_date.get(today.isoformat(), 0) > 0 else (today - timedelta(days=1))
        while hours_by_date.get(cursor.isoformat(), 0) > 0:
            calc_streak += 1
            cursor = cursor - timedelta(days=1)

        return max(legacy_streak, hermes_streak, calc_streak)
