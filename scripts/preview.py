#!/usr/bin/env python3
"""Render a simple palette preview.png for a theme (stdlib only)."""

from __future__ import annotations

import argparse
import struct
import sys
import zlib
from pathlib import Path

from common import THEME_COLORS, load_toml, parse_hex


class Canvas:
    def __init__(self, width: int, height: int, background: str) -> None:
        self.width = width
        self.height = height
        self.pixels = bytearray()
        color = parse_hex(background)
        assert color is not None
        row = bytes(color) * width
        self.pixels = bytearray(row * height)

    def rect(self, x: int, y: int, w: int, h: int, color: str) -> None:
        rgb = parse_hex(color)
        if rgb is None:
            return
        data = bytes(rgb)
        x0 = max(0, min(self.width, x))
        x1 = max(0, min(self.width, x + w))
        y0 = max(0, min(self.height, y))
        y1 = max(0, min(self.height, y + h))
        if x0 >= x1 or y0 >= y1:
            return
        span = data * (x1 - x0)
        stride = self.width * 3
        for row in range(y0, y1):
            start = row * stride + x0 * 3
            self.pixels[start : start + len(span)] = span

    def png(self) -> bytes:
        stride = self.width * 3
        raw = bytearray()
        for row in range(self.height):
            raw.append(0)
            raw.extend(self.pixels[row * stride : (row + 1) * stride])

        def chunk(kind: bytes, payload: bytes) -> bytes:
            body = kind + payload
            return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body))

        header = struct.pack(">IIBBBBB", self.width, self.height, 8, 2, 0, 0, 0)
        return (
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
            + chunk(b"IEND", b"")
        )


def render_theme(theme: dict) -> bytes:
    colors = theme["colors"]
    mode = theme.get("mode", "light")
    dark = mode == "dark"
    canvas = Canvas(640, 360, colors["bg_canvas"])

    # Sidebar.
    canvas.rect(0, 0, 168, 360, colors["bg_surface"])
    canvas.rect(167, 0, 1, 360, colors["border_default"])
    canvas.rect(16, 18, 96, 8, colors["text_primary"])
    for index in range(5):
        y = 56 + index * 30
        if index == 1:
            canvas.rect(10, y - 6, 148, 26, colors["bg_surface_active"])
        canvas.rect(22, y + 2, 78 - index * 8, 5, colors["text_secondary"])
        canvas.rect(22, y + 11, 44, 3, colors["icon_primary"])

    # Title bar and editor card.
    canvas.rect(168, 0, 472, 34, colors["bg_surface"])
    canvas.rect(168, 33, 472, 1, colors["border_subtle"])
    canvas.rect(184, 12, 120, 7, colors["text_primary"])
    canvas.rect(596, 10, 28, 12, colors["bg_accent"])

    canvas.rect(196, 56, 420, 226, colors["editor_bg"])
    canvas.rect(196, 56, 420, 1, colors["border_default"])
    canvas.rect(196, 281, 420, 1, colors["border_default"])
    canvas.rect(196, 56, 1, 226, colors["border_default"])
    canvas.rect(615, 56, 1, 226, colors["border_default"])

    canvas.rect(216, 76, 150, 12, colors["editor_text"])
    canvas.rect(216, 102, 360, 5, colors["text_secondary"])
    canvas.rect(216, 116, 320, 5, colors["text_secondary"])
    canvas.rect(216, 136, 110, 7, colors["text_link"])
    canvas.rect(336, 136, 140, 7, colors["highlight_yellow"] if not dark else colors["highlight_orange"])
    canvas.rect(216, 158, 250, 5, colors["text_secondary"])
    canvas.rect(216, 172, 300, 5, colors["text_secondary"])
    canvas.rect(216, 194, 180, 5, colors["text_secondary"])
    canvas.rect(216, 208, 260, 5, colors["text_secondary"])
    canvas.rect(216, 236, 90, 22, colors["bg_accent"])
    canvas.rect(228, 245, 66, 4, "#ffffff")
    canvas.rect(320, 236, 90, 22, colors["bg_surface_hover"])

    # Highlight palette row.
    canvas.rect(196, 300, 420, 1, colors["border_subtle"])
    highlights = [
        "highlight_default",
        "highlight_red",
        "highlight_orange",
        "highlight_yellow",
        "highlight_blue",
        "highlight_green",
        "highlight_purple",
    ]
    for index, key in enumerate(highlights):
        canvas.rect(196 + index * 32, 316, 24, 18, colors[key])
    for index, key in enumerate(THEME_COLORS[:8]):
        canvas.rect(196 + 232 + (index % 4) * 12, 316 + (index // 4) * 12, 8, 8, colors[key])
    return canvas.png()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("theme", type=Path, help="theme folder or theme.toml")
    parser.add_argument("--out", type=Path)
    args = parser.parse_args(argv)
    folder = args.theme if args.theme.is_dir() else args.theme.parent
    theme_path = folder / "theme.toml"
    if not theme_path.is_file():
        print(f"error: {theme_path} not found", file=sys.stderr)
        return 1
    theme = load_toml(theme_path)
    target = args.out or folder / "preview.png"
    target.write_bytes(render_theme(theme))
    print(f"wrote {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
