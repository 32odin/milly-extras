#!/usr/bin/env python3
"""Validate the milly-extras repository content."""

from __future__ import annotations

import sys
from pathlib import Path

import common
import catalog as catalog_tool
import sync_stdlib
from common import (
    BUILTIN_PLUGIN_IDS,
    BUILTIN_THEME_NAMES,
    CONTRAST_PAIRS,
    MAX_API_VERSION,
    PERMISSION_KEYS,
    SEMVER_RE,
    THEME_COLORS,
    contrast_ratio,
    load_toml,
    parse_hex,
    safe_id,
    safe_slug,
    zip_path_problem,
)

MAX_ASSET_BYTES = 64 * 1024 * 1024
MAX_ASSET_FILES = 4096
REQUIRED_PREVIEW_BYTES = 1000
MAX_PREVIEW_BYTES = 2 * 1024 * 1024
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def validate_manifest(manifest: dict, folder_id: str) -> list[str]:
    errors: list[str] = []

    def require_string(key: str) -> str | None:
        value = manifest.get(key)
        if not isinstance(value, str) or not value.strip():
            errors.append(f"manifest.toml: `{key}` must be a non-empty string")
            return None
        return value

    plugin_id = require_string("id")
    require_string("name")
    version = require_string("version")
    entry = require_string("entry")

    if plugin_id is not None:
        if not safe_id(plugin_id):
            errors.append(f"manifest.toml: unsafe plugin id `{plugin_id}`")
        if plugin_id != folder_id:
            errors.append(
                f"manifest.toml: id `{plugin_id}` does not match folder `{folder_id}`"
            )
        if plugin_id in BUILTIN_PLUGIN_IDS or plugin_id.startswith("milly."):
            errors.append(
                f"manifest.toml: id `{plugin_id}` is reserved by a built-in plugin"
            )

    if version is not None and not SEMVER_RE.match(version):
        errors.append(f"manifest.toml: version `{version}` is not semver (x.y.z)")

    api_version = manifest.get("api_version")
    if not isinstance(api_version, int) or isinstance(api_version, bool):
        errors.append("manifest.toml: `api_version` must be an integer")
    elif api_version < 1 or api_version > MAX_API_VERSION:
        errors.append(
            f"manifest.toml: api_version {api_version} is outside 1..={MAX_API_VERSION}"
        )

    if entry is not None and entry != "main.lua":
        errors.append("manifest.toml: `entry` must be `main.lua` for .millypack v2")

    permissions = manifest.get("permissions")
    if permissions is not None:
        if not isinstance(permissions, dict):
            errors.append("manifest.toml: `permissions` must be a table")
        else:
            for key, value in permissions.items():
                if key not in PERMISSION_KEYS:
                    errors.append(f"manifest.toml: unknown permission `{key}`")
                elif not isinstance(value, bool):
                    errors.append(f"manifest.toml: permission `{key}` must be a boolean")

    commands = manifest.get("commands")
    if commands is not None:
        if not isinstance(commands, list):
            errors.append("manifest.toml: `commands` must be an array of tables")
        else:
            seen: set[str] = set()
            for index, command in enumerate(commands):
                if not isinstance(command, dict):
                    errors.append(f"manifest.toml: commands[{index}] must be a table")
                    continue
                command_id = command.get("id")
                title = command.get("title")
                if not isinstance(command_id, str) or not command_id.strip():
                    errors.append(f"manifest.toml: commands[{index}].id is required")
                elif command_id in seen:
                    errors.append(f"manifest.toml: duplicate command id `{command_id}`")
                else:
                    seen.add(command_id)
                if not isinstance(title, str) or not title.strip():
                    errors.append(f"manifest.toml: commands[{index}].title is required")
    return errors


