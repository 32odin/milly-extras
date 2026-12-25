"""Shared constants and helpers for the milly-extras tooling."""

from __future__ import annotations

import re
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS_DIR = ROOT / "plugins"
THEMES_DIR = ROOT / "themes"
PRESETS_DIR = ROOT / "presets"
CATALOG_FILE = ROOT / "catalog.json"

# Must match aquilum_api::API_VERSION in Milly. Bump together with Milly.
MAX_API_VERSION = 15

# Reserved by Milly built-ins (aquilum-app/plugin-system/src/lib.rs).
BUILTIN_PLUGIN_IDS = frozenset(
    {
        "milly.core",
        "milly.daily-notes",
        "milly.hello",
        "milly.mermaid",
        "milly.math",
        "milly.bases",
        "milly.dataview",
        "milly.speech",
        "milly.books",
        "milly.canvas",
        "milly.vim",
        "milly.git",
    }
)

# Reserved by Milly built-in themes (aquilum-app/theme/src/lib.rs).
BUILTIN_THEME_NAMES = frozenset({"light", "dark", "night", "paper", "dusk", "system"})

# Mirror `milly_api::Permissions` (including the dangerous `git` permission
# from API v14, ADR-0065) so the validator never rejects a manifest the host
# accepts.
PERMISSION_KEYS = frozenset(
    {"vault_read", "vault_write", "network", "filesystem", "microphone", "git"}
)

THEME_COLORS = (
    "bg_canvas",
    "bg_surface",
    "bg_surface_hover",
    "bg_surface_active",
    "editor_bg",
    "editor_text",
    "text_primary",
    "text_secondary",
    "text_link",
    "border_default",
    "border_subtle",
    "bg_accent",
    "icon_primary",
    "highlight_default",
    "highlight_red",
    "highlight_orange",
    "highlight_yellow",
    "highlight_blue",
    "highlight_green",
    "highlight_purple",
)

CONTRAST_PAIRS = (
    ("text_primary", "bg_canvas", 4.5),
    ("editor_text", "editor_bg", 4.5),
    ("text_secondary", "bg_canvas", 3.0),
    ("text_link", "bg_canvas", 3.0),
)

SEMVER_RE = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$")
SLUG_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")

RESERVED_FILE_STEMS = {"CON", "PRN", "AUX", "NUL"}


def load_toml(path: Path) -> dict:
    with path.open("rb") as handle:
        return tomllib.load(handle)


def safe_slug(value: str) -> bool:
    """A single folder/URL/asset-safe name: no separators, no leading dot."""
    return bool(SLUG_RE.match(value)) and value not in {".", ".."}


def safe_id(plugin_id: str) -> bool:
    return safe_slug(plugin_id) and not plugin_id.startswith(".")


def zip_path_problem(name: str) -> str | None:
    """Mirror Milly's .millypack path validation."""
    if not name:
        return "empty path"
    if name.startswith("/"):
        return "absolute path"
    if "\\" in name:
        return "backslashes are not allowed"
    if "\0" in name:
        return "NUL byte in path"
    for part in name.split("/"):
        if not part:
            return "empty path component"
        if part in {".", ".."}:
            return f"unsafe path component: {part}"
        if ":" in part:
            return f"unsafe character in path component: {part}"
        if part.endswith(".") or part.endswith(" "):
            return f"unsafe trailing character in path component: {part}"
        stem = part.split(".", 1)[0].upper()
        reserved = stem in RESERVED_FILE_STEMS or (
            len(stem) == 4
            and (stem.startswith("COM") or stem.startswith("LPT"))
            and stem[3].isdigit()
            and stem[3] != "0"
        )
        if reserved:
            return f"reserved file name: {part}"
    return None


def parse_hex(value: str) -> tuple[int, int, int] | None:
    if not HEX_RE.match(value):
        return None
    return int(value[1:3], 16), int(value[3:5], 16), int(value[5:7], 16)


def luminance(rgb: tuple[int, int, int]) -> float:
    channels = []
    for value in rgb:
        channel = value / 255.0
        channels.append(
            channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4
        )
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


def contrast_ratio(foreground: str, background: str) -> float:
    fg = parse_hex(foreground)
    bg = parse_hex(background)
    if fg is None or bg is None:
        raise ValueError("invalid hex color")
    a = luminance(fg)
    b = luminance(bg)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
