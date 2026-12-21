# Today panel

Opens a **Today** tab (command **Today: open dashboard**, also a ribbon
button) and renders the same dashboard inside fenced `today` blocks (`daily`
is an alias). The tab is opt-in with the plugin.

In the tab, the host adds an omnibox above the scene. Typing filters notes by
title or path and shows clickable results; `Enter` opens the first result.
The today card runs the built-in **Daily notes: open today** command instead
of duplicating note creation. The dashboard also has a `Refresh` hit, recent
notes, open tasks and a compact fenced-block mode for daily or home notes.

````markdown
```today
@title Today
@name Alex
@daily Daily notes/
@recent 5
@tasks 5
```
````

The panel shows:

- a greeting based on the local hour (or `@title`), the local date, and an
  optional `@name`;
- a clickable card for today's note (a note whose title or filename matches
  the local `YYYY-MM-DD` date, optionally under the `@daily` folder prefix);
- recently modified notes, sorted newest first, with clickable `open:` rows;
- open Markdown tasks, with today's tasks first and clickable `task:` rows.

## Directives

Optional lines starting with `@`:

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Large heading; by default the greeting is used when enabled |
| `@name <text>` | Add a name to the greeting (`Good morning, Alex`) |
| `@greeting true\|false` | Show the time-of-day greeting; default `true` |
| `@daily <prefix>` | Prefer/require a path prefix when finding today's note; `@folder` alias |
| `@recent <n>` | Recent note rows (0-10, default 5; `0` hides the section) |
| `@tasks <n>` | Open task rows (0-10, default 5; `0` hides the section) |

Lines starting with `//` or `#` are comments.

## Data and interaction

- Uses API v15: `ctx.today` (`YYYY-MM-DD`), `ctx.hour`, `ctx.query` in tab
  mode, `ctx.notes` with `modified_ms`, and `ctx.tasks` (requires
  `vault_read`).
- The tab emits `open:<path>` for recent notes and search results,
  `task:<path>|<line>` for undoable task toggles, `command:daily.open` for
  today's note card, and `refresh` to redraw the scene.
- The fenced block keeps `open:` hits and suggests the existing
  **Daily notes: open today** command when today's note is missing.
- Renders with neutral `Scene` tokens (`text`, `text-muted`, `surface`,
  `link`) so it follows light/dark/night and vault themes.

## Permissions

`vault_read` - required to read indexed note titles, modification times, and
open Markdown tasks.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/today.panel/`.

Requires Milly API v15 or newer (`api_version = 15`).

## License

AGPL-3.0-only; see `LICENSE`.
