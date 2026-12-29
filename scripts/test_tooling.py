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
import sync_stdlib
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

    def test_music_blocks_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "music.blocks"
        self.assertEqual(validate.validate_plugin(folder), [])
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "music.blocks-0.1.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_bases_view_packs_are_valid_portable_packs(self) -> None:
        import io
        import zipfile

        for plugin_id, kind in (
            ("bases.cards", "cards"),
            ("bases.kanban", "kanban"),
            ("bases.calendar", "calendar"),
        ):
            with self.subTest(plugin=plugin_id):
                folder = common.PLUGINS_DIR / plugin_id
                self.assertEqual(validate.validate_plugin(folder), [])
                manifest = common.load_toml(folder / "manifest.toml")
                self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
                self.assertEqual(manifest["permissions"], {"vault_read": True})
                readme = (folder / "README.md").read_text(encoding="utf-8")
                self.assertIn("requires:", readme)
                self.assertIn(plugin_id, readme)
                main = (folder / "main.lua").read_text(encoding="utf-8")
                self.assertIn(f'milly.base_view("{kind}", render)', main)
                self.assertIn("scene", main)
                name, data = pack.build_pack(folder)
                self.assertEqual(name, f"{plugin_id}-0.1.1.millypack")
                with zipfile.ZipFile(io.BytesIO(data)) as archive:
                    self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_chart_fence_is_a_valid_portable_pack(self) -> None:
        import io
        import re
        import zipfile

        folder = common.PLUGINS_DIR / "chart.fence"
        self.assertEqual(validate.validate_plugin(folder), [])
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "chart.fence-0.1.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])
        palette = (folder / "main.lua").read_text(encoding="utf-8").split("local PALETTE", 1)[1].split("}", 1)[0]
        colors = re.findall(r"#[0-9a-fA-F]{6}", palette)
        self.assertEqual(len(colors), 8)
        for color in colors:
            for background in ("#ffffff", "#0f131a"):
                self.assertGreaterEqual(
                    common.contrast_ratio(color, background) + 0.005,
                    3.0,
                    f"chart colour {color} on {background}",
                )

    def test_tasks_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "tasks.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("tasks"', main)
        self.assertIn("tasks = true", main)
        self.assertIn('"task:"', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "tasks.panel-0.1.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_neighbors_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "neighbors.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("neighbors"', main)
        self.assertIn("links = true", main)
        self.assertIn('"open:"', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "neighbors.panel-0.1.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_today_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "today.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("today"', main)
        self.assertIn('milly.tab("today"', main)
        self.assertIn('milly.command("today.open"', main)
        self.assertIn('omnibox = "Search notes…"', main)
        self.assertIn('return { tab = "today" }', main)
        self.assertIn("notes = true", main)
        self.assertIn("tasks = true", main)
        self.assertIn("ctx.today", main)
        self.assertIn("ctx.query", main)
        self.assertIn('"open:"', main)
        self.assertIn('"task:"', main)
        self.assertIn('"command:daily.open"', main)
        self.assertIn('"refresh"', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "today.panel-0.2.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_symbols_insert_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "symbols.insert"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_write": True})
        self.assertEqual(manifest["version"], "0.2.0")
        self.assertEqual(manifest["api_version"], 18)
        command_ids = [command["id"] for command in manifest["commands"]]
        self.assertEqual(
            sorted(command_ids),
            sorted(
                [
                    "symbols.open",
                    "symbols.insert",
                    "symbols.tab.favorites",
                    "symbols.tab.recent",
                    "symbols.tab.symbols",
                    "symbols.tab.emoji",
                ]
            ),
        )
        open_command = next(
            command for command in manifest["commands"] if command["id"] == "symbols.open"
        )
        self.assertTrue(open_command.get("ribbon"))
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.setting(FAVORITES_KEY', main)
        self.assertIn('ribbon = true', main)
        self.assertIn('command:symbols.tab.', main)
        self.assertIn('command:symbols.insert|', main)
        self.assertIn('ctx.args.value', main)
        self.assertIn('return { insert = glyph }', main)
        self.assertIn('local EMOJIS = {', main)
        self.assertIn('😀', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "symbols.insert-0.2.0.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_diagnostics_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "diagnostics.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("diagnostics"', main)
        self.assertIn("notes = true", main)
        self.assertIn('milly.block("wikilinks", render_links, { links = true })', main)
        self.assertIn('milly.block("linkcheck", render_links, { links = true })', main)
        self.assertIn("unresolved", main)
        self.assertIn('"open:"', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "diagnostics.panel-0.2.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_inbox_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "inbox.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("inbox"', main)
        self.assertIn('milly.block("triage"', main)
        self.assertIn("notes = true", main)
        self.assertIn("tasks = true", main)
        self.assertIn('"open:"', main)
        self.assertIn('"move:"', main)
        self.assertIn('"tag:"', main)
        self.assertIn('"new:"', main)
        self.assertIn('"undo:inbox"', main)
        self.assertIn("milly://capture", main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "inbox.panel-0.2.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_fsrs_panel_is_a_valid_portable_pack(self) -> None:
        import io
        import zipfile

        folder = common.PLUGINS_DIR / "fsrs.panel"
        self.assertEqual(validate.validate_plugin(folder), [])
        manifest = common.load_toml(folder / "manifest.toml")
        self.assertLessEqual(manifest["api_version"], common.MAX_API_VERSION)
        self.assertEqual(manifest["permissions"], {"vault_read": True})
        main = (folder / "main.lua").read_text(encoding="utf-8")
        self.assertIn('milly.block("fsrs"', main)
        self.assertIn('milly.block("cards"', main)
        self.assertIn("notes = true", main)
        self.assertIn('"review:"', main)
        self.assertIn('"undo:fsrs"', main)
        self.assertIn('"open:"', main)
        name, data = pack.build_pack(folder)
        self.assertEqual(name, "fsrs.panel-0.1.1.millypack")
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(archive.namelist(), ["manifest.toml", "main.lua"])

    def test_browser_capture_extension_is_valid(self) -> None:
        folder = common.ROOT / "browser-extension"
        self.assertEqual(validate.validate_browser_extension(common.ROOT), [])
        manifest = __import__("json").loads((folder / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["manifest_version"], 3)
        self.assertEqual(manifest["action"]["default_popup"], "popup.html")
        self.assertEqual(manifest["permissions"], ["activeTab", "scripting"])
        popup = (folder / "popup.js").read_text(encoding="utf-8")
        self.assertIn("milly://capture?", popup)
        self.assertIn("URLSearchParams", popup)
        readme = (folder / "README.md").read_text(encoding="utf-8")
        self.assertIn("Inbox/", readme)
        self.assertIn("title", readme)

    def test_presets_are_valid_and_documented(self) -> None:
        expected = {"focus", "research", "journal", "study", "project"}
        folders = {
            folder.name
            for folder in common.PRESETS_DIR.iterdir()
            if folder.is_dir() and not folder.name.startswith(".")
        }
        self.assertEqual(folders, expected)
        for preset_id in sorted(folders):
            folder = common.PRESETS_DIR / preset_id
            self.assertEqual(validate.validate_preset_vault(folder / "vault.toml", preset_id), [])
            readme = (folder / "README.md").read_text(encoding="utf-8")
            self.assertTrue(readme.startswith("# "), preset_id)
            self.assertIn("vault.toml", readme)


class StdlibTests(unittest.TestCase):
    def test_plugin_stdlib_blocks_are_synced(self) -> None:
        for folder in sorted(common.PLUGINS_DIR.iterdir()):
            main = folder / "main.lua"
            if not main.is_file():
                continue
            text = main.read_text(encoding="utf-8")
            self.assertEqual(sync_stdlib.check_text(text), [], folder.name)
            if folder.name != "callout.insert":
                self.assertTrue(sync_stdlib.has_block(text), f"{folder.name} has no shared stdlib block")

    def test_stale_blocks_and_duplicate_helpers_are_rejected(self) -> None:
        text = (common.PLUGINS_DIR / "tasks.panel" / "main.lua").read_text(encoding="utf-8")
        stale = text.replace(sync_stdlib.BEGIN_LINE, sync_stdlib.BEGIN_LINE + " stale", 1)
        self.assertNotEqual(stale, text)
        errors = sync_stdlib.check_text(stale)
        self.assertTrue(any("stale" in error for error in errors), errors)

        duplicate = (
            "local function trim(value)\n"
            "  return value\n"
            "end\n"
        )
        errors = sync_stdlib.check_text(duplicate)
        self.assertTrue(any("duplicates scripts/stdlib.lua" in error for error in errors), errors)

    def test_replace_block_requires_markers(self) -> None:
        with self.assertRaises(ValueError):
            sync_stdlib.replace_block("local function trim(value)\n  return value\nend\n")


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

    def test_manifest_accepts_every_host_permission(self) -> None:
        manifest = dict(
            self.manifest,
            permissions={
                "vault_read": True,
                "vault_write": True,
                "network": True,
                "filesystem": True,
                "microphone": True,
                "git": True,
            },
        )
        self.assertEqual(validate.validate_manifest(manifest, "demo.pack"), [])

    def test_manifest_rejects_unknown_permission(self) -> None:
        manifest = dict(self.manifest, permissions={"telepathy": True})
        errors = validate.validate_manifest(manifest, "demo.pack")
        self.assertTrue(any("unknown permission" in error for error in errors))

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

    def test_preset_vault_rejects_unknown_sections_and_bad_colors(self) -> None:
        path = self.temp / "vault.toml"
        path.write_text(
            '[appearance]\ntheme = "dark"\naccent = "red"\n\n[extra]\nvalue = 1\n',
            encoding="utf-8",
        )
        errors = validate.validate_preset_vault(path, "presets/demo")
        self.assertTrue(any("unknown vault.toml sections" in error for error in errors))
        self.assertTrue(any("appearance.accent" in error for error in errors))
        path.write_text(
            '[appearance]\ntheme = "dark"\naccent = "#587382"\n\n[plugins]\nenabled = ["milly.core"]\n',
            encoding="utf-8",
        )
        self.assertEqual(validate.validate_preset_vault(path, "presets/demo"), [])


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

    def test_catalog_themes_are_validated(self) -> None:
        theme = {
            "id": "minimal-light",
            "name": "Minimal Light",
            "mode": "light",
            "download": "https://32odin.github.io/milly-extras/themes/minimal-light/theme.toml",
            "preview": "https://32odin.github.io/milly-extras/themes/minimal-light/preview.png",
        }
        self.assertEqual(
            catalog.validate_catalog_data({"plugins": [], "themes": [theme]}), []
        )
        bad = dict(theme, mode="sepia")
        errors = catalog.validate_catalog_data({"plugins": [], "themes": [bad]})
        self.assertTrue(any("mode" in error for error in errors))
        builtin = dict(theme, id="dark")
        errors = catalog.validate_catalog_data({"plugins": [], "themes": [builtin]})
        self.assertTrue(any("built-in theme" in error for error in errors))

    def test_build_catalog_includes_themes_with_metadata(self) -> None:
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "plugins").mkdir()
            theme = root / "themes" / "demo-light"
            theme.mkdir(parents=True)
            (theme / "theme.toml").write_text('mode = "light"\n', encoding="utf-8")
            (theme / "README.md").write_text(
                "# Demo Light\n\nA calm demo palette from **Demo**.\n\n## Install\n",
                encoding="utf-8",
            )
            built, errors = catalog.build_catalog(root / "dist", root=root)
            self.assertEqual(errors, [])
            self.assertEqual(len(built["themes"]), 1)
            entry = built["themes"][0]
            self.assertEqual(entry["id"], "demo-light")
            self.assertEqual(entry["name"], "Demo Light")
            self.assertEqual(entry["mode"], "light")
            self.assertIn("calm demo palette", entry["description"])
            self.assertTrue(entry["download"].endswith("/themes/demo-light/theme.toml"))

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

    def test_build_catalog_includes_presets_with_metadata(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "plugins").mkdir()
            preset = root / "presets" / "focus"
            preset.mkdir(parents=True)
            (preset / "vault.toml").write_text(
                '[appearance]\ntheme = "dark"\n', encoding="utf-8"
            )
            (preset / "README.md").write_text(
                "# Focused writing\n\nA calm dark profile for long-form writing.\n\n## Install\n",
                encoding="utf-8",
            )
            built, errors = catalog.build_catalog(root / "dist", root=root)
            self.assertEqual(errors, [])
            self.assertEqual(len(built["presets"]), 1)
            entry = built["presets"][0]
            self.assertEqual(entry["id"], "focus")
            self.assertEqual(entry["name"], "Focused writing")
            self.assertIn("calm dark profile", entry["description"])
            self.assertTrue(entry["download"].endswith("/presets/focus/vault.toml"))


if __name__ == "__main__":
    unittest.main()
