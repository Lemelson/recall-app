#!/usr/bin/env python3
"""Reject credential-like material without echoing the matched secret."""

from __future__ import annotations

import argparse
import base64
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable


@dataclass(frozen=True, order=True)
class Finding:
    path: str
    detector: str


PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    (
        "provider API key",
        re.compile(r"\bsk-(?:or-v1-|proj-|svcacct-)?[A-Za-z0-9_-]{20,}\b"),
    ),
    (
        "Supabase server secret",
        re.compile(r"\bsb_secret_[A-Za-z0-9_-]{20,}\b"),
    ),
    (
        "GitHub token",
        re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,})\b"),
    ),
    (
        "Slack token",
        re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{20,}\b"),
    ),
    (
        "Stripe secret key",
        re.compile(r"\bsk_(?:live|test)_[A-Za-z0-9]{20,}\b"),
    ),
    (
        "database URL with embedded password",
        re.compile(
            r"\bpostgres(?:ql)?://[^:/\s<>]+:[^@/\s<>{}$()]{8,}@[^/\s<>]+",
            re.IGNORECASE,
        ),
    ),
    (
        "private key material",
        re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"),
    ),
)

SERVER_ASSIGNMENT = re.compile(
    r"\b(?:SUPABASE_SERVICE_ROLE_KEY|SUPABASE_DB_PASSWORD|POSTGRES_PASSWORD|"
    r"DATABASE_PASSWORD|JWT_SECRET)\s*[:=]\s*[\"']?"
    r"(?P<value>[A-Za-z0-9_./+=-]{16,})",
    re.IGNORECASE,
)

JWT = re.compile(
    r"\beyJ[A-Za-z0-9_-]{8,}\.(?P<payload>[A-Za-z0-9_-]{8,})\."
    r"[A-Za-z0-9_-]{8,}\b"
)

PLACEHOLDER_MARKERS = (
    "changeme",
    "example",
    "placeholder",
    "replace",
    "your-",
    "your_",
)

IGNORED_DIRECTORY_NAMES = {".git", "__pycache__"}


def decode_jwt_payload(encoded: str) -> dict[str, object] | None:
    try:
        padded = encoded + ("=" * (-len(encoded) % 4))
        value = json.loads(base64.urlsafe_b64decode(padded))
    except (ValueError, json.JSONDecodeError):
        return None
    return value if isinstance(value, dict) else None


def scan_text(path: str, text: str) -> set[Finding]:
    findings: set[Finding] = set()

    for detector, pattern in PATTERNS:
        if pattern.search(text):
            findings.add(Finding(path, detector))

    for match in SERVER_ASSIGNMENT.finditer(text):
        value = match.group("value").lower()
        if not any(marker in value for marker in PLACEHOLDER_MARKERS):
            findings.add(Finding(path, "server-only credential assignment"))

    for match in JWT.finditer(text):
        payload = decode_jwt_payload(match.group("payload"))
        if payload and payload.get("role") == "service_role":
            findings.add(Finding(path, "Supabase service-role JWT"))

    return findings


def tracked_files() -> list[Path]:
    try:
        root = Path(
            subprocess.check_output(
                ["git", "rev-parse", "--show-toplevel"],
                text=True,
            ).strip()
        )
        raw = subprocess.check_output(["git", "ls-files", "-z"])
    except subprocess.CalledProcessError as error:
        raise RuntimeError("tracked mode must run inside a Git repository") from error

    return [root / item.decode() for item in raw.split(b"\0") if item]


def files_under(target: Path) -> Iterable[Path]:
    if target.is_file():
        yield target
        return
    if target.is_dir():
        yield from (
            candidate
            for candidate in target.rglob("*")
            if candidate.is_file()
            and not any(part in IGNORED_DIRECTORY_NAMES for part in candidate.parts)
        )
        return
    raise RuntimeError(f"scan target does not exist: {target}")


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(Path.cwd()))
    except ValueError:
        return str(path)


def scan_files(paths: Iterable[Path]) -> set[Finding]:
    findings: set[Finding] = set()
    for path in paths:
        try:
            contents = path.read_bytes().decode("utf-8", errors="replace")
        except OSError as error:
            raise RuntimeError(f"could not read scan target: {path}") from error
        findings.update(scan_text(display_path(path), contents))
    return findings


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Scan tracked files or explicit paths for credential-like material."
    )
    parser.add_argument(
        "targets",
        nargs="+",
        help='Use "tracked" or provide one or more files/directories.',
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.targets == ["tracked"]:
        paths = tracked_files()
    elif "tracked" in args.targets:
        raise RuntimeError('"tracked" cannot be combined with explicit paths')
    else:
        paths = [
            candidate
            for target in args.targets
            for candidate in files_under(Path(target))
        ]

    findings = sorted(scan_files(paths))
    if not findings:
        print(f"Secret scan passed ({len(paths)} files).")
        return 0

    print("Secret scan failed; matched values are intentionally hidden.")
    for finding in findings:
        print(f"- {finding.path}: {finding.detector}")
    return 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except RuntimeError as error:
        print(f"Secret scan error: {error}", file=sys.stderr)
        sys.exit(2)
