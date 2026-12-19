#!/usr/bin/env python3
"""Unit tests for the milly-extras tooling (stdlib unittest)."""

from __future__ import annotations

import shutil
import tempfile
import unittest
from pathlib import Path

import catalog
import common
import pack
import validate


class PackTests(unittest.TestCase):
    def test_pack_is_deterministic(self) -> None:
        folder = common.PLUGINS_DIR / "callout.insert"
        first = pack.build_pack(folder)
        second = pack.build_pack(folder)
        self.assertEqual(first, second)
        self.assertEqual(first[0], "callout.insert-0.1.0.millypack")

    def test_pack_contains_only_portable_entries(self) -> None:
        import io
        import zipfile

        _, data = pack.build_pack(common.PLUGINS_DIR / "callout.insert")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            names = archive.namelist()
        self.assertEqual(names, ["manifest.toml", "main.lua"])


class ValidateTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = Path(tempfile.mkdtemp())
        self.manifest = {
            "id": "demo.pack",
            "name": "Demo",
            "version": "0.1.0",
            "api_version": 8,
            "entry": "main.lua",
        }

    def tearDown(self) -> None:
        shutil.rmtree(self.temp, ignore_errors=True)

    def test_manifest_rejects_reserved_builtin_id(self) -> None:
        manifest = dict(self.manifest, id="milly.bases")
        errors = validate.validate_manifest(manifest, "milly.bases")
        self.assertTrue(any("reserved" in error for error in errors))

    def test_manifest_rejects_future_api_version(self) -> None:
        manifest = dict(self.manifest, api_version=common.MAX_API_VERSION + 1)
        errors = validate.validate_manifest(manifest, "demo.pack")
        self.assertTrue(any("api_version" in error for error in errors))

    def test_theme_rejects_low_contrast(self) -> None:
        folder = self.temp / "lowcontrast"
        folder.mkdir()
        colors = {key: "#808080" for key in common.THEME_COLORS}
        colors.update({"bg_canvas": "#ffffff", "editor_bg": "#ffffff"})
        lines = ['mode = "light"', "", "[colors]"]
        lines += [f'{key} = "{value}"' for key, value in colors.items()]
        (folder / "theme.toml").write_text("\n".join(lines) + "\n", encoding="utf-8")
        (folder / "README.md").write_text("demo", encoding="utf-8")
        (folder / "LICENSE").write_text("demo", encoding="utf-8")
        (folder / "preview.png").write_bytes(
            validate.PNG_SIGNATURE + b"\0" * 1024
        )
        errors = validate.validate_theme(folder)
        self.assertTrue(any("contrast" in error for error in errors))

    def test_zip_path_problems(self) -> None:
        self.assertIsNone(common.zip_path_problem("assets/logo.png"))
        self.assertIsNotNone(common.zip_path_problem("../escape"))
        self.assertIsNotNone(common.zip_path_problem("assets\\logo.png"))
        self.assertIsNotNone(common.zip_path_problem("assets/CON.png"))


class CatalogTests(unittest.TestCase):
    def test_valid_catalog(self) -> None:
        entry = {
            "id": "demo.pack",
            "name": "Demo",
            "version": "0.1.0",
            "download": "https://github.com/32odin/milly-extras/releases/download/plugin-demo.pack-v0.1.0/demo.pack-0.1.0.millypack",
            "sha256": "a" * 64,
        }
        self.assertEqual(catalog.validate_catalog_data({"plugins": [entry]}), [])

    def test_catalog_rejects_unsigned_bad_hash_and_duplicate(self) -> None:
        base = {
            "id": "demo.pack",
            "name": "Demo",
            "version": "0.1.0",
            "download": "https://example.test/demo.millypack",
            "sha256": "A" * 64,
        }
        self.assertTrue(catalog.validate_catalog_data({"plugins": [base]}))
        duplicate = dict(base, sha256="a" * 64)
        errors = catalog.validate_catalog_data({"plugins": [duplicate, duplicate]})
        self.assertTrue(any("duplicate" in error for error in errors))


if __name__ == "__main__":
    unittest.main()
