"""
pytest Configuration for eKlAVYA API Tests

- Excludes legacy ad-hoc test scripts (they require Firebase/Gemini and are
  not part of the eKlAVYA suite).
- Installs a freshly seeded in-memory repository per test.
- Neutralizes the legacy global rate limiter for the test suite (the
  eKlAVYA RATE_LIMITED behavior is tested at service level instead).
"""

import os

# The eKlAVYA suite authenticates with development identity headers
# (X-User-Id / X-User-Role), which core.security only honors when
# TESTING_MODE is enabled. Backend/.env sets TESTING_MODE=false for the
# running dev server, and app startup caches that setting — so pin the test
# process to testing mode BEFORE any app module can load settings.
os.environ["TESTING_MODE"] = "true"
# Several auth/assignment tests rely on the seeded demo parent + child;
# keep them independent of a developer's Backend/.env DEMO_SEEDING=false.
os.environ["DEMO_SEEDING"] = "true"

# Tests must never touch real cloud Firestore or the on-disk JSON snapshot,
# even when a service-account file is present in the working tree. Force the
# in-memory fallback (nonexistent credentials path) and disable snapshot
# persistence before any app module can initialize Firebase.
os.environ["FIREBASE_CREDENTIALS_PATH"] = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), ".nonexistent-test-credentials.json"
)
os.environ["IN_MEMORY_PERSIST"] = "false"

# Keep automated SuperAdmin test suites isolated from developer Backend/.env overrides.
os.environ["SUPERADMIN_EMAIL"] = "admin@eklavya.ai"
os.environ["SUPERADMIN_ALLOWED_EMAILS"] = ""
os.environ.pop("SUPERADMIN_PASSWORD", None)
os.environ["SUPERADMIN_PASSWORD_HASH"] = "$2b$12$xaGSvIezWdLZjtmp5lXAGOrnr28mXIb00SkaA.4VFZe97VQ6URR26"

import pytest
from fastapi.testclient import TestClient

from core.config import reset_settings_cache

reset_settings_cache()

# Legacy scripts under tests/ are not part of the eKlAVYA suite.
collect_ignore = [
    "comprehensive_endpoint_test.py",
    "create_test_student.py",
    "debug_gemini_response.py",
    "debug_question_generation_detailed.py",
    "debug_question_validation.py",
    "init_firestore.py",
    "run_endpoint_tests.py",
    "simple_child_login_test.py",
    "simple_test_study_center.py",
    "smoke_test_hermes.py",
    "test_all_endpoints.py",
    "test_batch_api.py",
    "test_batch_simple.py",
    "test_child_login.py",
    "test_endpoints_mock.py",
    "test_endpoints_mock_fixed.py",
    "test_gemini_endpoint.py",
    "test_hermes.py",
    "test_hermes_features.py",
    "test_marks_and_sathee_endpoints.py",
    "test_rag_endpoint_simple.py",
    "test_study_center_api.py",
    "test_validation_simple.py",
    "validate_child_login.py",
]

# Neutralize the legacy middleware rate limiter for tests. eKlAVYA
# RATE_LIMITED behavior (simulated-call frequency limits) is enforced in the
# communication service and tested directly.
from middleware import rate_limiter as _legacy_rate_limiter

_legacy_rate_limiter.RATE_LIMITS.clear()
_legacy_rate_limiter.RATE_LIMITS["default"] = 1_000_000
_legacy_rate_limiter.GLOBAL_RATE_LIMIT = 1_000_000_000

# Deterministic development identities (seed.py)
STUDENT_AARAV = "student_aarav"
STUDENT_MEERA = "student_meera"
TEACHER_RAO = "teacher_rao"
PARENT_RAJESH = "parent_rajesh"
ADMIN_LOCAL = "admin_local"
CLASS_12A = "class_12a"

SYLLABUS_ID = "syl_mock_v1"
SUBJECT_PHYSICS = "sub_physics"
SUBJECT_CHEMISTRY = "sub_chemistry"
CHAPTER_ROTATIONAL = "ch_rotational_motion"
CHAPTER_WORK_ENERGY = "ch_work_energy_power"
CHAPTER_CHEM_BONDING = "ch_chemical_bonding"
TOPIC_KINETIC_ENERGY = "top_kinetic_energy"
TOPIC_CHEMICAL_BONDING = "top_covalent_bonding"
TOPIC_MOMENT_INERTIA = "top_moment_of_inertia"


def auth_headers(user_id: str, role: str = "student", name: str = None) -> dict:
    """Development identity headers for TESTING_MODE authentication."""
    headers = {"X-User-Id": user_id, "X-User-Role": role}
    if name:
        headers["X-User-Name"] = name
    return headers


@pytest.fixture()
def app():
    from main import app as fastapi_app

    return fastapi_app


@pytest.fixture(autouse=True)
def fresh_repository(app):
    """Install a freshly seeded repository and reset in-memory rate/config state before every test."""
    from repositories.memory import InMemoryRepository
    from seed import bootstrap_development_data
    from services import system_config_service

    repository = InMemoryRepository()
    bootstrap_development_data(repository)
    app.state.repository = repository

    limiter = _legacy_rate_limiter.get_rate_limiter()
    limiter.global_requests.clear()
    limiter.user_requests.clear()

    with system_config_service._AUTHORITY._lock:
        system_config_service._AUTHORITY._config = system_config_service._default_config_dict()
        system_config_service._AUTHORITY._last_refresh_monotonic = 0.0

    yield repository


@pytest.fixture()
def client(app):
    with TestClient(app) as test_client:
        yield test_client
