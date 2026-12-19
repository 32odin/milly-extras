# Minimal Light

Milly vault theme adapted from the **Minimal** theme for Obsidian
by kepano.

- Upstream: https://github.com/kepano/obsidian-minimal
- Upstream license: MIT (the original license is kept in `LICENSE`)
- Mode: `light`
- Palette basis: the default Minimal light/dark palette (neutral base plus the muted blue-grey accent), mapped onto Milly's 20 vault-theme colour tokens.

## Install

1. Copy this folder to `<vault>/.milly/themes/minimal-light/`.
2. Set `appearance.theme = "minimal-light"` in `<vault>/.milly/vault.toml`.
3. Milly watches `theme.toml` and applies the theme live.

## Limitations

Milly vault themes only recolour the supported semantic tokens
(`bg_canvas`, `editor_bg`, text, borders, accent, icons and the seven Markdown
highlight tones). Obsidian CSS snippets, Style Settings options, fonts,
spacing, translucency and custom callout art are not part of this port.
