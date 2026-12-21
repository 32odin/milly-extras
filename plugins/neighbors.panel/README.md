# Neighbors panel

Renders the active note's incoming and outgoing links as a compact, clickable
neighborhood inside a fenced `neighbors` block (`neighborhood` is an alias).

````markdown
```neighbors
@title Around this note
@direction all
@limit 20
@kind true
```
````

Each card shows the neighbor title, a source-type chip (`type`/`kind` from its
frontmatter, default `note`), a role chip (`parent` / `child` / `reference`)
and a muted path/target line. Resolved rows open the linked note on click;
unresolved outgoing links are shown muted without a link.

## Directives

Optional lines starting with `@`:

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; defaults to `Neighbors of <active note>` |
| `@direction all\|incoming\|outgoing` | Show incoming, outgoing or both sides; default `all` (`in`/`out` aliases) |
| `@role all\|parent\|child\|reference` | Filter by derived relation role; default `all` |
| `@search <text>` | Case-insensitive phrase filter over title, path, target, type and role; `@query` alias |
| `@limit <n>` | Maximum rows shown (1-30, default 20) |
| `@sort title\|role\|direction\|degree` | Row order; `degree` puts the most-linked neighbors first |
| `@kind true\|false` | Show the source-type chip; default `true` |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
appended to the search phrase.

## Typed roles

Roles are derived from frontmatter with the active note and each neighbor:

- **parent** - the active note names the neighbor in `parent`/`parents`/`up`,
  or the neighbor names the active note in `child`/`children`/`down`;
- **child** - the active note names the neighbor in `child`/`children`/`down`,
  or the neighbor names the active note in `parent`/`parents`/`up`;
- **reference** - any other link.

Field values may be wiki links (`"[[Parent|label]]"`) or plain note names,
either as text or as a YAML list. Links duplicated in the same direction are
collapsed into one row with an `xN` chip.

## Data and interaction

- Uses the active note's indexed backlinks and outgoing links from Milly API
  v10 (`ctx.links`, `ctx.document_path`); links are capped by the host link
  list limit (200) before the panel's `@limit` is applied.
- Clicking a resolved row emits an `open:<vault-relative-path>` scene hit; the
  editor opens the note through normal wiki-link resolution.
- Renders with neutral `Scene` tokens (`text`, `text-muted`, `accent`,
  `surface`) so it follows light/dark/night and vault themes.

## Permissions

`vault_read` - required to receive the active note's links and frontmatter
fields (`ctx.links`, `ctx.notes`).

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/neighbors.panel/`.

Requires Milly API v10 or newer (`api_version = 10`).

## License

AGPL-3.0-only; see `LICENSE`.
