"""
Firebase Configuration and Initialization Module

This module handles the initialization and configuration of Firebase Admin SDK
for the Mentor AI EdTech Platform. It provides singleton access to Firebase
services including Authentication and Firestore.

Features:
- Singleton pattern for Firebase app initialization
- Firestore database client access
- Firebase Authentication client access
- Environment-based configuration
- Comprehensive error handling and logging

Author: Mentor AI Team
Version: 1.0.0
"""

import os
import copy
import json
import uuid
import threading
import time
import logging
from datetime import datetime, timezone
from typing import Optional, Any, Dict, List

import firebase_admin
from firebase_admin import credentials, auth, firestore
from dotenv import load_dotenv

# Load environment variables
load_dotenv()

# Configure logging
logger = logging.getLogger(__name__)

# Global flag to track Firebase initialization status
_firebase_initialized: bool = False
_in_memory_client: Optional["InMemoryFirestoreClient"] = None
_in_memory_auth_client: Optional["InMemoryAuthClient"] = None

from firebase_admin.auth import EmailAlreadyExistsError, UserNotFoundError, PhoneNumberAlreadyExistsError


# ─── Disk snapshot for the in-memory fallback (survives backend restarts) ────

def _snapshot_encode(obj: Any) -> Any:
    if isinstance(obj, datetime):
        return {"__type__": "datetime", "value": obj.isoformat()}
    return str(obj)


def _snapshot_decode(d: Any) -> Any:
    if isinstance(d, dict) and d.get("__type__") == "datetime" and "value" in d:
        try:
            return datetime.fromisoformat(d["value"])
        except (ValueError, TypeError):
            return d["value"]
    return d


class _SnapshotStore:
    """
    JSON file snapshot shared by the in-memory Firestore and Auth clients so
    locally registered accounts, children, and subscriptions survive backend
    restarts. Writes are throttled to one flush per second; the last second
    of writes may be lost on a hard kill, which is acceptable for demo runs.
    """

    def __init__(self, path: str, min_interval: float = 1.0):
        self._path = path
        self._min_interval = min_interval
        self._lock = threading.Lock()
        self._cache: Dict[str, Any] = self._read()
        self._dirty = False
        self._last_flush = 0.0
        self._timer: Optional[threading.Timer] = None

    @property
    def path(self) -> str:
        return self._path

    def _read(self) -> Dict[str, Any]:
        try:
            with open(self._path, "r", encoding="utf-8") as f:
                data = json.load(f, object_hook=_snapshot_decode)
            return data if isinstance(data, dict) else {}
        except (OSError, ValueError):
            return {}

    def get_section(self, name: str) -> Any:
        return self._cache.get(name)

    def save_section(self, name: str, data: Any) -> None:
        with self._lock:
            self._cache[name] = data
            self._dirty = True
            now = time.monotonic()
            if now - self._last_flush >= self._min_interval:
                self._flush_locked()
            elif self._timer is None:
                self._timer = threading.Timer(self._min_interval, self._flush_from_timer)
                self._timer.daemon = True
                self._timer.start()

    def _flush_from_timer(self) -> None:
        with self._lock:
            self._timer = None
            self._flush_locked()

    def _flush_locked(self) -> None:
        if not self._dirty:
            return
        try:
            directory = os.path.dirname(self._path)
            if directory:
                os.makedirs(directory, exist_ok=True)
            tmp_path = f"{self._path}.tmp"
            with open(tmp_path, "w", encoding="utf-8") as f:
                json.dump(self._cache, f, default=_snapshot_encode)
            os.replace(tmp_path, self._path)
            self._dirty = False
            self._last_flush = time.monotonic()
        except (OSError, TypeError) as e:
            logger.warning(f"Could not persist in-memory snapshot to {self._path}: {e}")


