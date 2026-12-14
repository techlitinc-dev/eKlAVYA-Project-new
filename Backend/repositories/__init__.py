"""
Repository Backend Selection

``REPOSITORY_BACKEND=memory|firestore`` chooses the persistence backend for
eKlAVYA entities:

- ``memory``  — InMemoryRepository (tests, local development). Default.
- ``firestore`` — FirestoreRepository backed by Google Cloud Firestore
  (production), or by the in-memory fallback client when Firebase is not
  configured.

The active backend is logged once at startup by main.py.

Author: eKlAVYA Backend
Version: 1.0.0
"""

import logging
from typing import Union

from core.config import Settings
from repositories.base import Repository
from repositories.memory import InMemoryRepository

logger = logging.getLogger(__name__)


def create_repository(settings: Settings) -> Repository:
    """Build the configured repository implementation."""
    backend = (settings.repository_backend or "memory").strip().lower()
    if backend == "firestore":
        from repositories.firestore import FirestoreRepository

        logger.info("eKlAVYA repository backend: firestore (Google Cloud Firestore)")
        return FirestoreRepository()
    if backend != "memory":
        raise ValueError(
            f"Unknown REPOSITORY_BACKEND '{backend}'. Use 'memory' or 'firestore'."
        )
    logger.info("eKlAVYA repository backend: memory (in-process, development only)")
    return InMemoryRepository()
