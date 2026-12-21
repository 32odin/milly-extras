# Bases: Cards

Adds the `cards` view type to `.base` files and fenced `base` blocks. Notes are
shown as a responsive grid of cards with their title and properties.

```yaml
properties:
  rating: {}
  status: {}
views:
  - type: cards
    order: [file.name, status, rating]
    limit: 30
```

## View options

- `order` (or top-level `properties`) chooses the properties shown on each card;
  `file.name` is the card title. Without `order`/`properties` up to four
  frontmatter fields are shown.
- `cardWidth` sets the preferred card width (120-480, default 210).
- `limit` caps the number of cards.

The view renders with the neutral Scene API and theme tokens (`text`,
`text-muted`, `accent`, `surface`), so it follows light/dark/night, vault
themes and compact widths. Clicking a card is not interactive yet; drag and
drop needs a host API extension.

## Limits

The view lays out the notes of the active scope. Base `filters`, `formulas`,
`sort` and `summaries` are not evaluated inside plugin views yet.

To require the view in a shared base:

```yaml
requires:
  - id: bases.cards
    version: ">=0.1"
```

## Permissions

`vault_read` - reads the notes of the current scope to draw the cards.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/bases.cards/`.

## License

AGPL-3.0-only; see `LICENSE`.