def _build_in_memory_clients():
    """Create the fallback clients, wiring disk persistence unless disabled."""
    persist = os.getenv("IN_MEMORY_PERSIST", "true").strip().lower() not in ("0", "false", "no")
    snapshot: Optional[_SnapshotStore] = None
    if persist:
        snapshot_dir = os.getenv(
            "IN_MEMORY_SNAPSHOT_DIR",
            os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "local_data"),
        )
        snapshot = _SnapshotStore(os.path.join(snapshot_dir, "in_memory_store.json"))
    return InMemoryFirestoreClient(snapshot=snapshot), InMemoryAuthClient(snapshot=snapshot)


class InMemoryAuthUser:
    def __init__(
        self,
        uid: str,
        email: Optional[str] = None,
        phone_number: Optional[str] = None,
        display_name: Optional[str] = None,
        email_verified: bool = False,
        disabled: bool = False,
    ):
        self.uid = uid
        self.email = email
        self.phone_number = phone_number
        self.display_name = display_name or (email.split("@")[0] if email else uid)
        self.email_verified = email_verified
        self.disabled = disabled


class InMemoryAuthClient:
    def __init__(self, snapshot: Optional[_SnapshotStore] = None):
        self._users_by_uid: Dict[str, InMemoryAuthUser] = {}
        self._users_by_email: Dict[str, InMemoryAuthUser] = {}
        self._users_by_phone: Dict[str, InMemoryAuthUser] = {}
        self._seed_default_users()
        self._snapshot = snapshot
        if snapshot is not None:
            self._restore(snapshot.get_section("auth_users"))

    def _restore(self, users: Any) -> None:
        if not isinstance(users, list):
            return
        restored = 0
        for u in users:
            try:
                user = InMemoryAuthUser(
                    uid=u["uid"],
                    email=u.get("email"),
                    phone_number=u.get("phone_number"),
                    display_name=u.get("display_name"),
                    email_verified=u.get("email_verified", False),
                    disabled=u.get("disabled", False),
                )
            except (KeyError, TypeError):
                continue
            self._users_by_uid[user.uid] = user
            if user.email:
                self._users_by_email[user.email.lower()] = user
            if user.phone_number:
                self._users_by_phone[user.phone_number] = user
            restored += 1
        if restored:
            logger.info(f"Restored {restored} auth users from snapshot")

    def _persist(self) -> None:
        if self._snapshot is None:
            return
        self._snapshot.save_section("auth_users", [
            {
                "uid": u.uid,
                "email": u.email,
                "phone_number": u.phone_number,
                "display_name": u.display_name,
                "email_verified": u.email_verified,
                "disabled": u.disabled,
            }
            for u in self._users_by_uid.values()
        ])

    def _seed_default_users(self):
        parent = InMemoryAuthUser(
            uid="parent_demo_eklavya",
            email="rajesh.sharma@eklavya.ai",
            phone_number="+919876543210",
            display_name="Dr. Rajesh Sharma",
            email_verified=True,
        )
        child = InMemoryAuthUser(
            uid="child_demo_aarav",
            email="aarav@eklavya.ai",
            phone_number="+919876543211",
            display_name="Aarav Sharma",
            email_verified=True,
        )
        admin = InMemoryAuthUser(
            uid="superadmin_root",
            email="admin@eklavya.ai",
            display_name="eKlAVYA SuperAdmin",
            email_verified=True,
        )
        for u in [parent, child, admin]:
            self._users_by_uid[u.uid] = u
            if u.email:
                self._users_by_email[u.email.lower()] = u
            if u.phone_number:
                self._users_by_phone[u.phone_number] = u

    def create_user(self, **kwargs) -> InMemoryAuthUser:
        email = kwargs.get("email")
        phone = kwargs.get("phone_number")
        uid = kwargs.get("uid") or f"user_{uuid.uuid4().hex[:12]}"

        if email and email.lower() in self._users_by_email:
            # firebase_admin's error requires (message, cause, http_response);
            # the in-memory fallback has no HTTP response to attach.
            raise EmailAlreadyExistsError(
                f"Email {email} already exists", None, None)
        if phone and phone in self._users_by_phone:
            raise PhoneNumberAlreadyExistsError(
                f"Phone {phone} already exists", None, None)

        user = InMemoryAuthUser(
            uid=uid,
            email=email,
            phone_number=phone,
            display_name=kwargs.get("display_name"),
            email_verified=kwargs.get("email_verified", False),
            disabled=kwargs.get("disabled", False),
        )
        self._users_by_uid[uid] = user
        if email:
            self._users_by_email[email.lower()] = user
        if phone:
            self._users_by_phone[phone] = user
        self._persist()
        return user

    def get_user(self, uid: str) -> InMemoryAuthUser:
        if uid not in self._users_by_uid:
            raise UserNotFoundError(f"No user found with UID: {uid}")
        return self._users_by_uid[uid]

    def get_user_by_email(self, email: str) -> InMemoryAuthUser:
        key = email.lower()
        if key not in self._users_by_email:
            raise UserNotFoundError(f"No user found with email: {email}")
        return self._users_by_email[key]

    def get_user_by_phone_number(self, phone: str) -> InMemoryAuthUser:
        if phone not in self._users_by_phone:
            raise UserNotFoundError(f"No user found with phone: {phone}")
        return self._users_by_phone[phone]

    def update_user(self, uid: str, **kwargs) -> InMemoryAuthUser:
        user = self.get_user(uid)
        if "email_verified" in kwargs:
            user.email_verified = kwargs["email_verified"]
        if "disabled" in kwargs:
            user.disabled = kwargs["disabled"]
        if "display_name" in kwargs:
            user.display_name = kwargs["display_name"]
        self._persist()
        return user

    def generate_email_verification_link(self, email: str) -> str:
        return f"http://localhost:3000/verify?email={email}&token=demo_token"

    def verify_id_token(self, token: str) -> Dict[str, Any]:
        return {
            "uid": "parent_demo_eklavya",
            "email": "rajesh.sharma@eklavya.ai",
            "role": "parent",
        }



