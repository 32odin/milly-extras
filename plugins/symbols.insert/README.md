# Symbols picker

Adds a compact **⌀ Symbols** ribbon button that opens a tabbed grid for
inserting special characters at the caret (degree, diameter, currencies,
math operators and common punctuation).

The plugin is opt-in: enable it in **Settings → Plugins** and the button
appears in the title bar. Clicking a symbol closes the card and inserts it
into the active note through the normal editor undo path.

## Tabs

- **Favorites** — glyphs from the `Favorite symbols` plugin setting.
- **Recent** — the last symbols inserted in this session (newest first,
  up to 12; the list resets when Milly restarts or the plugin reloads).
- **All** — the classic symbol set, including `°`, `⌀`, `Ø`, `ø`, `±`, `×`,
  `÷`, `≈`, `≠`, `≤`, `≥`, `√`, `∞`, `µ`, `Ω`, `²`, `³`, `‰`, `π`, `∑`, `∫`,
  `₽`, `€`, `$`, `£`, `¥`, `₴`, `₸`, `₿`, `№`, arrows and typographic signs.

## Favorites

Open **Settings → Plugins → Symbols picker** and edit **Favorite symbols**.
Enter glyphs or catalog names separated by spaces or commas:

```text
° ⌀ ₽ euro
```

The default is `° ⌀ ₽`. Supported names are the symbol ids and short aliases
(`deg`, `diam`, `pm`, `rub`, `eur`, `usd`, `gbp`, `jpy`, `uah`, `kzt`,
`btc`). Unknown tokens are ignored.

## Permissions

`vault_write` — inserting a symbol edits the active note.

## Install

Install from the official Milly catalog (Settings → Plugins) or copy this
folder to `<vault>/.milly/plugins/symbols.insert/`.

Requires Milly API v5 or newer (`api_version = 5`).

## License

AGPL-3.0-only; see `LICENSE`.
