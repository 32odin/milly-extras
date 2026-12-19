#!/usr/bin/env python3
"""Build and validate catalog.json for milly-extras."""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import common
from common import (
    BUILTIN_PLUGIN_IDS,
    BUILTIN_THEME_NAMES,
    MAX_API_VERSION,
    SEMVER_RE,
    load_toml,
    safe_id,
    safe_slug,
)

REPO_SLUG = "32odin/milly-extras"
RELEASE_BASE = f"https://github.com/{REPO_SLUG}/releases/download"
PAGES_BASE = "https://32odin.github.io/milly-extras"
REQUIRED_ENTRY_KEYS = {"id", "name", "version", "download", "sha256"}
OPTIONAL_ENTRY_KEYS = {"description", "signature"}
THEME_REQUIRED_KEYS = {"id", "name", "mode", "download"}
THEME_OPTIONAL_KEYS = {"description", "preview", "license"}
PRESET_REQUIRED_KEYS = {"id", "name", "download"}
PRESET_OPTIONAL_KEYS = {"description"}


def tag_for(plugin_id: str, version: str) -> str:
    return f"plugin-{plugin_id}-v{version}"


def asset_name(plugin_id: str, version: str) -> str:
    return f"{plugin_id}-{version}.millypack"


def validate_theme_entry(entry: object, index: int, seen: set[str]) -> list[str]:
    errors: list[str] = []
    prefix = f"catalog: themes[{index}]"
    if not isinstance(entry, dict):
        return [f"{prefix}: must be an object"]
    keys = set(entry)
    missing = THEME_REQUIRED_KEYS - keys
    unknown = keys - THEME_REQUIRED_KEYS - THEME_OPTIONAL_KEYS
    if missing:
        errors.append(f"{prefix}: missing keys: {sorted(missing)}")
    if unknown:
        errors.append(f"{prefix}: unknown keys: {sorted(unknown)}")

    theme_id = entry.get("id")
    if isinstance(theme_id, str):
        prefix = f"catalog: theme `{theme_id}`"
        if not safe_slug(theme_id):
            errors.append(f"{prefix}: unsafe id")
        if theme_id in BUILTIN_THEME_NAMES:
            errors.append(f"{prefix}: id is reserved by a built-in theme")
        if theme_id.casefold() in seen:
            errors.append(f"{prefix}: duplicate id")
        seen.add(theme_id.casefold())
    else:
        errors.append(f"{prefix}: `id` must be a string")

    for key in ("name", "mode", "download"):
        if key in entry and (not isinstance(entry[key], str) or not entry[key].strip()):
            errors.append(f"{prefix}: `{key}` must be a non-empty string")
    if entry.get("mode") not in {"light", "dark"}:
        errors.append(f"{prefix}: mode must be `light` or `dark`")

    download = entry.get("download")
    if isinstance(download, str) and (
        not download.startswith("https://") or not download.endswith(".toml")
    ):
        errors.append(f"{prefix}: download must be an https:// .toml URL")
    preview = entry.get("preview")
    if preview is not None and (
        not isinstance(preview, str)
        or not preview.startswith("https://")
        or not preview.endswith(".png")
    ):
        errors.append(f"{prefix}: preview must be an https:// .png URL")
    for key in ("description", "license"):
        value = entry.get(key)
        if value is not None and not isinstance(value, str):
            errors.append(f"{prefix}: `{key}` must be a string")
    return errors


def validate_preset_entry(entry: object, index: int, seen: set[str]) -> list[str]:
    errors: list[str] = []
    prefix = f"catalog: presets[{index}]"
    if not isinstance(entry, dict):
        return [f"{prefix}: must be an object"]
    keys = set(entry)
    missing = PRESET_REQUIRED_KEYS - keys
    unknown = keys - PRESET_REQUIRED_KEYS - PRESET_OPTIONAL_KEYS
    if missing:
        errors.append(f"{prefix}: missing keys: {sorted(missing)}")
    if unknown:
        errors.append(f"{prefix}: unknown keys: {sorted(unknown)}")

    preset_id = entry.get("id")
    if isinstance(preset_id, str):
        prefix = f"catalog: preset `{preset_id}`"
        if not safe_slug(preset_id):
            errors.append(f"{prefix}: unsafe id")
        if preset_id.casefold() in seen:
            errors.append(f"{prefix}: duplicate id")
        seen.add(preset_id.casefold())
    else:
        errors.append(f"{prefix}: `id` must be a string")

    for key in ("name", "download"):
        if key in entry and (not isinstance(entry[key], str) or not entry[key].strip()):
            errors.append(f"{prefix}: `{key}` must be a non-empty string")
    download = entry.get("download")
    if isinstance(download, str) and (
        not download.startswith("https://") or not download.endswith(".toml")
    ):
        errors.append(f"{prefix}: download must be an https:// .toml URL")
    description = entry.get("description")
    if description is not None and not isinstance(description, str):
        errors.append(f"{prefix}: `description` must be a string")
    return errors


