#!/usr/bin/env python3
"""Publish built and signed .millypack files to GitHub Releases (uses gh CLI)."""

from __future__ import annotations

import argparse
import hashlib
import subprocess
import sys
import tempfile
from pathlib import Path

import catalog
import common
from common import load_toml

REPO_SLUG = catalog.REPO_SLUG


def gh(args: list[str], *, check: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["gh", *args],
        check=check,
        text=True,
        capture_output=True,
    )


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(65536), b""):
            digest.update(block)
    return digest.hexdigest()


def publish(dist: Path, repo: str = REPO_SLUG) -> list[str]:
    errors: list[str] = []
    for folder in sorted(common.PLUGINS_DIR.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        manifest = load_toml(folder / "manifest.toml")
        plugin_id = manifest["id"]
        version = manifest["version"]
        name = manifest["name"]
        tag = catalog.tag_for(plugin_id, version)
        asset = catalog.asset_name(plugin_id, version)
        package_path = dist / asset
        signature_path = dist / f"{asset}.minisig"
        if not package_path.is_file() or not signature_path.is_file():
            errors.append(f"{plugin_id}: signed package for {version} is missing in dist/")
            continue
        local_sha = sha256_file(package_path)

        view = gh(
            [
                "release",
                "view",
                tag,
                "--repo",
                repo,
                "--json",
                "assets",
                "--jq",
                ".assets[].name",
            ],
            check=False,
        )
        if view.returncode != 0:
            try:
                gh(
                    [
                        "release",
                        "create",
                        tag,
                        "--repo",
                        repo,
                        "--title",
                        f"{name} {version}",
                        "--notes",
                        f"`{plugin_id}` {version}",
                        str(package_path),
                        str(signature_path),
                    ]
                )
            except subprocess.CalledProcessError as error:
                errors.append(
                    f"{plugin_id}: cannot create release {tag}: {error.stderr.strip()}"
                )
                continue
            print(f"created release {tag}: {asset}")
            continue

        assets = set(view.stdout.split())
        if asset in assets:
            with tempfile.TemporaryDirectory() as tmp:
                try:
                    gh(
                        [
                            "release",
                            "download",
                            tag,
                            "--repo",
                            repo,
                            "--pattern",
                            asset,
                            "--dir",
                            tmp,
                        ]
                    )
                except subprocess.CalledProcessError as error:
                    errors.append(
                        f"{plugin_id}: cannot download existing {asset}: {error.stderr.strip()}"
                    )
                    continue
                remote_sha = sha256_file(Path(tmp) / asset)
            if remote_sha != local_sha:
                errors.append(
                    f"{plugin_id}: release {tag} already has a different {asset}; bump the version"
                )
                continue
            if f"{asset}.minisig" not in assets:
                try:
                    gh(["release", "upload", tag, "--repo", repo, str(signature_path)])
                except subprocess.CalledProcessError as error:
                    errors.append(
                        f"{plugin_id}: cannot upload signature: {error.stderr.strip()}"
                    )
                    continue
                print(f"uploaded signature for {tag}: {asset}.minisig")
            else:
                print(f"up to date: {tag} ({asset})")
        else:
            try:
                gh(
                    [
                        "release",
                        "upload",
                        tag,
                        "--repo",
                        repo,
                        str(package_path),
                        str(signature_path),
                    ]
                )
            except subprocess.CalledProcessError as error:
                errors.append(
                    f"{plugin_id}: cannot upload to {tag}: {error.stderr.strip()}"
                )
                continue
            print(f"uploaded {tag}: {asset}")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dist", type=Path, default=common.ROOT / "dist")
    parser.add_argument("--repo", default=REPO_SLUG)
    args = parser.parse_args(argv)
    errors = publish(args.dist, args.repo)
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if errors:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
