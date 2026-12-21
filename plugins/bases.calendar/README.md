# Bases: Calendar

Adds the `calendar` view type to `.base` files and fenced `base` blocks. Notes
with an ISO date property (`YYYY-MM-DD`) are placed on month grids, grouped by
year and month.

```yaml
properties:
  due: {}
  status: {}
views:
  - type: calendar
    date: due
    order: [file.name, status]
```

## View options

- `date` chooses the ISO date property (default: `date`, `due`, `created`,
  `updated` or `scheduled`, or the first property containing a date).
- `limit` caps the number of notes before grouping.
- Notes without a valid date are ignored by the grids. Dates are read from
  values starting with `YYYY-MM-DD`; month grids start on Monday and show up to
  four note titles per day.

The calendar renders with the neutral Scene API and theme tokens so it follows
light/dark/night, vault themes and compact widths. Creating or dragging events
needs a host API extension and is intentionally not faked by the view.

## Limits

The view lays out the notes of the active scope. Base `filters`, `formulas`,
`sort` and `summaries` are not evaluated inside plugin views yet.

To require the view in a shared base:

```yaml
requires:
  - id: bases.calendar
    version: ">=0.1"
```

## Permissions

`vault_read` - reads the notes of the current scope to place them on calendars.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/bases.calendar/`.

## License

AGPL-3.0-only; see `LICENSE`.
