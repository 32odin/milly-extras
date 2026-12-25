#!/usr/bin/env python3
"""Run the Lua 5.4 plugin and shared-helper test suite from Python unittest."""

from __future__ import annotations

import os
import shutil
import subprocess
import unittest

import common

RUNNER = common.ROOT / "scripts" / "lua" / "run_tests.lua"


def find_lua() -> str | None:
    configured = os.environ.get("LUA", "").strip()
    if configured:
        return configured
    if os.name == "nt":
        candidates = ("lua54.exe", "lua.exe")
    else:
        candidates = ("lua5.4", "lua54", "lua")
    for candidate in candidates:
        path = shutil.which(candidate)
        if path:
            return path
    return None


class LuaTests(unittest.TestCase):
    def test_lua_plugin_suite(self) -> None:
        lua = find_lua()
        if lua is None:
            message = (
                "Lua 5.4 is not installed; install lua5.4 or set LUA to run the plugin tests"
            )
            if os.environ.get("CI"):
                self.fail(message)
            self.skipTest(message)
        plugins = sorted(
            folder.name
            for folder in common.PLUGINS_DIR.iterdir()
            if folder.is_dir() and (folder / "main.lua").is_file()
        )
        command = [
            lua,
            str(RUNNER),
            common.ROOT.as_posix(),
            *plugins,
        ]
        process = subprocess.run(
            command,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        output = (process.stdout or "") + (process.stderr or "")
        self.assertEqual(process.returncode, 0, output)
        self.assertIn("lua tests passed", output, output)


if __name__ == "__main__":
    unittest.main()
