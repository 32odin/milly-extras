# Chart blocks

Renders fenced `chart` blocks as bar, line and pie charts using the neutral
`Scene` API. Charts follow the active theme (light, dark, night and vault
themes), keep a hue-distinct series palette with at least 3:1 contrast on both
light and dark editor backgrounds, and scale down to compact/phone widths.

## Syntax

Optional directives start with `@`:

| Directive | Meaning |
| --- | --- |
| `@type bar` | Vertical bars (default); `column` is an alias |
| `@type line` | Line chart with point markers |
| `@type pie` | Pie chart with a legend; `donut`/`doughnut` are aliases |
| `@title ...` | Chart heading |
| `@height 240` | Scene height (160-360, default 220) |
| `@max 100` | Fixed Y-axis maximum instead of the data maximum |
| `@unit ...` | Reserved label (stored for future renderers) |

The remaining lines are data in any of these forms:

**CSV** (comma, semicolon or tab separated; optional `label,value` header):

````markdown
```chart
@type bar
@title Quarterly revenue
label,value
Jan,12
Feb,19
Mar,8
```
````

**JSON** (an array of `{"label": ..., "value": ...}` objects, an object map, or
an array of numbers):

````markdown
```chart
@type line
@title Weekly active notes
[{"label":"Mon","value":12},{"label":"Tue","value":18},{"label":"Wed","value":15}]
```
````

**Simple YAML-like lines** (`- label: X` with `value: N`, or `X: N`):

````markdown
```chart
@type pie
@title Time split
- label: Writing
  value: 55
- label: Reading
  value: 30
- label: Research
  value: 15
```
````

Invalid or missing data, unknown chart types and malformed JSON render a
readable muted hint inside the block instead of failing the note.

## Permissions

None. The plugin only renders fenced blocks and does not read notes, network or
vault files.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/chart.fence/`.

## License

AGPL-3.0-only; see `LICENSE`.
