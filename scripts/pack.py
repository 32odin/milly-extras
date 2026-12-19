#!/usr/bin/env python3
"""Build deterministic .millypack archives from plugins/."""

from __future__ import annotations

import argparse
import hashlib
import io
import sys
import zipfile
from pathlib import Path

import common
import validate
from common import load_toml, zip_path_problem

FIXED_TIME = (1980, 1, 1, 0, 0, 0)


def _entry(name: str, data: bytes) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(name, date_time=FIXED_TIME)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.create_system = 3
    info.external_attr = 0o100644 << 16
    return info


def build_pack(folder: Path) -> tuple[str, bytes]:
    errors = validate.validate_plugin(folder)
    if errors:
        raise ValueError("; ".join(errors))
    manifest = load_toml(folder / "manifest.toml")
    plugin_id = manifest["id"]
    version = manifest["version"]
    asset = f"{plugin_id}-{version}.millypack"

    files: list[tuple[str, bytes]] = [
        ("manifest.toml", (folder / "manifest.toml").read_bytes()),
        ("main.lua", (folder / "main.lua").read_bytes()),
    ]
    assets = folder / "assets"
    if assets.is_dir():
        for path in sorted(assets.rglob("*")):
            if path.is_dir():
                continue
            relative = path.relative_to(folder).as_posix()
            problem = zip_path_problem(relative)
            if problem:
                raise ValueError(f"{relative}: {problem}")
            files.append((relative, path.read_bytes()))

    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for name, data in files:
            archive.writestr(_entry(name, data), data, compresslevel=9)
    return asset, buffer.getvalue()


def pack_all(out_dir: Path, only: set[str] | None = None) -> list[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for folder in sorted(common.PLUGINS_DIR.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        if only and folder.name not in only:
            continue
        asset, data = build_pack(folder)
        target = out_dir / asset
        target.write_bytes(data)
        digest = hashlib.sha256(data).hexdigest()
        print(f"{asset}  sha256={digest}  bytes={len(data)}")
        written.append(target)
    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=common.ROOT / "dist")
    parser.add_argument(
        "--only",
        action="append",
        default=[],
        metavar="ID",
        help="build only this plugin id (repeatable)",
    )
    args = parser.parse_args(argv)
    try:
        written = pack_all(args.out, set(args.only) or None)
    except ValueError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    if not written:
        print("error: no plugins found", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