def validate_plugin(folder: Path) -> list[str]:
    errors: list[str] = []
    if not folder.is_dir():
        return [f"plugins/{folder.name}: not a directory"]
    if folder.is_symlink():
        return [f"plugins/{folder.name}: symlinks are not allowed"]

    folder_id = folder.name
    if not safe_id(folder_id):
        errors.append(f"plugins/{folder_id}: unsafe plugin folder name")
    if folder_id in BUILTIN_PLUGIN_IDS or folder_id.startswith("milly."):
        errors.append(f"plugins/{folder_id}: id is reserved by a built-in plugin")

    manifest_path = folder / "manifest.toml"
    if not manifest_path.is_file():
        errors.append(f"plugins/{folder_id}: manifest.toml is missing")
        return errors

    manifest: dict
    try:
        manifest = load_toml(manifest_path)
    except Exception as error:  # tomllib.TOMLDecodeError and IO failures
        errors.append(f"plugins/{folder_id}: manifest.toml: {error}")
        return errors
    errors.extend(f"plugins/{folder_id}: {message}" for message in validate_manifest(manifest, folder_id))

    for required in ("main.lua", "README.md", "LICENSE"):
        if not (folder / required).is_file():
            errors.append(f"plugins/{folder_id}: {required} is missing")

    main_lua = folder / "main.lua"
    if main_lua.is_file():
        try:
            main_text = main_lua.read_text(encoding="utf-8")
        except UnicodeDecodeError as error:
            errors.append(f"plugins/{folder_id}/main.lua: not UTF-8: {error}")
        else:
            errors.extend(
                f"plugins/{folder_id}/main.lua: {message}"
                for message in sync_stdlib.check_text(main_text)
            )

    allowed_root = {"manifest.toml", "main.lua", "README.md", "LICENSE"}
    for child in sorted(folder.iterdir()):
        if child.is_symlink():
            errors.append(f"plugins/{folder_id}: symlinks are not allowed: {child.name}")
            continue
        if child.is_dir():
            if child.name != "assets":
                errors.append(f"plugins/{folder_id}: unexpected directory `{child.name}`")
            continue
        if child.name not in allowed_root:
            errors.append(f"plugins/{folder_id}: unexpected file `{child.name}`")

    assets = folder / "assets"
    if assets.is_dir():
        seen: dict[str, str] = {}
        total_bytes = 0
        count = 0
        for path in sorted(assets.rglob("*")):
            relative = path.relative_to(folder).as_posix()
            if path.is_symlink():
                errors.append(f"plugins/{folder_id}: symlinks are not allowed: {relative}")
                continue
            if path.is_dir():
                continue
            problem = zip_path_problem(relative)
            if problem:
                errors.append(f"plugins/{folder_id}: {relative}: {problem}")
                continue
            folded = relative.casefold()
            if folded in seen:
                if seen[folded] == relative:
                    errors.append(f"plugins/{folder_id}: duplicate asset `{relative}`")
                else:
                    errors.append(
                        f"plugins/{folder_id}: case-colliding assets `{seen[folded]}` and `{relative}`"
                    )
                continue
            seen[folded] = relative
            count += 1
            total_bytes += path.stat().st_size
        if count > MAX_ASSET_FILES:
            errors.append(
                f"plugins/{folder_id}: too many assets ({count} > {MAX_ASSET_FILES})"
            )
        if total_bytes > MAX_ASSET_BYTES:
            errors.append(
                f"plugins/{folder_id}: assets exceed {MAX_ASSET_BYTES} bytes ({total_bytes})"
            )
    return errors