# ─── In-Memory Fallback Client (Offline / Demo Mode) ──────────────────────────

class InMemoryDocumentSnapshot:
    def __init__(
        self,
        doc_id: str,
        data: Optional[Dict[str, Any]],
        exists: bool = True,
        reference: Optional["InMemoryDocumentReference"] = None,
    ):
        self.id = doc_id
        self._data = copy.deepcopy(data) if data is not None else {}
        self.exists = exists
        self.reference = reference

    def to_dict(self) -> Optional[Dict[str, Any]]:
        return copy.deepcopy(self._data) if self.exists else None


class InMemoryDocumentReference:
    def __init__(self, client: "InMemoryFirestoreClient", path: str, doc_id: str):
        self._client = client
        self._path = path
        self.id = doc_id

    def get(self) -> InMemoryDocumentSnapshot:
        return self._client._get_doc(self._path, self.id)

    def set(self, data: Dict[str, Any], merge: bool = False) -> None:
        self._client._set_doc(self._path, self.id, data, merge=merge)

    def update(self, data: Dict[str, Any]) -> None:
        self._client._update_doc(self._path, self.id, data)

    def delete(self) -> None:
        self._client._delete_doc(self._path, self.id)

    def collection(self, name: str) -> "InMemoryCollectionReference":
        sub_path = f"{self._path}/{self.id}/{name}"
        return InMemoryCollectionReference(self._client, sub_path)


