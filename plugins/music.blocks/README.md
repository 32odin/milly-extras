# Music blocks

Renders music fenced blocks directly in Milly notes using the neutral `Scene`
API. Blocks follow the active theme (light, dark, night and vault themes) and
scale down to fit narrow editors and phone-width drawers.

Fences:

| Fence | Aliases | Content |
| --- | --- | --- |
| `tab` | `tabs`, `guitar` | Guitar/bass tabs, chord rows and lyrics |
| `chords` | `chord` | Chord diagrams and optional progression |
| `drums` | `drum` | Step-sequencer drum patterns |
| `score` | `staff` | Simple single-staff melody notation |

Shared directives (optional, any line starting with `@`):

- `@title <text>` - block heading
- `@artist <text>` - performer/composer shown in the subtitle
- `@tempo <number>` - shown as `Tempo <n> BPM`
- `@time <n/d>` - time signature (also draws the time signature in `score`)
- `@key <text>` - key label in the subtitle
- `@capo <number>` - capo fret in the subtitle
- `@tuning <text>` - tuning label in the subtitle
- `// ...` or `# ...` - comment line

## Guitar tabs

````markdown
```tab
@title Morning Light
@artist Example
@tempo 96
@time 4/4
@tuning E A D G B E

[Am]        [F]         [C]         [G]
e|--0--------1---------0---------0---|
B|--1--------1---------1---------1---|
G|--2--------2---------0---------0---|
D|--2--------3---------2---------2---|
A|--0--------3---------3---------3---|
E|-----------1---------0---------3---|
[Am]Morning [F]light, [C]open the [G]door
```

- A tab system is a group of consecutive lines formatted as `label|content|`.
  String labels are up to 4 characters (for example `e`, `B`, `G`, `D`, `A`,
  `E`, or `1`..`6`). `-` is a string spacer; digits are fret numbers and are
  drawn as a single token (`12` stays together); `|` draws a bar line.
- Chord rows use `[Name]` markers. A row with only markers and spaces aligns
  chords by their original column; a row with lyrics aligns chords over the
  text after markers are removed.
- Plain lines are rendered as lyrics/text and wrap to the block width.
- Up to 16 strings and 160 columns are shown per system; longer input is
  truncated with a muted notice.

## Chord diagrams

````markdown
```chords
@title Four chords
| Am | F | C | G |

Am: x02210
F: 133211
C: x32010
G: 320003
```

- Each chord definition is `Name: frets` (4-7 strings; use spaces for
  two-digit frets, for example `Am: x 0 2 2 1 0` or `D: x x 0 2 3 2`).
- `x` mutes a string, `0` marks an open string, digits 1-24 are frets.
  Diagrams automatically show a fret window (`3fr`, `5fr`, ...) when needed.
- Lines made of `| Am | F | C |` tokens render as an accent progression row.
- Invalid lines are kept as muted hints instead of failing the whole note.

## Drum patterns

````markdown
```drums
@title Basic groove
@tempo 100
@time 4/4
@steps 16

HH | x.x.x.x.x.x.x.x.
SD | ....X.......X...
BD | X.....x.X.....x.
```

- Rows are `Label | pattern`; whitespace and `|` in the pattern are ignored.
- `X`, `O`, `*` are accents (accent colour), `x`, `o`, `#`, `1` are normal
  hits, `g` is a ghost note, `.`, `-`, `_` are rests. Unknown characters are
  drawn as muted text instead of being dropped.
- `@steps` defaults to 16 and grows to fit the longest row; beat lines and
  numbers follow `@time` (default 4/4).

## Score

````markdown
```score
@title Ode to Joy (excerpt)
@tempo 120
@time 4/4
@clef treble
@key C

E4 E4 F4 G4 | G4 F4 E4 D4 | C4 C4 D4 E4 | E4:q D4:q D4:h |
```

- Notes: `<A-G><#|b|B><octave>`, for example `C4`, `F#4`, `Bb3`, `A5`.
- Optional duration after `:` or `/`: `1`/`w`, `2`/`h`, `4`/`q` (default),
  `8`/`e`, `16`/`s`; `R` is a rest (`R:q`).
- `|` draws a bar line; `||` draws a double bar line.
- `@clef bass` uses the bass staff; notes outside the staff get ledger lines.
- Long melodies wrap onto additional staff systems automatically.
- Invalid tokens are skipped and shown as muted notices.

## Permissions

None. The plugin only renders fenced blocks and does not read notes, network
or vault files.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/music.blocks/`.

## License

AGPL-3.0-only; see `LICENSE`.
