"""
Firestore Repository

Production persistence for eKlAVYA entities backed by Google Cloud
Firestore. One Firestore collection per entity ``__collection__`` mapping,
with the entity id as the document id.

Serialization: entities are dumped with ``model_dump(mode="json")`` so
datetimes become ISO-8601 strings, enums their values, and nested Pydantic
models plain dicts. On read, Pydantic re-coerces those values back into the
entity types, so round-trips preserve types.

The repository talks to the shared Firestore client from
``utils.firebase_config`` (real cloud Firestore when initialized, otherwise
the in-memory fallback used in tests and local development). A client can
also be injected explicitly, which the test-suite uses to run entirely
offline against the in-memory Firestore client.

Selection happens through ``REPOSITORY_BACKEND=memory|firestore`` via
``create_repository`` (see repositories/__init__.py).

Author: eKlAVYA Backend
Version: 1.0.0
"""

import logging
import threading
from datetime import datetime
from enum import Enum
from typing import Any, Dict, List, Optional, Type, TypeVar

from models.common import Entity
from repositories.base import Repository

logger = logging.getLogger(__name__)

E = TypeVar("E", bound=Entity)


def _to_native(value: Any) -> Any:
    """Convert values into Firestore-native types (recursive)."""
    if isinstance(value, Enum):
        return value.value
    if isinstance(value, datetime):
        return value.isoformat()
    if isinstance(value, dict):
        return {k: _to_native(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_to_native(v) for v in value]
    return value


class FirestoreRepository(Repository):
    """
    Firestore-backed entity storage.

    Attributes:
        _db: Firestore client (real or in-memory fallback). Resolved lazily
             from utils.firebase_config unless injected.
    """

    def __init__(self, client: Optional[Any] = None) -> None:
        self._lock = threading.RLock()
        self._db = client

    def _client(self) -> Any:
        if self._db is None:
            from utils.firebase_config import get_firestore_client

            self._db = get_firestore_client()
        return self._db

    def put(self, entity: Entity) -> Entity:
        data = entity.model_dump(mode="json")
        data = _to_native(data)
        with self._lock:
            self._client().collection(entity.__collection__).document(entity.id).set(data)
        return entity

    def get(self, entity_cls: Type[E], record_id: str) -> Optional[E]:
        with self._lock:
            snap = self._client().collection(entity_cls.__collection__).document(record_id).get()
        if not snap.exists:
            return None
        return entity_cls(**(snap.to_dict() or {}))

    def delete(self, entity_cls: Type[E], record_id: str) -> bool:
        with self._lock:
            ref = self._client().collection(entity_cls.__collection__).document(record_id)
            snap = ref.get()
            if not snap.exists:
                return False
            ref.delete()
            return True

    def all(self, entity_cls: Type[E]) -> List[E]:
        with self._lock:
            snaps = list(self._client().collection(entity_cls.__collection__).stream())
        return [entity_cls(**(s.to_dict() or {})) for s in snaps if s.exists]

    def find(self, entity_cls: Type[E], **fields: Any) -> List[E]:
        query = self._client().collection(entity_cls.__collection__)
        for key, value in fields.items():
            query = query.where(key, "==", _to_native(value))
        with self._lock:
            snaps = list(query.stream())
        return [entity_cls(**(s.to_dict() or {})) for s in snaps if s.exists]

    def reset(self) -> None:
        """Remove all stored state (tests/local use only).

        Guarded: refuses to wipe a real cloud Firestore database. Only the
        in-memory fallback client can be reset.
        """
        with self._lock:
            db = self._client()
            if type(db).__name__ != "InMemoryFirestoreClient":
                raise RuntimeError(
                    "FirestoreRepository.reset() is only allowed on the "
                    "in-memory fallback client, never on cloud Firestore."
                )
            db._data.clear()
            db._persist()
