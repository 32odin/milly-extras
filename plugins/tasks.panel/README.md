# Task panel

Renders Markdown tasks (`- [ ]` / `- [x]`) from the active vault as an
interactive checklist inside a fenced `tasks` block. Checkboxes are clickable:
the host toggles the matching source line through its normal task-edit path.

````markdown
```tasks
@title My tasks
@status open
@path Projects/
@limit 25
```
````

`task` is accepted as an alias fence name.

## Directives

Optional lines starting with `@`:

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading |
| `@status open\|done\|all` | Filter by completion; default `open` (`todo`, `closed` are aliases) |
| `@path <text>` | Case-insensitive filter on the note path/title; `@folder` is an alias |
| `@search <text>` | Case-insensitive phrase filter over path, title and task text; `@query` is an alias |
| `@limit <n>` | Maximum rows shown (1-200, default 50) |
| `@group true\|false` | Group rows under note headings; default `true` |
| `@sort note\|text\|status` | Row order; default `note` (path, then line) |

Lines starting with `//` or `#` are comments. Bare non-directive lines are
treated as additional search text.

## Data and interaction

- Tasks come from Milly's Markdown index for the active scope, so checkboxes
  inside fenced code blocks and frontmatter are ignored and ordinary
  `- [ ]` / `- [x]` items are listed with their note path and line.
- The panel follows light/dark/night and vault themes through the neutral
  `Scene` tokens.
- Clicking a checkbox emits a `task:<path>|<line>` scene hit. The host applies
  the existing undoable task toggle to that Markdown line; the plugin never
  edits files directly.
- The host supplies up to the indexed Dataview task limit (500 tasks) per
  block; the `@limit` option further narrows what is drawn.

## Permissions

`vault_read` - required to receive indexed Markdown tasks in `ctx.tasks`.
Toggling a checkbox is a user click handled by the host UI.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/tasks.panel/`.

Requires Milly API v9 or newer (`api_version = 9`).

## License

AGPL-3.0-only; see `LICENSE`.
