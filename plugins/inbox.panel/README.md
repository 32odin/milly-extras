# Inbox panel

Renders a compact triage list of notes under `Inbox/` (or a custom folder)
from vault metadata and open tasks. Notes open on click through `open:` hits;
the block itself never modifies files.

````markdown
```inbox
@title Triage
@folder Inbox
@tag reading
@status draft
@sort date
@limit 12
@hints true
```
````

`triage` is an alias for the same block. Each row shows the title, date,
frontmatter tags, status, open task count, path and optional link hints.

## Directives

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `Inbox` |
| `@folder <path>` | Folder prefix to scan; default `Inbox` |
| `@tag <tag>` | Only notes whose `tags`/`tag` field contains this tag (`#tag` accepted) |
| `@status <text>` | Only notes whose `status`/`state` field equals this value |
| `@search <text>` | Case-insensitive phrase filter over title, path, tags, status and source; `@query` alias |
| `@limit <n>` | Maximum rows shown (1-50, default 12) |
| `@sort date\|title` | Modified-date first (default) or alphabetical; `modified`/`name` aliases |
| `@hints true\|false` | Show up to two link hints per row; default `true` |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
appended to the search phrase.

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
  `created` frontmatter.

## Data and interaction

- Uses `ctx.notes` and `ctx.tasks` (API v9/v11, requires `vault_read`); note
  bodies are not read by the plugin.
- Rows with vault-relative paths emit `open:<path>` scene hits handled by the
  host's wiki-link resolver.
- Neutral `Scene` tokens (`text`, `text-muted`, `accent`, `surface`) follow
  light/dark/night and vault themes.

## Limitations

The block is a read-only overview/triage list. Moving, tagging, archiving and
undoable edits need the interactive Inbox API follow-up; for now capture is
provided by `milly://capture` and edits happen in the opened note.

## Permissions

`vault_read` - required to receive indexed note titles/frontmatter, links and
open tasks.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/inbox.panel/`.

Requires Milly API v11 or newer (`api_version = 11`).

## License

AGPL-3.0-only; see `LICENSE`.
