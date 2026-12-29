# Symbols picker

Adds a compact **⌀ Symbols** ribbon button that opens a tabbed grid for
inserting special characters and emoji at the caret.

The plugin is opt-in: enable it in **Settings → Plugins** and the button
appears in the title bar. Clicking a tile closes the card and inserts the
value into the active note through the normal editor undo path.

## Tabs

- **Favorites** — glyphs and emoji from the `Favorite symbols` plugin setting.
  Any token is accepted: catalog names/glyphs, arbitrary symbols (`✓`, `☃`,
  `₼`) and emoji (`😀`, `❤️`, `🦀`).
- **Recent** — the last values inserted in this session (newest first, up to
  12; resets when Milly restarts or the plugin reloads).
- **Symbols** — the classic 48-symbol set, including `°`, `⌀`, `Ø`, `ø`, `±`,
  `×`, `÷`, `≈`, `≠`, `≤`, `≥`, `√`, `∞`, `µ`, `Ω`, `²`, `³`, `‰`, `π`, `∑`,
  `∫`, `₽`, `€`, `$`, `£`, `¥`, `₴`, `₸`, `₿`, `№`, arrows and typographic
  signs.
- **Emoji** — a curated grid of common emoji: smileys, gestures, hearts,
  checks/warnings, markers, objects and weather.

## Favorites

Open **Settings → Plugins → Symbols picker** and edit **Favorite symbols**.
Enter glyphs, emoji or catalog names separated by spaces or commas:

```text
° ⌀ ₽ 😀 ❤️ euro ✓
```

The default is `° ⌀ ₽`. Catalog ids and short aliases (`deg`, `diam`, `pm`,
`rub`, `eur`, `usd`, `gbp`, `jpy`, `uah`, `kzt`, `btc`, `grin`, `heart`,
`check`, …) are also recognized; unknown tokens are inserted verbatim (up to
64 bytes).

Emoji are rendered with the host UI stack and the system emoji font (Segoe UI
Emoji on Windows, Apple Color Emoji on macOS, Noto Color Emoji on Linux).

## Permissions

`vault_write` — inserting a symbol or emoji edits the active note.

## Install

Install from the official Milly catalog (Settings → Plugins) or copy this
folder to `<vault>/.milly/plugins/symbols.insert/`.

Requires Milly API v18 or newer (`api_version = 18`) for `command:<id>|<arg>`
scene-hit arguments.

## License

AGPL-3.0-only; see `LICENSE`.
