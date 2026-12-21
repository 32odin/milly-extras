# Inbox panel

Renders a compact triage list of notes under `Inbox/` (or a custom folder)
from vault metadata and open tasks, with clickable actions for capture, tags,
moving/archiving and undo.

````markdown
```inbox
@title Triage
@folder Inbox
@tag reading
@status draft
@tags reading,review
@folders Projects,Archive
@archive Archive
@sort date
@limit 12
@hints true
@capture true
@undo true
```
````

`triage` is an alias for the same block. Each row shows the title, date,
frontmatter tags, status, open task count, path, optional link hints and action
chips.

## Directives

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `Inbox` |
| `@folder <path>` | Folder prefix to scan and capture folder; default `Inbox` |
| `@tag <tag>` | Only notes whose `tags`/`tag` field contains this tag (`#tag` accepted) |
| `@status <text>` | Only notes whose `status`/`state` field equals this value |
| `@search <text>` | Case-insensitive phrase filter over title, path, tags, status and source; `@query` alias |
| `@limit <n>` | Maximum rows shown (1-50, default 12) |
| `@sort date\|title` | Modified-date first (default) or alphabetical; `modified`/`name` aliases |
| `@hints true\|false` | Show up to two link hints per row; default `true` |
| `@tags <a,b>` | Per-row tag action chips (`+tag`) |
| `@folders <a,b>` | Per-row move action chips (`Move: folder`) |
| `@archive <folder>` | Per-row Archive action chip; default `Archive`, `off`/`none` disables |
| `@capture true\|false` | Show the `+ New capture` toolbar action; default `true` |
| `@undo true\|false` | Show the `Undo` toolbar action; default `true` |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
appended to the search phrase.

## Actions (API v12)

Clicking an action emits a host-handled scene hit; the Lua pack never writes
files directly and needs only `vault_read`:

- `open:<path>` opens the inbox note;
- `tag:<path>|<tag>` appends an inline `#tag` line once (frontmatter/code is
  not rewritten) and records a file-journal undo step;
- `move:<path>|<folder>` moves the note into a vault folder (creating it when
  needed, numbering name collisions and rewriting wiki links), records an undo
  step and runs through the normal history/watcher path;
- `Archive` uses `move:` with the `@archive` folder;
- `new:<folder>` creates a new note in the folder, reveals it and starts
  inline rename/typing;
- `undo:inbox` runs the shared file-undo journal (moves and tag edits are
  restored when unchanged).

Destination folders and tags are validated by the host: absolute paths,
parent escapes, `.milly` segments and invalid tag characters are rejected.

## Dates and link hints

- The row date uses the note's `created`/`date` frontmatter, then a
  `YYYY-MM-DD` prefix in the path, then the local date derived from
  `modified_ms` (API v11).
- Link hints are deterministic metadata suggestions: explicit
  `project`/`parent`/`links`/`related` fields resolved against indexed note
  titles first, otherwise other notes sharing a 4+ character word with the
  inbox title. The block suggests `[[Title]]` text; it does not edit the note.
- Capture new inbox notes through Milly's `milly://capture` link / browser
  extension (E4), which creates them under `Inbox/` with `title`, `source` and
  `created` frontmatter, or with `+ New capture`.

## Data and interaction

- Uses `ctx.notes` and `ctx.tasks` (API v9/v11, requires `vault_read`); note
  bodies are not read by the plugin.
- Rows with vault-relative paths emit `open:<path>` scene hits handled by the
  host's wiki-link resolver; action chips emit the triage hits above.
- Neutral `Scene` tokens (`text`, `text-muted`, `accent`, `surface`) follow
  light/dark/night and vault themes.

## Permissions

`vault_read` - required to receive indexed note titles/frontmatter and open
tasks. Actions are executed by the host after a user click.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/inbox.panel/`.

Requires Milly API v12 or newer (`api_version = 12`).

## License

AGPL-3.0-only; see `LICENSE`.
