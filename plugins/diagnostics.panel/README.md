# Diagnostics panel

Finds notes that share the same title and opens the matching notes from a
fenced `diagnostics` block (`duplicates` is an alias).

````markdown
```diagnostics
@title Duplicate names
@min 2
@limit 20
```
````

Groups are sorted by the number of matches (largest first), then by title.
Every path is clickable and opens the note in the editor through an `open:` hit.

## Directives

Optional lines starting with `@`:

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `Duplicate note names` |
| `@min <n>` | Minimum notes sharing a title (2-10, default 2) |
| `@limit <n>` | Maximum duplicate groups shown (1-50, default 20) |
| `@search <text>` | Case-insensitive phrase filter over title and paths; `@query` alias |
| `@case true\|false` | Group titles case-insensitively (default `true`); `@ignore_case` alias |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
appended to the search phrase. If no duplicate titles exist the block shows a
single muted "Every note title is unique in this scope." hint.

## Data and interaction

- Reads the frontmatter/title index from `ctx.notes` (API v10, requires
  `vault_read`); note bodies are not read by the plugin.
- Rows with vault-relative paths emit `open:<path>` scene hits handled by the
  host's normal wiki-link resolver.
- Uses neutral `Scene` tokens (`text`, `text-muted`, `accent`, `surface`) so it
  follows light/dark/night and vault themes.

## Permissions

`vault_read` - required to receive indexed note titles and paths (`ctx.notes`).

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/diagnostics.panel/`.

Requires Milly API v10 or newer (`api_version = 10`).

## License

AGPL-3.0-only; see `LICENSE`.