class InMemoryQuery:
    def __init__(
        self,
        client: "InMemoryFirestoreClient",
        path: str,
        filters: Optional[List[Any]] = None,
        limit_val: Optional[int] = None,
        order_by_fields: Optional[List[Any]] = None,
        offset_val: int = 0,
    ):
        self._client = client
        self._path = path
        self._filters = filters or []
        self._limit = limit_val
        self._order_by = order_by_fields or []
        self._offset = max(0, int(offset_val))

    def where(self, field: str, op: str, value: Any) -> "InMemoryQuery":
        new_filters = list(self._filters) + [(field, op, value)]
        return InMemoryQuery(
            self._client,
            self._path,
            new_filters,
            self._limit,
            self._order_by,
            self._offset,
        )

    def limit(self, count: int) -> "InMemoryQuery":
        return InMemoryQuery(
            self._client,
            self._path,
            self._filters,
            count,
            self._order_by,
            self._offset,
        )

    def offset(self, count: int) -> "InMemoryQuery":
        return InMemoryQuery(
            self._client,
            self._path,
            self._filters,
            self._limit,
            self._order_by,
            max(0, int(count)),
        )

    def order_by(self, field: str, direction: str = "ASCENDING") -> "InMemoryQuery":
        new_order = list(self._order_by) + [(field, direction)]
        return InMemoryQuery(
            self._client,
            self._path,
            self._filters,
            self._limit,
            new_order,
            self._offset,
        )

    def stream(self):
        return self._client._query_stream(
            self._path,
            self._filters,
            self._limit,
            self._order_by,
            self._offset,
        )

    def get(self):
        return list(self.stream())


class InMemoryCollectionReference(InMemoryQuery):
    def __init__(self, client: "InMemoryFirestoreClient", path: str):
        super().__init__(client, path)
        self.id = path.split("/")[-1]

    def document(self, doc_id: Optional[str] = None) -> InMemoryDocumentReference:
        if not doc_id:
            doc_id = uuid.uuid4().hex[:20]
        return InMemoryDocumentReference(self._client, self._path, doc_id)

    def add(self, data: Dict[str, Any]):
        doc_id = uuid.uuid4().hex[:20]
        doc_ref = self.document(doc_id)
        doc_ref.set(data)
        now_ts = datetime.now(timezone.utc)
        return (now_ts, doc_ref)


class InMemoryWriteBatch:
    def __init__(self, client: "InMemoryFirestoreClient"):
        self._client = client
        self._ops: List[Any] = []

    def set(self, doc_ref: InMemoryDocumentReference, data: Dict[str, Any], merge: bool = False) -> None:
        self._ops.append(("set", doc_ref, data, merge))

    def update(self, doc_ref: InMemoryDocumentReference, data: Dict[str, Any]) -> None:
        self._ops.append(("update", doc_ref, data))

    def delete(self, doc_ref: InMemoryDocumentReference) -> None:
        self._ops.append(("delete", doc_ref))

    def commit(self) -> None:
        for op in self._ops:
            if op[0] == "set":
                op[1].set(op[2], merge=op[3])
            elif op[0] == "update":
                op[1].update(op[2])
            elif op[0] == "delete":
                op[1].delete()
        self._ops.clear()


