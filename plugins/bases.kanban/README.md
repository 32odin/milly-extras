# Bases: Kanban

Adds the `kanban` view type to `.base` files and fenced `base` blocks. Notes are
grouped into columns by a property value, with compact cards inside each column.

```yaml
properties:
  status: {}
  due: {}
views:
  - type: kanban
    groupBy: status
    order: [file.name, due]
```

## View options

- `groupBy` sets the grouping property (a property name, an inline
  `{ property: status }` mapping, or a nested `property: status` mapping); it
  defaults to `status`. Missing or empty values go to a final **No value**
  column. Columns wrap into rows on narrow widths and each column shows up to
  eight cards plus a `+N more` line.
- `order` (or top-level `properties`) chooses the extra properties shown on
  each card (up to two); `file.name` is the card title.
- `limit` caps the number of cards before grouping.

The board renders with the neutral Scene API and theme tokens so it follows
light/dark/night, vault themes and compact widths. Dragging cards between
columns needs a host API extension and is intentionally not faked by the view.

## Limits

The board lays out the notes of the active scope. Base `filters`, `formulas`,
`sort` and `summaries` are not evaluated inside plugin views yet.

To require the view in a shared base:

```yaml
requires:
  - id: bases.kanban
    version: ">=0.1"
```

## Permissions

`vault_read` - reads the notes of the current scope to build the board.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/bases.kanban/`.

## License

AGPL-3.0-only; see `LICENSE`.
