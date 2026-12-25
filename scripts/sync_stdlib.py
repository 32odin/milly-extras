"""Synchronize and validate the shared Lua helper block in plugin sources."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

import common

STDLIB_FILE = common.ROOT / "scripts" / "stdlib.lua"
BEGIN = "-- BEGIN SHARED STDLIB"
END = "-- END SHARED STDLIB"
BEGIN_LINE = (
    f"{BEGIN} (generated from scripts/stdlib.lua by scripts/sync_stdlib.py; "
    "do not edit)"
)
SHARED_HELPERS = (
    "utf8_chars",
    "utf8_len",
    "trim",
    "clamp",
    "est_width",
    "fit_text",
    "fit_text_width",
    "split_lines",
    "add_text",
    "add_rect",
)
_HELPER_RE = re.compile(
    r"(?m)^local function ("
    + "|".join(re.escape(name) for name in SHARED_HELPERS)
    + r")\b"
)


def stdlib_block() -> str:
    body = STDLIB_FILE.read_text(encoding="utf-8").replace("\r\n", "\n").strip("\n")
    return f"{BEGIN_LINE}\n{body}\n{END}\n"


def _marker_range(lines: list[str]) -> tuple[int, int] | None:
    start: int | None = None
    end: int | None = None
    for index, line in enumerate(lines):
        if start is None and line.startswith(BEGIN):
            start = index
        elif start is not None and line.strip() == END:
            end = index
            break
    if start is None or end is None:
        return None
    return start, end


def has_block(text: str) -> bool:
    return _marker_range(text.replace("\r\n", "\n").splitlines(keepends=True)) is not None


def replace_block(text: str, block: str | None = None) -> str:
    normalized = text.replace("\r\n", "\n")
    lines = normalized.splitlines(keepends=True)
    found = _marker_range(lines)
    if found is None:
        raise ValueError("missing shared stdlib markers")
    start, end = found
    replacement = (block or stdlib_block()).splitlines(keepends=True)
    return "".join(lines[:start] + replacement + lines[end + 1 :])


def strip_block(text: str) -> str:
    normalized = text.replace("\r\n", "\n")
    lines = normalized.splitlines(keepends=True)
    found = _marker_range(lines)
    if found is None:
        return normalized
    start, end = found
    return "".join(lines[:start] + lines[end + 1 :])


def check_text(text: str) -> list[str]:
    errors: list[str] = []
    normalized = text.replace("\r\n", "\n")
    if has_block(normalized):
        expected = stdlib_block()
        lines = normalized.splitlines(keepends=True)
        start, end = _marker_range(lines) or (0, -1)
        actual = "".join(lines[start : end + 1])
        if actual != expected:
            errors.append(
                "shared stdlib block is stale; run `python3 scripts/sync_stdlib.py`"
            )
    body = strip_block(normalized)
    for match in _HELPER_RE.finditer(body):
        errors.append(
            f"local helper `{match.group(1)}` duplicates scripts/stdlib.lua; "
            "use the generated shared stdlib block"
        )
    return errors


def sync_file(path: Path) -> bool:
    text = path.read_text(encoding="utf-8")
    if not has_block(text):
        return False
    updated = replace_block(text)
    if updated == text.replace("\r\n", "\n"):
        return False
    path.write_text(updated, encoding="utf-8", newline="\n")
    return True


def sync_all() -> list[Path]:
    changed: list[Path] = []
    for folder in sorted(common.PLUGINS_DIR.iterdir()):
        main = folder / "main.lua"
        if folder.is_dir() and main.is_file() and sync_file(main):
            changed.append(main)
    return changed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="only report files whose shared stdlib block is stale",
    )
    args = parser.parse_args(argv)
    if args.check:
        problems: list[tuple[Path, list[str]]] = []
        for folder in sorted(common.PLUGINS_DIR.iterdir()):
            main = folder / "main.lua"
            if not (folder.is_dir() and main.is_file()):
                continue
            errors = check_text(main.read_text(encoding="utf-8"))
            if errors:
                problems.append((main, errors))
        if problems:
            for path, errors in problems:
                for message in errors:
                    print(f"{path}: {message}", file=sys.stderr)
            return 1
        print("shared stdlib is up to date")
        return 0
    changed = sync_all()
    if changed:
        for path in changed:
            print(f"updated: {path}")
    else:
        print("shared stdlib is up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
