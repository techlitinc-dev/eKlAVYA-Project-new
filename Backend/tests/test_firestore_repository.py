"""
Firestore Repository Verification Suite

CRUD, type round-trips (datetime, date, enums, lists) and query semantics of
FirestoreRepository, run entirely offline against the in-memory Firestore
client (injected), plus backend-selection factory tests.

Cloud-Firestore connectivity is verified separately in the live integration
check; these tests must stay hermetic.
"""

import pytest
from datetime import date, datetime, timezone

from core.config import Settings
from models.common import Entity
from models.communication import Message, MessageKind
from models.planner import PlannerTask, TaskSource, TaskStatus, TaskType
from repositories import create_repository
from repositories.firestore import FirestoreRepository
from utils.firebase_config import InMemoryFirestoreClient


@pytest.fixture
def repo():
    return FirestoreRepository(client=InMemoryFirestoreClient())


def _task(task_id="task_1", student="student_aarav", title="Revise kinematics"):
    return PlannerTask(
        id=task_id,
        student_id=student,
        title=title,
        task_type=TaskType.revision,
        status=TaskStatus.pending,
        scheduled_date=date(2026, 12, 15),
        start_minute=9 * 60,
        duration_minutes=45,
        teacher_fields=["note_a"],
        completed_at=None,
        source=TaskSource.manual,
    )


class TestCrud:
    def test_put_get_round_trip(self, repo):
        task = _task()
        repo.put(task)
        got = repo.get(PlannerTask, "task_1")
        assert got is not None
        assert got.id == "task_1"
        assert got.task_type == TaskType.revision      # enum preserved
        assert got.status == TaskStatus.pending
        assert got.scheduled_date == date(2026, 12, 15)  # date preserved
        assert got.start_minute == 540
        assert got.teacher_fields == ["note_a"]
        assert isinstance(got.created_at, datetime)     # datetime preserved
        assert got.created_at.tzinfo is not None

    def test_get_missing_returns_none(self, repo):
        assert repo.get(PlannerTask, "nope") is None

    def test_put_overwrites(self, repo):
        repo.put(_task())
        updated = _task(title="Revise thermodynamics")
        updated.status = TaskStatus.completed
        repo.put(updated)
        got = repo.get(PlannerTask, "task_1")
        assert got.title == "Revise thermodynamics"
        assert got.status == TaskStatus.completed

    def test_delete_semantics(self, repo):
        repo.put(_task())
        assert repo.delete(PlannerTask, "task_1") is True
        assert repo.get(PlannerTask, "task_1") is None
        assert repo.delete(PlannerTask, "task_1") is False

    def test_all_and_count(self, repo):
        repo.put(_task("task_1", student="student_aarav"))
        repo.put(_task("task_2", student="student_meera"))
        repo.put(_task("task_3", student="student_aarav", title="Mock drill"))
        assert repo.count(PlannerTask) == 3
        ids = {t.id for t in repo.all(PlannerTask)}
        assert ids == {"task_1", "task_2", "task_3"}

    def test_find_and_first(self, repo):
        repo.put(_task("task_1", student="student_aarav"))
        repo.put(_task("task_2", student="student_meera"))
        matches = repo.find(PlannerTask, student_id="student_aarav")
        assert {t.id for t in matches} == {"task_1"}
        first = repo.first(PlannerTask, student_id="student_meera")
        assert first is not None and first.id == "task_2"
        assert repo.first(PlannerTask, student_id="nobody") is None
        assert repo.count(PlannerTask, status=TaskStatus.pending) == 2  # enum query

    def test_message_entity_round_trip(self, repo):
        msg = Message(
            id="msg_1",
            recipient_id="parent_rajesh",
            kind=MessageKind.announcement,
            title="Weekly report ready",
            body="Aarav completed 4 tasks.",
        )
        repo.put(msg)
        got = repo.get(Message, "msg_1")
        assert got.kind == MessageKind.announcement
        assert got.read is False
        assert got.read_at is None

    def test_reset_guard_refuses_real_client_shape(self, repo, monkeypatch):
        class FakeRealClient:
            pass

        monkeypatch.setattr(repo, "_db", FakeRealClient())
        with pytest.raises(RuntimeError):
            repo.reset()

    def test_reset_clears_in_memory_client(self, repo):
        repo.put(_task())
        repo.reset()
        assert repo.count(PlannerTask) == 0


class TestFactory:
    def test_selects_memory(self):
        repo = create_repository(Settings(repository_backend="memory"))
        assert type(repo).__name__ == "InMemoryRepository"

    def test_selects_firestore(self):
        repo = create_repository(Settings(repository_backend="firestore"))
        assert type(repo).__name__ == "FirestoreRepository"

    def test_rejects_unknown_backend(self):
        with pytest.raises(ValueError):
            create_repository(Settings(repository_backend="mongodb"))

    def test_default_is_memory(self):
        repo = create_repository(Settings())
        assert type(repo).__name__ == "InMemoryRepository"