class InMemoryFirestoreClient:
    """Dict-backed in-memory Firestore client for zero-dependency local runs."""

    def __init__(self, snapshot: Optional[_SnapshotStore] = None):
        self._data: Dict[str, Dict[str, Dict[str, Any]]] = {}
        self._snapshot = snapshot
        if snapshot is not None:
            stored = snapshot.get_section("firestore")
            if isinstance(stored, dict) and stored:
                self._data = stored
                restored = sum(len(c) for c in stored.values() if isinstance(c, dict))
                logger.info(f"Restored {restored} Firestore docs from snapshot")

    def _persist(self) -> None:
        if self._snapshot is not None:
            self._snapshot.save_section("firestore", self._data)

    def collection(self, name: str) -> InMemoryCollectionReference:
        return InMemoryCollectionReference(self, name)

    def batch(self) -> InMemoryWriteBatch:
        return InMemoryWriteBatch(self)

    def _get_doc(self, col_path: str, doc_id: str) -> InMemoryDocumentSnapshot:
        ref = InMemoryDocumentReference(self, col_path, doc_id)
        col = self._data.get(col_path, {})
        if doc_id in col:
            return InMemoryDocumentSnapshot(doc_id, col[doc_id], exists=True, reference=ref)
        return InMemoryDocumentSnapshot(doc_id, None, exists=False, reference=ref)

    def _resolve_transforms(self, current_dict: Dict[str, Any], update_dict: Dict[str, Any]) -> Dict[str, Any]:
        resolved = copy.deepcopy(update_dict)
        for k, v in list(resolved.items()):
            if hasattr(v, "value") and type(v).__name__ in ("Increment", "_NumericValue"):
                curr = current_dict.get(k, 0)
                if not isinstance(curr, (int, float)):
                    curr = 0
                resolved[k] = curr + v.value
            elif type(v).__name__ == "Sentinel" or "SERVER_TIMESTAMP" in str(v):
                resolved[k] = datetime.now(timezone.utc).isoformat()
        return resolved

    def _set_doc(self, col_path: str, doc_id: str, data: Dict[str, Any], merge: bool = False) -> None:
        if col_path not in self._data:
            self._data[col_path] = {}
        curr = self._data[col_path].get(doc_id, {})
        processed = self._resolve_transforms(curr, data)
        if merge and doc_id in self._data[col_path]:
            self._data[col_path][doc_id].update(processed)
        else:
            self._data[col_path][doc_id] = processed
        self._persist()

    def _update_doc(self, col_path: str, doc_id: str, data: Dict[str, Any]) -> None:
        if col_path not in self._data or doc_id not in self._data[col_path]:
            raise KeyError(f"Document not found for update: {col_path}/{doc_id}")
        curr = self._data[col_path][doc_id]
        processed = self._resolve_transforms(curr, data)
        curr.update(processed)
        self._persist()

    def _delete_doc(self, col_path: str, doc_id: str) -> None:
        if col_path in self._data and doc_id in self._data[col_path]:
            del self._data[col_path][doc_id]
            self._persist()

    def _query_stream(
        self,
        col_path: str,
        filters: List[Any],
        limit_val: Optional[int],
        order_by: List[Any],
        offset_val: int = 0,
    ):
        col = self._data.get(col_path, {})
        results: List[InMemoryDocumentSnapshot] = []
        for doc_id, data in list(col.items()):
            matches = True
            for field, op, val in filters:
                curr_val: Any = data
                for part in str(field).split("."):
                    if isinstance(curr_val, dict):
                        curr_val = curr_val.get(part)
                    else:
                        curr_val = None
                        break
                if op == "==" and curr_val != val:
                    matches = False
                    break
                elif op == "!=" and curr_val == val:
                    matches = False
                    break
                elif op == ">" and (curr_val is None or curr_val <= val):
                    matches = False
                    break
                elif op == "<" and (curr_val is None or curr_val >= val):
                    matches = False
                    break
                elif op == ">=" and (curr_val is None or curr_val < val):
                    matches = False
                    break
                elif op == "<=" and (curr_val is None or curr_val > val):
                    matches = False
                    break
                elif op == "in" and (val is None or curr_val not in val):
                    matches = False
                    break
            if matches:
                ref = InMemoryDocumentReference(self, col_path, doc_id)
                results.append(InMemoryDocumentSnapshot(doc_id, data, exists=True, reference=ref))

        # Apply requested ordering before offset/limit so fallback query semantics
        # match Firestore while always placing missing values last.
        for field, direction in reversed(order_by):
            reverse = str(direction).upper() == "DESCENDING"
            non_null = [
                s for s in results if (s.to_dict() or {}).get(field) is not None
            ]
            nulls = [s for s in results if (s.to_dict() or {}).get(field) is None]
            non_null.sort(
                key=lambda s, f=field: str((s.to_dict() or {}).get(f)),
                reverse=reverse,
            )
            results = non_null + nulls

        if offset_val > 0:
            results = results[offset_val:]
        if limit_val is not None:
            results = results[:limit_val]
        return results


def _is_production_environment() -> bool:
    """True when ENVIRONMENT=production (fail-fast instead of silent fallback)."""
    return os.getenv("ENVIRONMENT", "development").strip().lower() == "production"


