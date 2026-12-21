# FSRS cards panel

Reviews Markdown flashcard notes with an FSRS scheduler inside a fenced
`fsrs` block (`cards` and `flashcards` are aliases).

````markdown
```fsrs
@title Today's cards
@deck Spanish
@tag review
@limit 10
@new-limit 5
@answer true
@undo true
```
````

Cards are ordinary Markdown notes with frontmatter:

```markdown
---
fsrs: true
deck: Spanish
front: "What is the past tense of go?"
back: "went"
due: 2026-12-21
state: review
stability: 3.5
difficulty: 5.2
reps: 2
lapses: 0
last_review: 2026-12-18
---

Optional extra context in the note body.
```

`fsrs: true`, `card: true`, `flashcard: true`, `type: card` or a non-empty
`deck` property marks a note as a card. `front`/`question` defaults to the
note title; `back`/`answer` is shown when `@answer` is on.

## Directives

| Directive | Meaning |
| --- | --- |
| `@title <text>` | Panel heading; default `FSRS cards` |
| `@deck <name>` | Only cards in this deck (case-insensitive) |
| `@tag <tag>` | Only cards whose `tags`/`tag` field contains this tag |
| `@search <text>` | Case-insensitive phrase filter over front/back/deck/path/state; `@query` alias |
| `@limit <n>` | Maximum cards in today's review queue (1-50, default 10) |
| `@new-limit <n>` | Maximum new cards in the queue (0-50, default 5) |
| `@answer true\|false` | Show the back/answer text on each card; default `true` |
| `@undo true\|false` | Show the Undo toolbar action; default `true` |

Lines starting with `//` or `#` are comments. Bare non-directive lines append
to the search phrase.

## Reviewing

- The queue lists due reviews first (earliest `due` first), then new cards up
  to `@new-limit`, capped by `@limit`. Cards with `last_review` today count as
  reviewed and are not queued again the same day.
- Four action chips emit `review:<path>|<again|hard|good|easy>` hits. The host
  computes the next FSRS state and writes `due`, `state`, `stability`,
  `difficulty`, `reps`, `lapses` and `last_review` back into the card's
  frontmatter, recording a file-undo step.
- Clicking the card row emits `open:<path>` and opens the note itself for
  details/editing.
- `Undo` emits `undo:fsrs` to restore the last moved/tagged/reviewed file from
  the shared journal.
- The summary line shows total matching cards, due/new counts and how many
  were reviewed today.

## Data and safety

- Uses `ctx.notes` and `ctx.today` (API v13); requires `vault_read`. Cards stay
  plain `.md` files and schedule fields travel with the vault; no network or
  secrets are used.
- The Lua pack never writes files directly; review actions are host-validated
  and journaled.

## Install

Install from the official Milly catalog (Settings -> Plugins) or copy this
folder to `<vault>/.milly/plugins/fsrs.panel/`.

Requires Milly API v13 or newer (`api_version = 13`).

## License

AGPL-3.0-only; see `LICENSE`.