def validate_theme(folder: Path) -> list[str]:
    errors: list[str] = []
    if not folder.is_dir():
        return [f"themes/{folder.name}: not a directory"]
    if folder.is_symlink():
        return [f"themes/{folder.name}: symlinks are not allowed"]

    name = folder.name
    prefix = f"themes/{name}"
    if not safe_slug(name):
        errors.append(f"{prefix}: unsafe theme folder name")
    if name in BUILTIN_THEME_NAMES:
        errors.append(f"{prefix}: theme name is reserved by a built-in theme")

    for required in ("theme.toml", "README.md", "LICENSE", "preview.png"):
        if not (folder / required).is_file():
            errors.append(f"{prefix}: {required} is missing")

    preview = folder / "preview.png"
    if preview.is_file():
        size = preview.stat().st_size
        if not preview.read_bytes().startswith(PNG_SIGNATURE):
            errors.append(f"{prefix}: preview.png is not a PNG image")
        if size < REQUIRED_PREVIEW_BYTES:
            errors.append(f"{prefix}: preview.png is suspiciously small ({size} bytes)")
        if size > MAX_PREVIEW_BYTES:
            errors.append(f"{prefix}: preview.png exceeds {MAX_PREVIEW_BYTES} bytes")

    theme_path = folder / "theme.toml"
    if not theme_path.is_file():
        return errors
    try:
        theme = load_toml(theme_path)
    except Exception as error:
        errors.append(f"{prefix}: theme.toml: {error}")
        return errors

    extra_top = set(theme) - {"mode", "colors"}
    if extra_top:
        errors.append(f"{prefix}: unknown theme.toml keys: {sorted(extra_top)}")
    if theme.get("mode") not in {"light", "dark"}:
        errors.append(f"{prefix}: `mode` must be `light` or `dark`")

    colors = theme.get("colors")
    if not isinstance(colors, dict):
        errors.append(f"{prefix}: `[colors]` table is missing")
        return errors

    missing = [key for key in THEME_COLORS if key not in colors]
    unknown = sorted(set(colors) - set(THEME_COLORS))
    if missing:
        errors.append(f"{prefix}: missing colors: {', '.join(missing)}")
    if unknown:
        errors.append(f"{prefix}: unknown colors: {', '.join(unknown)}")

    valid: dict[str, str] = {}
    for key in THEME_COLORS:
        value = colors.get(key)
        if value is None:
            continue
        if not isinstance(value, str) or parse_hex(value) is None:
            errors.append(f"{prefix}: colors.{key} must be #rrggbb, got {value!r}")
            continue
        valid[key] = value

    for foreground, background, minimum in CONTRAST_PAIRS:
        if foreground in valid and background in valid:
            ratio = contrast_ratio(valid[foreground], valid[background])
            if ratio + 0.005 < minimum:
                errors.append(
                    f"{prefix}: contrast {foreground} on {background}: "
                    f"{ratio:.2f} (minimum {minimum:.1f})"
                )
    return errors


def validate_preset_vault(path: Path, prefix: str) -> list[str]:
    errors: list[str] = []
    try:
        data = load_toml(path)
    except Exception as error:  # tomllib.TOMLDecodeError and IO failures
        return [f"{prefix}: vault.toml: {error}"]
    extra = set(data) - {"appearance", "plugins"}
    if extra:
        errors.append(f"{prefix}: unknown vault.toml sections: {sorted(extra)}")
    appearance = data.get("appearance", {})
    if not isinstance(appearance, dict):
        errors.append(f"{prefix}: vault.toml `appearance` must be a table")
    else:
        extra_appearance = set(appearance) - {"theme", "accent"}
        if extra_appearance:
            errors.append(
                f"{prefix}: unknown appearance keys: {sorted(extra_appearance)}"
            )
        theme = appearance.get("theme")
        if theme is not None and (
            not isinstance(theme, str) or not theme.strip()
        ):
            errors.append(f"{prefix}: appearance.theme must be a non-empty string")
        accent = appearance.get("accent")
        if accent is not None and (
            not isinstance(accent, str) or parse_hex(accent) is None
        ):
            errors.append(f"{prefix}: appearance.accent must be #rrggbb")
    plugins = data.get("plugins", {})
    if not isinstance(plugins, dict):
        errors.append(f"{prefix}: vault.toml `plugins` must be a table")
    else:
        extra_plugins = set(plugins) - {"enabled", "disabled"}
        if extra_plugins:
            errors.append(f"{prefix}: unknown plugins keys: {sorted(extra_plugins)}")
        for key in ("enabled", "disabled"):
            value = plugins.get(key)
            if value is None:
                continue
            if not isinstance(value, list) or any(
                not isinstance(item, str) or not item.strip() for item in value
            ):
                errors.append(
                    f"{prefix}: plugins.{key} must be a list of plugin ids"
                )
    return errors