def validate_catalog_data(data: object) -> list[str]:
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["catalog: root must be a JSON object"]
    if not set(data) <= {"plugins", "themes", "presets"}:
        errors.append("catalog: root keys must be `plugins` and optional `themes`/`presets`")
    plugins = data.get("plugins")
    if not isinstance(plugins, list):
        return errors + ["catalog: `plugins` must be an array"]

    seen: set[str] = set()
    for index, entry in enumerate(plugins):
        prefix = f"catalog: plugins[{index}]"
        if not isinstance(entry, dict):
            errors.append(f"{prefix}: must be an object")
            continue
        keys = set(entry)
        missing = REQUIRED_ENTRY_KEYS - keys
        unknown = keys - REQUIRED_ENTRY_KEYS - OPTIONAL_ENTRY_KEYS
        if missing:
            errors.append(f"{prefix}: missing keys: {sorted(missing)}")
        if unknown:
            errors.append(f"{prefix}: unknown keys: {sorted(unknown)}")

        plugin_id = entry.get("id")
        if isinstance(plugin_id, str):
            prefix = f"catalog: plugin `{plugin_id}`"
            if not safe_id(plugin_id):
                errors.append(f"{prefix}: unsafe id")
            if plugin_id in BUILTIN_PLUGIN_IDS or plugin_id.startswith("milly."):
                errors.append(f"{prefix}: id is reserved by a built-in plugin")
            if plugin_id.casefold() in seen:
                errors.append(f"{prefix}: duplicate id")
            seen.add(plugin_id.casefold())
        else:
            errors.append(f"{prefix}: `id` must be a string")

        for key in ("name", "version", "download", "sha256"):
            if key in entry and (not isinstance(entry[key], str) or not entry[key].strip()):
                errors.append(f"{prefix}: `{key}` must be a non-empty string")

        version = entry.get("version")
        if isinstance(version, str) and not SEMVER_RE.match(version):
            errors.append(f"{prefix}: version `{version}` is not semver (x.y.z)")

        download = entry.get("download")
        if isinstance(download, str) and (
            not download.startswith("https://") or not download.endswith(".millypack")
        ):
            errors.append(f"{prefix}: download must be an https:// .millypack URL")

        sha256 = entry.get("sha256")
        if isinstance(sha256, str) and (
            len(sha256) != 64
            or any(ch not in "0123456789abcdef" for ch in sha256)
        ):
            errors.append(f"{prefix}: sha256 must be 64 lowercase hex characters")

        signature = entry.get("signature")
        if signature is not None:
            if not isinstance(signature, str) or "untrusted comment:" not in signature:
                errors.append(f"{prefix}: signature must be a minisign signature block")
        description = entry.get("description")
        if description is not None and not isinstance(description, str):
            errors.append(f"{prefix}: description must be a string")

    themes = data.get("themes", [])
    if not isinstance(themes, list):
        return errors + ["catalog: `themes` must be an array"]
    seen_themes: set[str] = set()
    for index, entry in enumerate(themes):
        errors.extend(validate_theme_entry(entry, index, seen_themes))

    presets = data.get("presets", [])
    if not isinstance(presets, list):
        return errors + ["catalog: `presets` must be an array"]
    seen_presets: set[str] = set()
    for index, entry in enumerate(presets):
        errors.extend(validate_preset_entry(entry, index, seen_presets))
    return errors


def validate_catalog_text(text: str) -> list[str]:
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        return [f"catalog: invalid JSON: {error}"]
    return validate_catalog_data(data)


def validate_catalog_file(path: Path) -> list[str]:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        return [f"catalog: cannot read {path}: {error}"]
    return validate_catalog_text(text)


