# Gruvbox Light

Milly vault theme adapted from the **Gruvbox** theme for Obsidian
by insanum.

- Upstream: https://github.com/insanum/obsidian_gruvbox
- Upstream license: MIT (the original license is kept in `LICENSE`)
- Mode: `light`
- Palette basis: the Gruvbox light and dark palettes used by the Obsidian port, mapped onto Milly's 20 vault-theme colour tokens.

## Install

1. Copy this folder to `<vault>/.milly/themes/gruvbox-light/`.
2. Set `appearance.theme = "gruvbox-light"` in `<vault>/.milly/vault.toml`.
3. Milly watches `theme.toml` and applies the theme live.

## Limitations

Milly vault themes only recolour the supported semantic tokens
(`bg_canvas`, `editor_bg`, text, borders, accent, icons and the seven Markdown
highlight tones). Obsidian CSS snippets, Style Settings options, fonts,
spacing, translucency and custom callout art are not part of this port.
