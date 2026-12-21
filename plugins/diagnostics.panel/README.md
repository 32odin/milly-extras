# Diagnostics panel

Finds notes that share the same title, diagnoses the active note's wikilinks,
and opens matching notes from fenced blocks:

- `diagnostics` / `duplicates` - duplicate note names across the vault;
- `wikilinks` / `linkcheck` - incoming, outgoing and unresolved links of the
  active note.

````markdown
```diagnostics
@title Duplicate names
@min 2
@limit 20
```

```wikilinks
@title Link health
@direction all
@limit 20
```
````

## Duplicate names

Groups are sorted by the number of matches (largest first), then by title.
Every path is clickable and opens the note in the editor through an `open:` hit.

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `Duplicate note names` |
| `@min <n>` | Minimum notes sharing a title (2-10, default 2) |
| `@limit <n>` | Maximum duplicate groups shown (1-50, default 20) |
| `@search <text>` | Case-insensitive phrase filter over title and paths; `@query` alias |
| `@case true\|false` | Group titles case-insensitively (default `true`); `@ignore_case` alias |

If no duplicate titles exist the block shows a single muted "Every note title
is unique in this scope." hint.

## Wikilink diagnostics

The panel lists the active note's links from `ctx.links`, collapses repeated
targets into one row with an `xN` chip, and puts unresolved outgoing targets
first. The summary line shows total link count, incoming, outgoing and
unresolved counts.

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `Wikilink diagnostics` |
| `@direction all\|incoming\|outgoing` | Show both sides or one side; default `all` (`in`/`out` aliases) |
| `@unresolved true\|false` | Show only unresolved outgoing targets when `true`; default `false` |
| `@filter all\|unresolved` | Same filter in named form (`@only` alias; `broken` accepted) |
| `@search <text>` | Case-insensitive phrase filter over title, path and target; `@query` alias |
| `@limit <n>` | Maximum rows shown (1-50, default 20) |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
appended to the search phrase. When the filter matches nothing the panel shows
"All wikilinks resolve." for an unresolved-only view, otherwise "No wikilinks
match this filter."

## Data and interaction

- Duplicate names read the frontmatter/title index from `ctx.notes`; link
  diagnostics read only the active note's indexed backlinks and outgoing links
  from `ctx.links` (API v10, requires `vault_read`). Note bodies are not read
  by the plugin.
- Resolved rows with vault-relative paths emit `open:<path>` scene hits handled
  by the host's normal wiki-link resolver. Unresolved outgoing rows are muted
  and not clickable.
- Uses neutral `Scene` tokens (`text`, `text-muted`, `accent`, `surface`) so it
  follows light/dark/night and vault themes.

## Permissions

`vault_read` - required to receive indexed note titles/paths (`ctx.notes`) and
the active note's links (`ctx.links`).

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/diagnostics.panel/`.

Requires Milly API v10 or newer (`api_version = 10`).

## License

AGPL-3.0-only; see `LICENSE`.