def validate_presets(presets_dir: Path) -> list[str]:
    errors: list[str] = []
    if not presets_dir.exists():
        return errors
    for folder in sorted(presets_dir.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        prefix = f"presets/{folder.name}"
        if not safe_slug(folder.name):
            errors.append(f"{prefix}: unsafe preset folder name")
        if not (folder / "README.md").is_file():
            errors.append(f"{prefix}: README.md is missing")
        vault = folder / "vault.toml"
        if not vault.is_file():
            errors.append(f"{prefix}: vault.toml is missing")
        else:
            errors.extend(validate_preset_vault(vault, prefix))
    return errors


def validate_browser_extension(root: Path) -> list[str]:
    folder = root / "browser-extension"
    errors: list[str] = []
    if not folder.is_dir():
        return ["browser-extension/ directory is missing"]
    manifest_path = folder / "manifest.json"
    if not manifest_path.is_file():
        return ["browser-extension/manifest.json is missing"]
    import json

    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return [f"browser-extension/manifest.json: {error}"]
    if not isinstance(manifest, dict):
        return ["browser-extension/manifest.json: expected a JSON object"]
    if manifest.get("manifest_version") != 3:
        errors.append("browser-extension/manifest.json: manifest_version must be 3")
    for key in ("name", "version", "description"):
        if not isinstance(manifest.get(key), str) or not manifest[key].strip():
            errors.append(f"browser-extension/manifest.json: `{key}` is required")
    action = manifest.get("action")
    popup = action.get("default_popup") if isinstance(action, dict) else None
    if not isinstance(popup, str) or not popup:
        errors.append("browser-extension/manifest.json: action.default_popup is required")
    else:
        if not (folder / popup).is_file():
            errors.append(f"browser-extension: popup `{popup}` is missing")
    permissions = manifest.get("permissions", [])
    if not isinstance(permissions, list) or any(not isinstance(item, str) for item in permissions):
        errors.append("browser-extension/manifest.json: permissions must be a list of strings")
    elif not set(permissions).issubset({"activeTab", "scripting"}):
        errors.append("browser-extension/manifest.json: unexpected permissions")
    for name in ("popup.html", "popup.js", "popup.css", "README.md"):
        if not (folder / name).is_file():
            errors.append(f"browser-extension/{name} is missing")
    popup_js = folder / "popup.js"
    if popup_js.is_file() and "milly://capture?" not in popup_js.read_text(encoding="utf-8"):
        errors.append("browser-extension/popup.js: capture URI is missing")
    return errors


def validate_repository(root: Path | None = None) -> tuple[list[str], list[str]]:
    root = root or common.ROOT
    errors: list[str] = []
    warnings: list[str] = []

    plugins_dir = root / "plugins"
    themes_dir = root / "themes"
    presets_dir = root / "presets"

    if not plugins_dir.is_dir():
        errors.append("plugins/ directory is missing")
    else:
        seen_ids: dict[str, str] = {}
        for folder in sorted(plugins_dir.iterdir()):
            if folder.name.startswith("."):
                continue
            if not folder.is_dir():
                if folder.name != "README.md":
                    warnings.append(f"plugins/{folder.name}: ignored non-directory entry")
                continue
            errors.extend(validate_plugin(folder))
            folded = folder.name.casefold()
            if folded in seen_ids:
                errors.append(
                    f"plugins/{folder.name}: duplicate id (case-insensitive) with {seen_ids[folded]}"
                )
            seen_ids[folded] = folder.name

    if not themes_dir.is_dir():
        errors.append("themes/ directory is missing")
    else:
        seen_names: dict[str, str] = {}
        for folder in sorted(themes_dir.iterdir()):
            if folder.name.startswith("."):
                continue
            if not folder.is_dir():
                if folder.name != "README.md":
                    warnings.append(f"themes/{folder.name}: ignored non-directory entry")
                continue
            errors.extend(validate_theme(folder))
            folded = folder.name.casefold()
            if folded in seen_names:
                errors.append(
                    f"themes/{folder.name}: duplicate name (case-insensitive) with {seen_names[folded]}"
                )
            seen_names[folded] = folder.name

    errors.extend(validate_presets(presets_dir))
    errors.extend(validate_browser_extension(root))

    catalog_path = root / "catalog.json"
    if catalog_path.exists():
        errors.extend(catalog_tool.validate_catalog_file(catalog_path))

    return errors, warnings


def main() -> int:
    errors, warnings = validate_repository()
    for warning in warnings:
        print(f"warning: {warning}")
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if errors:
        print(f"validation failed: {len(errors)} error(s)", file=sys.stderr)
        return 1
    plugins = len([p for p in (common.PLUGINS_DIR).iterdir() if p.is_dir()]) if common.PLUGINS_DIR.is_dir() else 0
    themes = len([p for p in (common.THEMES_DIR).iterdir() if p.is_dir()]) if common.THEMES_DIR.is_dir() else 0
    presets = len([p for p in (common.PRESETS_DIR).iterdir() if p.is_dir()]) if common.PRESETS_DIR.is_dir() else 0
    print(f"validation passed: {plugins} plugin(s), {themes} theme(s), {presets} preset(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
