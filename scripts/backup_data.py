#!/usr/bin/env python3
"""
GAP-037 — Checksummed backup of Firestore collections, uploaded media, and
static syllabus/content data. Never writes secret values into the manifest.

Usage:
  python3 scripts/backup_data.py --out artifacts/backups
  python3 scripts/backup_data.py --out artifacts/backups --source <firestore_client>
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import sys
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional

ROOT = Path(__file__).resolve().parent.parent
BACKEND = ROOT / "Backend"

SUBCOLLECTIONS = (
    ("schedules", "progress"),
    ("subscriptions", "history"),
)


def _encode(value: Any) -> Any:
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, dict):
        return {str(k): _encode(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_encode(v) for v in value]
    if hasattr(value, "value") and type(value).__name__ not in ("str", "int"):
        return _encode(value.value)
    return value


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _iter_collection_paths(db: Any, client_kind: str) -> List[str]:
    if client_kind == "memory":
        return sorted(k for k, v in getattr(db, "_data", {}).items() if isinstance(v, dict) and v)
    paths = [c.id for c in db.collections()]
    for parent_col, sub_col in SUBCOLLECTIONS:
        for doc in db.collection(parent_col).list_documents():
            paths.append(f"{parent_col}/{doc.id}/{sub_col}")
    return sorted(set(paths))


def _stream_collection(db: Any, col_path: str) -> Iterable[Any]:
    parts = col_path.split("/")
    ref = db.collection(parts[0])
    for i in range(1, len(parts), 2):
        ref = ref.document(parts[i]).collection(parts[i + 1])
    return ref.stream()


def redacted_config_summary(env: Optional[Dict[str, str]] = None) -> Dict[str, Any]:
    env = env or os.environ
    safe_keys = (
        "ENVIRONMENT", "REPOSITORY_BACKEND", "GEMINI_MODEL", "RELEASE_VERSION",
        "SEED_ON_STARTUP", "DEMO_SEEDING", "MOCK_PROVIDERS", "TESTING_MODE",
        "WEB_WORKERS", "MAX_UPLOAD_MB", "IDEMPOTENCY_RETENTION_HOURS",
    )
    summary = {k: env[k] for k in safe_keys if k in env}
    rzp = env.get("RAZORPAY_KEY_ID", "")
    summary["RAZORPAY_KEY_MODE"] = (
        "live" if rzp.startswith("rzp_live_") else "test" if rzp.startswith("rzp_test_") else "unconfigured"
    )
    return summary


def create_backup(
    out_dir: Path,
    db: Any,
    client_kind: str,
    upload_dirs: Iterable[Path] = (),
    static_dirs: Iterable[Path] = (),
    source_label: str = "isolated",
) -> Path:
    created = datetime.now(timezone.utc)
    backup_id = "eklavya_backup_" + created.strftime("%Y%m%dT%H%M%S%fZ")
    target = out_dir / backup_id
    if target.exists():
        raise FileExistsError(f"Backup target already exists: {target}")
    (target / "firestore").mkdir(parents=True)

    counts: Dict[str, int] = {}
    files: Dict[str, str] = {}

    for col_path in _iter_collection_paths(db, client_kind):
        safe_name = col_path.replace("/", "__") + ".jsonl"
        dest = target / "firestore" / safe_name
        count = 0
        with dest.open("w", encoding="utf-8") as fh:
            for snap in _stream_collection(db, col_path):
                if not getattr(snap, "exists", True):
                    continue
                fh.write(json.dumps({"id": snap.id, "data": _encode(snap.to_dict() or {})}, ensure_ascii=False) + "\n")
                count += 1
        counts[col_path] = count
        if count:
            files[f"firestore/{safe_name}"] = _sha256(dest)

    for label, dirs in (("uploads", upload_dirs), ("static", static_dirs)):
        for src in dirs:
            src = Path(src)
            if not src.is_dir():
                continue
            for item in sorted(src.rglob("*")):
                if item.is_file():
                    rel = item.relative_to(src)
                    dest = target / label / rel
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(item, dest)
                    files[f"{label}/{rel.as_posix()}"] = _sha256(dest)

    manifest = {
        "backup_id": backup_id,
        "created_at": created.isoformat(),
        "source": source_label,
        "client_kind": client_kind,
        "collection_counts": counts,
        "total_documents": sum(counts.values()),
        "sha256": files,
        "config_summary": redacted_config_summary(),
    }
    (target / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return target


def main() -> int:
    parser = argparse.ArgumentParser(description="Create a checksummed eKlAVYA backup.")
    parser.add_argument("--out", type=Path, default=ROOT / "artifacts" / "backups")
    parser.add_argument("--source-label", default=None)
    parser.add_argument("--snapshot-dir", type=Path, help="Explicit IN_MEMORY_SNAPSHOT_DIR for local fallback backups")
    parser.add_argument("--allow-memory", action="store_true", help="Confirm backing up a local in-memory snapshot")
    args = parser.parse_args()

    if args.snapshot_dir:
        os.environ["IN_MEMORY_SNAPSHOT_DIR"] = str(args.snapshot_dir.resolve())
        os.environ["IN_MEMORY_PERSIST"] = "true"

    sys.path.insert(0, str(BACKEND))
    from utils.firebase_config import get_firestore_client, is_using_real_firestore

    if is_using_real_firestore():
        kind = "cloud_firestore"
        resolved_source = f"cloud_firestore:{os.getenv('FIREBASE_PROJECT_ID') or 'service-account'}"
    else:
        snap_dir = Path(
            os.getenv("IN_MEMORY_SNAPSHOT_DIR")
            or str(BACKEND / "local_data")
        ).resolve()
        if not args.allow_memory:
            print(
                f"Refusing memory-fallback backup without --allow-memory (resolved snapshot: {snap_dir / 'in_memory_store.json'}). "
                "Pass --snapshot-dir to target a specific server snapshot.",
                file=sys.stderr,
            )
            return 2
        kind = "memory"
        resolved_source = f"memory_snapshot:{snap_dir / 'in_memory_store.json'}"

    db = get_firestore_client()
    uploads = [p for p in (os.getenv("LOCAL_UPLOAD_DIR"), os.getenv("LOCAL_MEDIA_DIR")) if p]
    target = create_backup(
        args.out,
        db,
        kind,
        upload_dirs=[Path(p) for p in uploads],
        static_dirs=[BACKEND / "data"],
        source_label=args.source_label or resolved_source,
    )
    manifest = json.loads((target / "manifest.json").read_text())
    print(f"Backup source: {manifest['source']}")
    print(f"Backup written: {target} ({manifest['total_documents']} documents)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
