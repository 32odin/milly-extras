# Today panel

Renders a compact Today dashboard inside a fenced `today` block (`daily` is
an alias). It is meant for a daily note or a home note page.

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

- Uses API v11: `ctx.today` (`YYYY-MM-DD`), `ctx.hour`, `ctx.notes` with
  `modified_ms`, and `ctx.tasks` (requires `vault_read`).
- Clicking today's note or a recent note emits `open:<path>`; clicking an open
  task emits `task:<path>|<line>` and toggles the source line through the
  host's undoable task edit.
- If the daily note has not been created yet, the panel suggests using the
  existing **Daily notes: open today** command.
- Renders with neutral `Scene` tokens (`text`, `text-muted`, `surface`) so it
  follows light/dark/night and vault themes.

## Permissions

`vault_read` - required to read indexed note titles, modification times, and
open Markdown tasks.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/today.panel/`.

Requires Milly API v11 or newer (`api_version = 11`).

## License

AGPL-3.0-only; see `LICENSE`.
