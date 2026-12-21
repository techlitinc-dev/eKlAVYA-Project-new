#!/usr/bin/env python3
"""
Secure Local SuperAdmin Credential Provisioner (Non-Production Only).

Prompts locally using either:
  - Terminal mode (default): standard `input()` for email + `getpass.getpass()`
    (non-echoed) for password + confirmation.
  - GUI mode (`--gui`): masked `zenity` dialogs on desktop without terminal echo.

Security guarantees:
  - Never accepts passwords via CLI flags or environment logs.
  - Never prints, logs, or echoes the plaintext password or bcrypt hash.
  - Refuses to modify `ENVIRONMENT=production` or `ENVIRONMENT=staging`.
  - Removes any legacy `SUPERADMIN_PASSWORD` / `SUPERADMIN_ALLOWED_EMAILS` keys
    so only one SuperAdmin identity exists and no plaintext credential remains.
  - Writes `SUPERADMIN_EMAIL` and `SUPERADMIN_PASSWORD_HASH` (bcrypt cost 12)
    single-quoted into `Backend/.env`.
"""

from __future__ import annotations

import argparse
import getpass
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

import bcrypt

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_ENV_FILE = ROOT / "Backend" / ".env"
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
MIN_PASSWORD_LEN = 8


def _read_env_setting(lines: list[str], key: str) -> str:
    prefix = f"{key}="
    value = ""
    for line in lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if stripped.startswith(prefix):
            raw = stripped[len(prefix) :].strip()
            if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in ("'", '"'):
                raw = raw[1:-1]
            value = raw
    return value


def _prompt_terminal() -> tuple[str, str]:
    email = input("New SuperAdmin email address: ").strip().lower()
    if not EMAIL_RE.match(email):
        raise ValueError("Invalid email address format.")

    pw1 = getpass.getpass(f"New SuperAdmin password (min {MIN_PASSWORD_LEN} chars, hidden): ")
    if len(pw1) < MIN_PASSWORD_LEN:
        raise ValueError(f"Password must be at least {MIN_PASSWORD_LEN} characters long.")

    pw2 = getpass.getpass("Confirm new SuperAdmin password (hidden): ")
    if pw1 != pw2:
        raise ValueError("Passwords did not match.")
    del pw2
    return email, pw1


def _gui_error(msg: str) -> None:
    subprocess.run(
        ["zenity", "--error", "--title=SuperAdmin Setup", f"--text={msg}", "--width=360"],
        capture_output=True,
        check=False,
    )


def _prompt_gui() -> tuple[str, str]:
    if not shutil.which("zenity"):
        raise RuntimeError("zenity is not installed; run without --gui in a local terminal.")

    while True:
        email_proc = subprocess.run(
            [
                "zenity",
                "--entry",
                "--title=eKlAVYA SuperAdmin Setup",
                "--text=Enter your new SuperAdmin email address:",
                "--width=420",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if email_proc.returncode != 0:
            raise RuntimeError("Setup cancelled.")
        email = email_proc.stdout.strip().lower()
        if not EMAIL_RE.match(email):
            _gui_error("Please enter a valid email address.")
            continue
        break

    while True:
        pw1_proc = subprocess.run(
            [
                "zenity",
                "--password",
                f"--title=SuperAdmin Password (min {MIN_PASSWORD_LEN} chars)",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if pw1_proc.returncode != 0:
            raise RuntimeError("Setup cancelled.")
        pw1 = pw1_proc.stdout.rstrip("\r\n")
        if len(pw1) < MIN_PASSWORD_LEN:
            _gui_error(f"Password must be at least {MIN_PASSWORD_LEN} characters long.")
            continue

        pw2_proc = subprocess.run(
            [
                "zenity",
                "--password",
                "--title=Confirm SuperAdmin Password",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if pw2_proc.returncode != 0:
            raise RuntimeError("Setup cancelled.")
        pw2 = pw2_proc.stdout.rstrip("\r\n")
        if pw1 != pw2:
            _gui_error("Passwords did not match. Please try again.")
            continue
        del pw2
        return email, pw1


def update_env_credentials(env_path: Path, email: str, password: str) -> None:
    if not env_path.is_file():
        raise FileNotFoundError(f"Environment file not found: {env_path}")

    raw_text = env_path.read_text(encoding="utf-8")
    lines = raw_text.splitlines()
    current_env = (_read_env_setting(lines, "ENVIRONMENT") or "development").strip().lower()
    if current_env in ("production", "staging"):
        raise PermissionError(
            f"Refusing to modify credentials when ENVIRONMENT={current_env}."
        )

    pw_bytes = password.encode("utf-8")
    hashed = bcrypt.hashpw(pw_bytes, bcrypt.gensalt(rounds=12)).decode("utf-8")
    if not bcrypt.checkpw(pw_bytes, hashed.encode("utf-8")):
        raise RuntimeError("Post-hash verification failed.")

    managed_prefixes = (
        "SUPERADMIN_EMAIL=",
        "SUPERADMIN_PASSWORD=",
        "SUPERADMIN_PASSWORD_HASH=",
        "SUPERADMIN_ALLOWED_EMAILS=",
    )
    filtered = [
        line for line in lines if not line.strip().startswith(managed_prefixes)
    ]
    while filtered and filtered[-1] == "":
        filtered.pop()

    filtered.extend(
        [
            "",
            "# Configured SuperAdmin Governance Credentials (development only)",
            f"SUPERADMIN_EMAIL={email}",
            f"SUPERADMIN_PASSWORD_HASH='{hashed}'",
        ]
    )

    tmp_path = env_path.with_suffix(".env.tmp")
    tmp_path.write_text("\n".join(filtered) + "\n", encoding="utf-8")
    os.chmod(tmp_path, 0o600)
    os.replace(tmp_path, env_path)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Configure non-production SuperAdmin credentials in Backend/.env securely."
    )
    parser.add_argument(
        "--gui",
        action="store_true",
        help="Use masked zenity desktop dialogs instead of terminal getpass prompts.",
    )
    parser.add_argument(
        "--env-file",
        type=Path,
        default=DEFAULT_ENV_FILE,
        help=argparse.SUPPRESS,
    )
    args = parser.parse_args()

    try:
        email, password = _prompt_gui() if args.gui else _prompt_terminal()
        update_env_credentials(args.env_file, email, password)
        del password
        print(
            f"Success: configured SUPERADMIN_EMAIL={email} and bcrypt (cost=12) "
            f"SUPERADMIN_PASSWORD_HASH in {args.env_file.relative_to(ROOT)}."
        )
        print("Next: restart the backend (./run.sh) so Backend/.env is reloaded.")
        return 0
    except Exception as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
