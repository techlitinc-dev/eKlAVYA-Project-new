#!/usr/bin/env python3
"""
GAP-037 — Verify and restore a backup into an isolated in-memory project,
reconcile document counts and parent/student/attempt relationships, and record
recovery time. Never writes to a live cloud project.

Usage:
  python3 scripts/restore_drill.py --backup artifacts/backups/eklavya_backup_<ts>
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List

ROOT = Path(__file__).resolve().parent.parent
BACKEND = ROOT / "Backend"


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_restore_drill(backup_dir: Path, report_path: Path | None = None) -> Dict[str, Any]:
    started = time.perf_counter()
    started_at = datetime.now(timezone.utc)
    backup_dir = Path(backup_dir)
    manifest = json.loads((backup_dir / "manifest.json").read_text(encoding="utf-8"))

    errors: List[str] = []
    for rel, expected in manifest.get("sha256", {}).items():
        file_path = backup_dir / rel
        if not file_path.is_file():
            errors.append(f"missing file: {rel}")
        elif _sha256(file_path) != expected:
            errors.append(f"checksum mismatch: {rel}")
    if errors:
        raise ValueError("Backup integrity check failed: " + "; ".join(errors))

    sys.path.insert(0, str(BACKEND))
    from utils.firebase_config import InMemoryFirestoreClient

    isolated = InMemoryFirestoreClient(snapshot=None)
    restored_counts: Dict[str, int] = {}
    for rel in sorted(manifest.get("sha256", {})):
        if not rel.startswith("firestore/") or not rel.endswith(".jsonl"):
            continue
        col_path = rel[len("firestore/"):-len(".jsonl")].replace("__", "/")
        count = 0
        with (backup_dir / rel).open(encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                rec = json.loads(line)
                parts = col_path.split("/")
                ref = isolated.collection(parts[0])
                for i in range(1, len(parts), 2):
                    ref = ref.document(parts[i]).collection(parts[i + 1])
                ref.document(rec["id"]).set(rec["data"])
                count += 1
        restored_counts[col_path] = count

    expected_counts = manifest.get("collection_counts", {})
    for col, expected in expected_counts.items():
        actual = restored_counts.get(col, 0)
        if actual != expected:
            errors.append(f"count mismatch {col}: expected {expected}, restored {actual}")

    orphan_children = [
        doc.id
        for doc in isolated.collection("children").stream()
        if doc.to_dict().get("parent_id")
        and not isolated.collection("parents").document(doc.to_dict()["parent_id"]).get().exists
    ]
    if orphan_children:
        errors.append(f"orphan children missing parent: {orphan_children[:5]}")

    orphan_analytics = [
        doc.id
        for doc in isolated.collection("analytics_reports").stream()
        if doc.to_dict().get("student_id")
        and not isolated.collection("children").document(doc.to_dict()["student_id"]).get().exists
    ]
    if orphan_analytics:
        errors.append(f"orphan analytics missing student: {orphan_analytics[:5]}")

    with tempfile.TemporaryDirectory(prefix="eklavya_restore_") as tmp:
        tmp_path = Path(tmp)
        restored_files = 0
        for rel in manifest.get("sha256", {}):
            if rel.startswith(("uploads/", "static/")):
                dest = tmp_path / rel
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(backup_dir / rel, dest)
                restored_files += 1

    rto_seconds = round(time.perf_counter() - started, 3)
    report = {
        "drill": "isolated-in-memory",
        "backup_id": manifest.get("backup_id"),
        "recovery_point_utc": manifest.get("created_at"),
        "drill_started_utc": started_at.isoformat(),
        "drill_completed_utc": datetime.now(timezone.utc).isoformat(),
        "rto_seconds": rto_seconds,
        "expected_documents": manifest.get("total_documents", 0),
        "restored_documents": sum(restored_counts.values()),
        "collection_counts": restored_counts,
        "status": "PASS" if not errors else "FAIL",
        "errors": errors,
    }
    if report_path:
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    if errors:
        raise ValueError("Restore reconciliation failed: " + "; ".join(errors))
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Run an isolated backup restore drill.")
    parser.add_argument("--backup", type=Path, required=True)
    parser.add_argument("--report", type=Path, default=ROOT / "artifacts" / "qa" / "restore_drill_report.json")
    args = parser.parse_args()
    report = run_restore_drill(args.backup, args.report)
    print(
        f"Restore drill {report['status']}: {report['restored_documents']} docs "
        f"reconciled in {report['rto_seconds']}s (RPO {report['recovery_point_utc']})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