def build_catalog(
    dist: Path,
    *,
    root: Path | None = None,
    require_signatures: bool = False,
) -> tuple[dict, list[str]]:
    root = root or common.ROOT
    plugins_dir = root / "plugins"
    entries: list[dict] = []
    errors: list[str] = []

    if not plugins_dir.is_dir():
        return {"plugins": []}, ["plugins/ directory is missing"]

    for folder in sorted(plugins_dir.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        manifest_path = folder / "manifest.toml"
        try:
            manifest = load_toml(manifest_path)
        except Exception as error:
            errors.append(f"plugins/{folder.name}: manifest.toml: {error}")
            continue
        plugin_id = manifest.get("id")
        version = manifest.get("version")
        name = manifest.get("name")
        if not all(isinstance(value, str) and value.strip() for value in (plugin_id, version, name)):
            errors.append(f"plugins/{folder.name}: manifest needs id, name and version")
            continue
        if plugin_id != folder.name:
            errors.append(f"plugins/{folder.name}: id does not match folder")
            continue
        api_version = manifest.get("api_version")
        if not isinstance(api_version, int) or api_version > MAX_API_VERSION:
            errors.append(
                f"plugins/{folder.name}: api_version {api_version!r} exceeds {MAX_API_VERSION}"
            )
            continue
        if not SEMVER_RE.match(version):
            errors.append(f"plugins/{folder.name}: version `{version}` is not semver")
            continue

        asset = asset_name(plugin_id, version)
        package_path = dist / asset
        if not package_path.is_file():
            errors.append(f"plugins/{folder.name}: built package {asset} is missing")
            continue
        package_bytes = package_path.read_bytes()
        sha256 = hashlib.sha256(package_bytes).hexdigest()

        signature_path = dist / f"{asset}.minisig"
        signature: str | None = None
        if signature_path.is_file():
            signature = signature_path.read_text(encoding="utf-8").strip()
            if "untrusted comment:" not in signature:
                errors.append(f"plugins/{folder.name}: {asset}.minisig is not a minisign signature")
                signature = None
        elif require_signatures:
            errors.append(f"plugins/{folder.name}: {asset}.minisig is missing")
            continue

        entry: dict[str, str] = {
            "id": plugin_id,
            "name": name,
            "version": version,
            "download": f"{RELEASE_BASE}/{tag_for(plugin_id, version)}/{asset}",
            "sha256": sha256,
        }
        description = manifest.get("description")
        if isinstance(description, str) and description.strip():
            entry["description"] = description
        if signature is not None:
            entry["signature"] = signature
        entries.append(entry)

    themes = build_theme_entries(root)
    presets = build_preset_entries(root)
    catalog = {"plugins": entries, "themes": themes, "presets": presets}
    errors.extend(validate_catalog_data(catalog))
    return catalog, errors


def readme_metadata(folder: Path, fallback_name: str) -> tuple[str, str]:
    readme = folder / "README.md"
    if not readme.is_file():
        return fallback_name, ""
    try:
        text = readme.read_text(encoding="utf-8")
    except OSError:
        return fallback_name, ""
    name = fallback_name
    description_lines: list[str] = []
    collecting = False
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("# "):
            if name == fallback_name:
                name = line[2:].strip() or fallback_name
            continue
        if not line:
            if collecting:
                break
            continue
        if not collecting and description_lines == []:
            collecting = True
        if collecting:
            description_lines.append(line)
    description = re.sub(r"[*_`]", "", " ".join(description_lines)).strip()
    return name, description


def build_theme_entries(root: Path) -> list[dict[str, str]]:
    themes_dir = root / "themes"
    if not themes_dir.is_dir():
        return []
    entries: list[dict[str, str]] = []
    for folder in sorted(themes_dir.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        theme_path = folder / "theme.toml"
        if not theme_path.is_file():
            continue
        try:
            theme = load_toml(theme_path)
        except Exception:
            continue
        theme_id = folder.name
        mode = theme.get("mode", "light")
        name, description = readme_metadata(folder, theme_id)
        entry: dict[str, str] = {
            "id": theme_id,
            "name": name,
            "mode": mode if mode in {"light", "dark"} else "light",
            "license": "MIT",
            "download": f"{PAGES_BASE}/themes/{theme_id}/theme.toml",
            "preview": f"{PAGES_BASE}/themes/{theme_id}/preview.png",
        }
        if description:
            entry["description"] = description
        entries.append(entry)
    return entries


def build_preset_entries(root: Path) -> list[dict[str, str]]:
    presets_dir = root / "presets"
    if not presets_dir.is_dir():
        return []
    entries: list[dict[str, str]] = []
    for folder in sorted(presets_dir.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        if not (folder / "vault.toml").is_file():
            continue
        preset_id = folder.name
        name, description = readme_metadata(folder, preset_id)
        entry = {
            "id": preset_id,
            "name": name,
            "download": f"{PAGES_BASE}/presets/{preset_id}/vault.toml",
        }
        if description:
            entry["description"] = description
        entries.append(entry)
    return entries


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    build = sub.add_parser("build", help="build catalog.json from plugins/ and dist/")
    build.add_argument("--dist", type=Path, required=True)
    build.add_argument("--out", type=Path, required=True)
    build.add_argument("--require-signatures", action="store_true")

    check = sub.add_parser("check", help="validate a catalog.json file")
    check.add_argument("path", type=Path, nargs="?", default=common.CATALOG_FILE)

    args = parser.parse_args(argv)
    if args.command == "check":
        errors = validate_catalog_file(args.path)
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        if errors:
            return 1
        print(f"{args.path}: catalog is valid")
        return 0

    catalog, errors = build_catalog(
        args.dist, require_signatures=args.require_signatures
    )
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if errors:
        return 1
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    signed = sum(1 for entry in catalog["plugins"] if entry.get("signature"))
    print(
        f"wrote {args.out}: {len(catalog['plugins'])} plugin(s), {signed} signed"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
