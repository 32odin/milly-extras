-- Insert special symbols and emoji at the caret: favorites, session recents,
-- the classic symbol grid and a curated emoji grid.

local FAVORITES_KEY = "symbols.favorites"
local DEFAULT_FAVORITES = "° ⌀ ₽"
local RECENT_LIMIT = 12
local CUSTOM_TOKEN_LIMIT = 64

local WIDTH = 396
local PAD = 8
local COLUMNS = 6
local CELL_W = 60
local CELL_H = 48
local GAP = 4

-- BEGIN SHARED STDLIB (generated from scripts/stdlib.lua by scripts/sync_stdlib.py; do not edit)
-- Shared helper library for milly-extras Lua packs.
-- Generated into each plugin main.lua by scripts/sync_stdlib.py; edit here only.
-- Keep this file self-contained and dependency-free: Milly disables require.

local function utf8_chars(value)
  local chars = {}
  local i = 1
  local len = #value
  while i <= len do
    local byte = value:byte(i)
    local step = 1
    if byte >= 240 then
      step = 4
    elseif byte >= 224 then
      step = 3
    elseif byte >= 192 then
      step = 2
    end
    chars[#chars + 1] = value:sub(i, i + step - 1)
    i = i + step
  end
  return chars
end

local function utf8_len(value)
  local count = 0
  for i = 1, #value do
    local byte = value:byte(i)
    if byte < 128 or byte >= 192 then
      count = count + 1
    end
  end
  return count
end

local function trim(value)
  if type(value) ~= "string" then
    return ""
  end
  local text = value:gsub("^%s+", "")
  return (text:gsub("%s+$", ""))
end

local function clamp(value, low, high)
  if value < low then
    return low
  end
  if value > high then
    return high
  end
  return value
end

-- Average glyph width in ems. Cards/panels use 0.56; chart uses 0.58 and
-- music blocks 0.62 to match their layout grids, so callers may override it.
local function est_width(value, size, factor)
  return utf8_len(value) * size * (factor or 0.56)
end

local function fit_text(value, max_chars)
  value = tostring(value or "")
  local chars = utf8_chars(value)
  if #chars <= max_chars then
    return value
  end
  if max_chars <= 1 then
    return "…"
  end
  local out = {}
  for i = 1, max_chars - 1 do
    out[i] = chars[i]
  end
  return table.concat(out) .. "…"
end

local function fit_text_width(value, size, max_width, factor)
  value = tostring(value or "")
  local unit = factor or 0.56
  if est_width(value, size, unit) <= max_width then
    return value
  end
  local chars = utf8_chars(value)
  local limit = math.max(1, math.floor(max_width / (size * unit)))
  if #chars <= limit then
    return value
  end
  if limit <= 1 then
    return "…"
  end
  return table.concat(chars, "", 1, limit - 1) .. "…"
end

local function split_lines(body)
  local lines = {}
  local text = (body or "") .. "\n"
  for line in text:gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  return lines
end

local function page_target(target)
  if type(target) == "table" and target.items then
    return target.items, target
  end
  return target, nil
end

local function add_text(target, value, x, y, size, color)
  if value == nil or value == "" then
    return
  end
  local items, page = page_target(target)
  size = size or (page and page.base)
  local text = tostring(value)
  items[#items + 1] = {
    text = text,
    x = x,
    y = y,
    size = size,
    color = color or "text",
  }
  if page and page.max_x then
    local factor = page.text_factor or 0.56
    page.max_x = math.max(page.max_x, x + est_width(text, size, factor))
  end
end

local function add_rect(target, x, y, w, h, radius, fill, stroke, stroke_width)
  local items, page = page_target(target)
  local rect = { x = x, y = y, w = w, h = h }
  if radius then
    rect.radius = radius
  end
  if fill then
    rect.fill = fill
  end
  if stroke then
    rect.stroke = stroke
    rect.stroke_width = stroke_width or 1
  end
  items[#items + 1] = { rect = rect }
  if page and page.max_x then
    page.max_x = math.max(page.max_x, x + w)
  end
end
-- END SHARED STDLIB

local SYMBOLS = {
  { id = "degree", glyph = "°", label = "Degree" },
  { id = "diameter", glyph = "⌀", label = "Diameter" },
  { id = "diameter_o", glyph = "Ø", label = "O slash" },
  { id = "oslash", glyph = "ø", label = "o slash" },
  { id = "plus_minus", glyph = "±", label = "Plus/minus" },
  { id = "multiply", glyph = "×", label = "Multiply" },
  { id = "divide", glyph = "÷", label = "Divide" },
  { id = "minus", glyph = "−", label = "Minus" },
  { id = "approx", glyph = "≈", label = "Approx" },
  { id = "not_equal", glyph = "≠", label = "Not equal" },
  { id = "less_equal", glyph = "≤", label = "Less/equal" },
  { id = "greater_equal", glyph = "≥", label = "Greater/equal" },
  { id = "sqrt", glyph = "√", label = "Sqrt" },
  { id = "infinity", glyph = "∞", label = "Infinity" },
  { id = "micro", glyph = "µ", label = "Micro" },
  { id = "ohm", glyph = "Ω", label = "Ohm" },
  { id = "superscript_two", glyph = "²", label = "Squared" },
  { id = "superscript_three", glyph = "³", label = "Cubed" },
  { id = "permille", glyph = "‰", label = "Permille" },
  { id = "middle_dot", glyph = "·", label = "Middle dot" },
  { id = "angle", glyph = "∠", label = "Angle" },
  { id = "pi", glyph = "π", label = "Pi" },
  { id = "sum", glyph = "∑", label = "Sum" },
  { id = "integral", glyph = "∫", label = "Integral" },
  { id = "ruble", glyph = "₽", label = "Ruble" },
  { id = "euro", glyph = "€", label = "Euro" },
  { id = "dollar", glyph = "$", label = "Dollar" },
  { id = "pound", glyph = "£", label = "Pound" },
  { id = "yen", glyph = "¥", label = "Yen" },
  { id = "hryvnia", glyph = "₴", label = "Hryvnia" },
  { id = "tenge", glyph = "₸", label = "Tenge" },
  { id = "bitcoin", glyph = "₿", label = "Bitcoin" },
  { id = "arrow_right", glyph = "→", label = "Right" },
  { id = "arrow_left", glyph = "←", label = "Left" },
  { id = "arrow_up", glyph = "↑", label = "Up" },
  { id = "arrow_down", glyph = "↓", label = "Down" },
  { id = "arrow_both", glyph = "↔", label = "Both" },
  { id = "arrow_double", glyph = "⇒", label = "Implies" },
  { id = "numero", glyph = "№", label = "Number" },
  { id = "em_dash", glyph = "—", label = "Em dash" },
  { id = "en_dash", glyph = "–", label = "En dash" },
  { id = "ellipsis", glyph = "…", label = "Ellipsis" },
  { id = "bullet", glyph = "•", label = "Bullet" },
  { id = "copyright", glyph = "©", label = "Copyright" },
  { id = "registered", glyph = "®", label = "Registered" },
  { id = "trademark", glyph = "™", label = "Trademark" },
  { id = "quote_left", glyph = "«", label = "Open quote" },
  { id = "quote_right", glyph = "»", label = "Close quote" },
}

local EMOJIS = {
  { id = "grin", glyph = "😀", label = "Grin" },
  { id = "joy", glyph = "😂", label = "Tears of joy" },
  { id = "smile", glyph = "😊", label = "Smile" },
  { id = "heart_eyes", glyph = "😍", label = "Heart eyes" },
  { id = "cool", glyph = "😎", label = "Cool" },
  { id = "thinking", glyph = "🤔", label = "Thinking" },
  { id = "wink", glyph = "😉", label = "Wink" },
  { id = "cry", glyph = "😭", label = "Crying" },
  { id = "angry", glyph = "😡", label = "Angry" },
  { id = "sleeping", glyph = "😴", label = "Sleeping" },
  { id = "mind_blown", glyph = "🤯", label = "Mind blown" },
  { id = "party_face", glyph = "🥳", label = "Party" },
  { id = "thumbs_up", glyph = "👍", label = "Thumbs up" },
  { id = "thumbs_down", glyph = "👎", label = "Thumbs down" },
  { id = "ok_hand", glyph = "👌", label = "OK" },
  { id = "thanks", glyph = "🙏", label = "Thanks" },
  { id = "clap", glyph = "👏", label = "Clap" },
  { id = "handshake", glyph = "🤝", label = "Handshake" },
  { id = "muscle", glyph = "💪", label = "Muscle" },
  { id = "eyes", glyph = "👀", label = "Eyes" },
  { id = "victory", glyph = "✌️", label = "Victory" },
  { id = "heart", glyph = "❤️", label = "Heart" },
  { id = "broken_heart", glyph = "💔", label = "Broken heart" },
  { id = "fire", glyph = "🔥", label = "Fire" },
  { id = "star", glyph = "⭐", label = "Star" },
  { id = "sparkles", glyph = "✨", label = "Sparkles" },
  { id = "check", glyph = "✅", label = "Check" },
  { id = "cross", glyph = "❌", label = "Cross" },
  { id = "warning", glyph = "⚠️", label = "Warning" },
  { id = "exclamation", glyph = "❗", label = "Exclamation" },
  { id = "question", glyph = "❓", label = "Question" },
  { id = "idea", glyph = "💡", label = "Idea" },
  { id = "pin", glyph = "📌", label = "Pin" },
  { id = "memo", glyph = "📝", label = "Memo" },
  { id = "calendar", glyph = "📅", label = "Calendar" },
  { id = "alarm", glyph = "⏰", label = "Alarm" },
  { id = "celebrate", glyph = "🎉", label = "Celebrate" },
  { id = "rocket", glyph = "🚀", label = "Rocket" },
  { id = "target", glyph = "🎯", label = "Target" },
  { id = "link", glyph = "🔗", label = "Link" },
  { id = "paperclip", glyph = "📎", label = "Paperclip" },
  { id = "coffee", glyph = "☕", label = "Coffee" },
  { id = "sun", glyph = "☀️", label = "Sun" },
  { id = "moon", glyph = "🌙", label = "Moon" },
  { id = "snowflake", glyph = "❄️", label = "Snowflake" },
  { id = "music", glyph = "🎵", label = "Music" },
  { id = "camera", glyph = "📷", label = "Camera" },
  { id = "laptop", glyph = "💻", label = "Laptop" },
}

local BY_GLYPH = {}
local BY_TOKEN = {}
local ALIASES = {
  deg = "degree",
  diam = "diameter",
  pm = "plus_minus",
  rub = "ruble",
  eur = "euro",
  usd = "dollar",
  gbp = "pound",
  jpy = "yen",
  uah = "hryvnia",
  kzt = "tenge",
  btc = "bitcoin",
  emoji_grin = "grin",
  emoji_heart = "heart",
  emoji_check = "check",
}
for _, catalog in ipairs({ SYMBOLS, EMOJIS }) do
  for _, symbol in ipairs(catalog) do
    BY_GLYPH[symbol.glyph] = symbol
    BY_TOKEN[symbol.id] = symbol
  end
end
for alias, id in pairs(ALIASES) do
  BY_TOKEN[alias] = BY_TOKEN[id]
end

local state = {
  tab = "symbols",
  recent = {},
}

milly.setting(FAVORITES_KEY, "Favorite symbols", DEFAULT_FAVORITES, {
  description = "Glyphs, emoji or names separated by spaces, e.g. ° ⌀ ₽ 😀 ✓",
  group = "Symbols",
  order = 10,
})

local function symbol_for_token(token)
  local exact = BY_GLYPH[token]
  if exact then
    return exact
  end
  return BY_TOKEN[string.lower(token)]
end

local function favorite_symbols(ctx)
  local raw = ctx and ctx.settings and ctx.settings[FAVORITES_KEY]
  if raw == nil then
    raw = DEFAULT_FAVORITES
  end
  local result = {}
  local seen = {}
  for token in tostring(raw):gmatch("[^%s,;]+") do
    local symbol = symbol_for_token(token)
    if not symbol and #token <= CUSTOM_TOKEN_LIMIT then
      symbol = { id = token, glyph = token, label = "" }
    end
    if symbol and not seen[symbol.glyph] then
      seen[symbol.glyph] = true
      result[#result + 1] = symbol
    end
  end
  return result
end

local function recent_symbols()
  local result = {}
  for _, glyph in ipairs(state.recent) do
    local symbol = BY_GLYPH[glyph] or { id = glyph, glyph = glyph, label = "" }
    result[#result + 1] = symbol
  end
  return result
end

local function remember(glyph)
  local next_recent = { glyph }
  for _, known in ipairs(state.recent) do
    if known ~= glyph and #next_recent < RECENT_LIMIT then
      next_recent[#next_recent + 1] = known
    end
  end
  state.recent = next_recent
end

local function tab_symbols(ctx, tab)
  if tab == "favorites" then
    return favorite_symbols(ctx)
  elseif tab == "recent" then
    return recent_symbols()
  elseif tab == "emoji" then
    return EMOJIS
  end
  return SYMBOLS
end

local function empty_hint(tab)
  if tab == "favorites" then
    return "No favorites yet. Add glyphs in Settings → Plugins → Symbols."
  elseif tab == "recent" then
    return "Recent symbols will appear here after you insert one."
  end
  return "No symbols available."
end

local function is_tab(tab)
  return tab == "favorites" or tab == "recent" or tab == "symbols" or tab == "emoji"
end

local function render(ctx, tab)
  if not is_tab(tab) then
    tab = "symbols"
  end
  state.tab = tab
  local base = clamp(tonumber(ctx and ctx.font_size) or 14, 10, 18)
  local scene = {}
  local hits = {}
  local y = PAD

  add_text(scene, "Symbols & emoji", PAD, y, base + 4, "text")
  y = y + (base + 4) * 1.4

  local tabs = {
    { id = "favorites", label = "Favorites" },
    { id = "recent", label = "Recent" },
    { id = "symbols", label = "Symbols" },
    { id = "emoji", label = "Emoji" },
  }
  local tab_gap = 4
  local tab_w = (WIDTH - PAD * 2 - tab_gap * (#tabs - 1)) / #tabs
  local tab_h = 26
  local label_size = math.max(10, base - 2)
  for index, item in ipairs(tabs) do
    local x = PAD + (index - 1) * (tab_w + tab_gap)
    local active = item.id == tab
    add_rect(
      scene,
      x,
      y,
      tab_w,
      tab_h,
      6,
      active and "surface" or "surface-subtle",
      active and "accent" or "border-subtle",
      1
    )
    local label_w = est_width(item.label, label_size)
    add_text(
      scene,
      item.label,
      x + (tab_w - label_w) / 2,
      y + 6,
      label_size,
      active and "text" or "text-muted"
    )
    hits[#hits + 1] = {
      id = "command:symbols.tab." .. item.id,
      x = x,
      y = y,
      w = tab_w,
      h = tab_h,
    }
  end
  y = y + tab_h + 10

  local symbols = tab_symbols(ctx, tab)
  if #symbols == 0 then
    add_text(
      scene,
      fit_text_width(empty_hint(tab), base - 1, WIDTH - PAD * 2),
      PAD,
      y + 8,
      math.max(10, base - 1),
      "text-muted"
    )
    scene.hits = hits
    return { scene = scene }
  end

  for index, symbol in ipairs(symbols) do
    local column = (index - 1) % COLUMNS
    local row = math.floor((index - 1) / COLUMNS)
    local x = PAD + column * (CELL_W + GAP)
    local top = y + row * (CELL_H + GAP)
    add_rect(scene, x, top, CELL_W, CELL_H, 6, "surface", "border-subtle", 1)
    local glyph_size = 20
    local glyph_w = est_width(symbol.glyph, glyph_size)
    add_text(
      scene,
      symbol.glyph,
      x + math.max(4, (CELL_W - glyph_w) / 2),
      top + 4,
      glyph_size,
      "text"
    )
    if symbol.label ~= "" then
      local label = fit_text_width(symbol.label, 9, CELL_W - 8)
      local label_w = est_width(label, 9)
      add_text(
        scene,
        label,
        x + math.max(3, (CELL_W - label_w) / 2),
        top + 31,
        9,
        "text-muted"
      )
    end
    hits[#hits + 1] = {
      id = "command:symbols.insert|" .. symbol.glyph,
      x = x,
      y = top,
      w = CELL_W,
      h = CELL_H,
    }
  end
  scene.hits = hits
  return { scene = scene }
end

local function has_note(ctx)
  return ctx and ctx.note_path ~= nil
end

local function register_tab(tab)
  milly.command("symbols.tab." .. tab, "Symbols: " .. tab, function(ctx)
    return render(ctx, tab)
  end, {
    menus = {},
    check = has_note,
  })
end

register_tab("favorites")
register_tab("recent")
register_tab("symbols")
register_tab("emoji")

milly.command("symbols.open", "⌀ Symbols", function(ctx)
  return render(ctx, state.tab)
end, {
  ribbon = true,
  menus = {},
  check = has_note,
})

milly.command("symbols.insert", "Symbols: insert", function(ctx)
  local glyph = ctx and ctx.args and ctx.args.value
  if type(glyph) ~= "string" or glyph == "" then
    return {}
  end
  remember(glyph)
  return { insert = glyph }
end, {
  menus = {},
  check = has_note,
})
