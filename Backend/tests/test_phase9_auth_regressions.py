"""
Phase 9 — Authentication regression tests discovered by real-browser E2E.

Pins fail-closed parent password verification: email registration must persist
a bcrypt password_hash, wrong passwords must return 401, and passwordless
(phone/Google) profiles must never authenticate via arbitrary passwords.
"""

from fastapi.testclient import TestClient

from utils.firebase_config import get_firestore_client


def _register_parent(client: TestClient, email: str, password: str) -> str:
    res = client.post(
        "/api/auth/register/parent/email",
        json={"email": email, "password": password, "language": "en"},
    )
    assert res.status_code == 201, res.text
    return res.json()["parent_id"]


def test_email_registered_parent_password_hashed_and_wrong_password_rejected(client: TestClient):
    email = "p9.reg.parent@example.com"
    password = "CorrectHorse123!"
    parent_id = _register_parent(client, email, password)

    doc = get_firestore_client().collection("parents").document(parent_id).get().to_dict()
    assert doc.get("password") in (None, ""), "plaintext password must never be stored"
    assert str(doc.get("password_hash", "")).startswith("$2"), "bcrypt password_hash must be persisted"

    wrong = client.post("/api/auth/login/email", json={"email": email, "password": "WrongPass999!"})
    assert wrong.status_code == 401, wrong.text

    ok = client.post("/api/auth/login/email", json={"email": email, "password": password})
    assert ok.status_code == 200, ok.text
    assert ok.json()["parent_id"] == parent_id
    assert ok.json()["token"]


def test_passwordless_parent_cannot_login_with_arbitrary_password(client: TestClient):
    db = get_firestore_client()
    uid = "parent_phone_only_9"
    email = "p9.phone.only@example.com"
    db.collection("parents").document(uid).set({
        "parent_id": uid,
        "email": email,
        "phone": "+919800000009",
        "role": "parent",
        "registration_method": "phone",
    })
    from utils.firebase_config import get_auth_client
    get_auth_client().create_user(uid=uid, email=email, phone_number="+919800000009")

    res = client.post("/api/auth/login/email", json={"email": email, "password": "AnyArbitrary123!"})
    assert res.status_code == 401, res.text


def test_registered_child_wrong_password_rejected(client: TestClient):
    email = "p9.child.parent@example.com"
    parent_id = _register_parent(client, email, "ParentPass123!")
    tok = client.post(
        "/api/auth/login/email", json={"email": email, "password": "ParentPass123!"}
    ).json()["token"]
    headers = {"Authorization": f"Bearer {tok}"}

    created = client.post(
        "/api/parent/children/create",
        headers=headers,
        json={
            "name": "P9 Child",
            "email": "p9.child@example.com",
            "age": 15,
            "grade": 10,
            "current_level": "beginner",
            "username": "p9_child_user",
            "password": "ChildPass123!",
        },
    )
    assert created.status_code in (200, 201), created.text

    bad = client.post(
        "/api/auth/login/child",
        json={"email": "p9.child@example.com", "password": "WrongChild999!"},
    )
    assert bad.status_code == 401, bad.text

    good = client.post(
        "/api/auth/login/child",
        json={"email": "p9.child@example.com", "password": "ChildPass123!"},
    )
    assert good.status_code == 200, good.text
    assert good.json()["token"]