def initialize_firebase() -> None:
    """
    Initialize Firebase Admin SDK with service account credentials,
    falling back to InMemoryFirestoreClient and InMemoryAuthClient when credentials JSON is missing.

    Fallback policy:
    - development: log a loud warning and use the in-memory clients.
    - production: raise immediately — never run production on the fake
      in-memory storage, and never let the auth-bypass fallback activate.
    """
    global _firebase_initialized, _in_memory_client, _in_memory_auth_client

    if _firebase_initialized:
        logger.info("Firebase Admin SDK is already initialized")
        return

    service_account_path = os.getenv("FIREBASE_CREDENTIALS_PATH") or os.getenv("FIREBASE_SERVICE_ACCOUNT_PATH")

    if not service_account_path or not os.path.exists(service_account_path):
        message = (
            f"Firebase service account not found at: '{service_account_path}'. "
            "In-memory fallback Firestore and Auth clients are for local/demo execution only."
        )
        if _is_production_environment():
            raise RuntimeError(
                "Firebase is required in production but no usable service account was "
                f"found ({message})"
            )
        logger.warning(message + " Initializing in-memory fallback for local/demo execution.")
        _in_memory_client, _in_memory_auth_client = _build_in_memory_clients()
        _firebase_initialized = True
        return

    try:
        logger.info(f"Loading Firebase credentials from: {service_account_path}")
        cred = credentials.Certificate(service_account_path)
        firebase_admin.initialize_app(cred)
        _firebase_initialized = True
        logger.info("STORAGE BACKEND: Google Cloud Firestore (Firebase Admin SDK initialized successfully)")
    except Exception as e:
        if _is_production_environment():
            raise RuntimeError(
                f"Firebase initialization failed in production: {e}. "
                "Refusing to fall back to in-memory storage."
            ) from e
        logger.warning(f"Error during Firebase initialization: {e}. Falling back to in-memory Firestore and Auth.")
        _in_memory_client, _in_memory_auth_client = _build_in_memory_clients()
        _firebase_initialized = True


def get_firestore_client():
    """
    Get Firestore database client instance, returning in-memory client if offline.
    """
    global _firebase_initialized, _in_memory_client
    if not _firebase_initialized:
        initialize_firebase()

    if _in_memory_client is not None:
        return _in_memory_client

    return firestore.client()


def is_using_real_firestore() -> bool:
    """True only when talking to real Google Cloud Firestore (not the fallback)."""
    return _firebase_initialized and _in_memory_client is None


def get_auth_client():
    """
    Get Firebase Authentication client instance.
    
    This function returns the Firebase Auth module or InMemoryAuthClient that can be used for
    authentication operations such as verifying ID tokens, creating users,
    and managing user accounts.
    """
    global _firebase_initialized, _in_memory_auth_client
    if not _firebase_initialized:
        initialize_firebase()

    if _in_memory_auth_client is not None:
        return _in_memory_auth_client

    return auth


def is_firebase_initialized() -> bool:
    """
    Check if Firebase Admin SDK has been initialized.
    
    Returns:
        bool: True if Firebase is initialized, False otherwise
    """
    return _firebase_initialized


# Module-level initialization
# This ensures Firebase is initialized when the module is imported
try:
    logger.info("Attempting to initialize Firebase Admin SDK on module import...")
    initialize_firebase()
except ValueError as e:
    # Environment variable not set - this is expected in some cases
    logger.warning(f"Firebase initialization skipped: {e}")
    logger.warning("Firebase will be initialized on first use")
except FileNotFoundError as e:
    # Service account file not found - this is expected in some cases
    logger.warning(f"Firebase initialization skipped: {e}")
    logger.warning("Firebase will be initialized on first use")
except Exception as e:
    # Unexpected error - log it but don't crash the application
    logger.error(f"Failed to initialize Firebase on module import: {e}")
    logger.warning("Firebase will attempt to initialize on first use")
finally:
    if _in_memory_client is not None:
        logger.warning(
            "STORAGE BACKEND: in-memory Firestore fallback (JSON snapshot at "
            "local_data/in_memory_store.json) — NOT cloud Firestore."
        )
