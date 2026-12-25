-- Music blocks: fenced ```tab, ```chords, ```drums and ```score renderers.
-- Everything is drawn with the neutral Scene API and theme tokens, so blocks
-- follow light/dark/night themes and scale down to compact/phone widths.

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

local WIDTH_FACTOR = 0.62

local function new_page(ctx)
  local base = tonumber(ctx.font_size) or 14
  base = clamp(base, 10, 18)
  local available = tonumber(ctx.width) or 480
  local width = clamp(available, 320, 640)
  return {
    items = {},
    base = base,
    left = 4,
    right = width - 4,
    width = width - 8,
    y = 4,
    max_x = width,
    text_factor = WIDTH_FACTOR,
  }
end

local function add_line(page, x1, y1, x2, y2, color, width)
  page.max_x = math.max(page.max_x, x1, x2)
  page.items[#page.items + 1] = {
    line = {
      x1 = x1,
      y1 = y1,
      x2 = x2,
      y2 = y2,
      color = color or "text-muted",
      width = width or 1,
    },
  }
end

local function add_ellipse(page, cx, cy, rx, ry, fill, stroke, stroke_width, angle)
  local k = 0.5522847498307936
  local ca = math.cos(angle or 0)
  local sa = math.sin(angle or 0)
  local function point(x, y)
    return cx + x * ca - y * sa, cy + x * sa + y * ca
  end
  local function cubic(x1, y1, x2, y2, x3, y3)
    local ax, ay = point(x1, y1)
    local bx, by = point(x2, y2)
    local dx, dy = point(x3, y3)
    return { cubic = { ax, ay, bx, by, dx, dy } }
  end
  local sx, sy = point(rx, 0)
  local segments = {
    { move = { sx, sy } },
    cubic(rx, k * ry, k * rx, ry, 0, ry),
    cubic(-k * rx, ry, -rx, k * ry, -rx, 0),
    cubic(-rx, -k * ry, -k * rx, -ry, 0, -ry),
    cubic(k * rx, -ry, rx, -k * ry, rx, 0),
    { close = true },
  }
  local path = { segments = segments }
  if fill then
    path.fill = fill
  end
  if stroke then
    path.stroke = stroke
    path.stroke_width = stroke_width or 1
  end
  page.max_x = math.max(page.max_x, cx + rx)
  page.items[#page.items + 1] = { path = path }
end

local function add_cubic_path(page, segments, fill, stroke, stroke_width)
  local path = { segments = segments }
  if fill then
    path.fill = fill
  end
  if stroke then
    path.stroke = stroke
    path.stroke_width = stroke_width or 1
  end
  page.items[#page.items + 1] = { path = path }
end

local function wrap_lines(value, size, max_width)
  local result = {}
  local current = ""
  for word in value:gmatch("%S+") do
    local candidate = current == "" and word or (current .. " " .. word)
    if current ~= "" and est_width(candidate, size, WIDTH_FACTOR) > max_width then
      result[#result + 1] = current
      current = word
    else
      current = candidate
    end
  end
  if current ~= "" then
    result[#result + 1] = current
  end
  return result
end

local function add_wrapped(page, value, x, y, size, color, max_width)
  for _, line in ipairs(wrap_lines(value, size, max_width)) do
    add_text(page, line, x, y, size, color)
    y = y + size * 1.38
  end
  return y
end

local function parse_block(lines)
  local directives = {}
  local content = {}
  for _, raw in ipairs(lines) do
    local line = raw:gsub("\r$", "")
    local t = trim(line)
    local key, value = t:match("^@([%a%d_-]+)%s+(.*)$")
    if key then
      directives[key:lower()] = trim(value)
    elseif t:match("^//") or t:match("^#") then
      -- Comment line.
    else
      content[#content + 1] = line
    end
  end
  while #content > 0 and trim(content[1]) == "" do
    table.remove(content, 1)
  end
  while #content > 0 and trim(content[#content]) == "" do
    table.remove(content)
  end
  return directives, content
end

local function header(page, directives)
  local base = page.base
  if directives.title and directives.title ~= "" then
    local size = base + 4
    page.y = add_wrapped(page, directives.title, page.left, page.y, size, "text", page.width)
    page.y = page.y + base * 0.15
  end
  local meta = {}
  if directives.artist and directives.artist ~= "" then
    meta[#meta + 1] = directives.artist
  end
  if directives.tempo and directives.tempo ~= "" then
    meta[#meta + 1] = "Tempo " .. directives.tempo .. " BPM"
  end
  if directives.time and directives.time ~= "" then
    meta[#meta + 1] = directives.time
  end
  if directives.key and directives.key ~= "" then
    meta[#meta + 1] = "Key " .. directives.key
  end
  if directives.capo and directives.capo ~= "" and directives.capo ~= "0" then
    meta[#meta + 1] = "Capo " .. directives.capo
  end
  if directives.tuning and directives.tuning ~= "" then
    meta[#meta + 1] = "Tuning " .. directives.tuning
  end
  if directives.progression and directives.progression ~= "" then
    meta[#meta + 1] = "Progression " .. directives.progression
  end
  if #meta > 0 then
    page.y = add_wrapped(page, table.concat(meta, " · "), page.left, page.y, math.max(9, base - 2), "text-muted", page.width)
  end
  if page.y > 4 then
    page.y = page.y + base * 0.45
  end
end

local function placeholder(page, message)
  add_text(page, message, page.left, page.y, math.max(10, page.base - 1), "text-muted")
  page.y = page.y + page.base * 1.5
end

local function parse_frets(raw)
  local value = trim(raw)
  if value == "" then
    return nil
  end
  local tokens = {}
  if value:find("%s") then
    for token in value:gmatch("%S+") do
      tokens[#tokens + 1] = token
    end
  else
    value = value:gsub("[%-%|,]", "")
    for _, char in ipairs(utf8_chars(value)) do
      tokens[#tokens + 1] = char
    end
  end
  if #tokens < 4 or #tokens > 7 then
    return nil
  end
  local frets = {}
  for _, token in ipairs(tokens) do
    local lower = token:lower()
    if lower == "x" then
      frets[#frets + 1] = -1
    elseif lower == "0" then
      frets[#frets + 1] = 0
    elseif lower:match("^%d+$") then
      local fret = tonumber(lower)
      if not fret or fret > 24 then
        return nil
      end
      frets[#frets + 1] = fret
    else
      return nil
    end
  end
  return frets
end

local function chord_window(frets)
  local min_fret = nil
  local max_fret = 0
  for _, fret in ipairs(frets) do
    if fret > 0 then
      max_fret = math.max(max_fret, fret)
      if not min_fret or fret < min_fret then
        min_fret = fret
      end
    end
  end
  if max_fret <= 4 then
    return 1
  end
  if min_fret and max_fret - min_fret <= 3 and min_fret > 1 then
    return min_fret
  end
  return math.max(1, max_fret - 3)
end

local function draw_chord(page, chord, x, y)
  local base = page.base
  local dx = math.max(11, base * 0.85)
  local dy = math.max(11, base * 0.82)
  local strings = #chord.frets
  local grid_w = (strings - 1) * dx
  local grid_h = 4 * dy
  local base_fret = chord_window(chord.frets)

  add_text(page, chord.name, x, y, base, "accent")
  if base_fret > 1 then
    local label = "(" .. tostring(base_fret) .. "fr)"
    add_text(page, label, x + est_width(chord.name, base, WIDTH_FACTOR) + 5, y + base * 0.2, math.max(8, base - 4), "text-muted")
  end
  local top = y + base * 2.15
  add_line(page, x, top, x + grid_w, top, "text", base_fret == 1 and 1.8 or 0.9)
  for fret = 1, 4 do
    add_line(page, x, top + fret * dy, x + grid_w, top + fret * dy, "text-muted", 0.8)
  end
  for string = 1, strings do
    local sx = x + (string - 1) * dx
    add_line(page, sx, top, sx, top + grid_h, "text-muted", 0.9)
    local value = chord.frets[string]
    if value == -1 then
      add_text(page, "x", sx - 3, top - base * 1.05, math.max(8, base - 3), "text-muted")
    elseif value == 0 then
      add_ellipse(page, sx, top - base * 0.42, 2.2, 2.2, nil, "text-muted", 1)
    end
  end
  local radius = math.min(dx, dy) * 0.27
  for string = 1, strings do
    local value = chord.frets[string]
    if value >= base_fret and value < base_fret + 4 then
      local cx = x + (string - 1) * dx
      local cy = top + (value - base_fret) * dy + dy / 2
      add_ellipse(page, cx, cy, radius, radius, "accent")
    end
  end
  page.max_x = math.max(page.max_x, x + grid_w + 30)
  return top + grid_h
end

local function chord_box_width(chord, base)
  local dx = math.max(11, base * 0.85)
  local grid_w = (#chord.frets - 1) * dx
  local label_w = est_width(chord.name, base, WIDTH_FACTOR)
  if chord_window(chord.frets) > 1 then
    label_w = label_w + 5 + est_width("(12fr)", math.max(8, base - 4), WIDTH_FACTOR)
  end
  return math.max(label_w + 6, grid_w + 34)
end

local function render_chords(ctx)
  local lines = split_lines(ctx.body)
  local directives, content = parse_block(lines)
  local page = new_page(ctx)
  header(page, directives)

  local chords = {}
  local errors = {}
  for _, line in ipairs(content) do
    local t = trim(line)
    if t ~= "" then
      local name, pattern = t:match("^([^:]+):(.*)$")
      if name and pattern then
        local frets = parse_frets(pattern)
        if frets then
          chords[#chords + 1] = { name = trim(name), frets = frets }
        else
          errors[#errors + 1] = "Invalid chord pattern: " .. t
        end
      elseif t:sub(1, 1) == "|" or t:sub(-1) == "|" or t:find("|") then
        local progression = {}
        for token in t:gmatch("[^%s|]+") do
          progression[#progression + 1] = token
        end
        if #progression > 0 then
          page.y = add_wrapped(page, table.concat(progression, "  |  "), page.left, page.y, page.base, "accent", page.width)
          page.y = page.y + page.base * 0.45
        end
      else
        errors[#errors + 1] = "Expected `Name: frets` or a | progression |: " .. t
      end
    end
  end

  if #chords == 0 and #errors == 0 then
    placeholder(page, "Add chord diagrams like `Am: x02210` or a | Am | F | C | line.")
  end
  local x = page.left
  local y = page.y
  local row_height = 0
  for _, chord in ipairs(chords) do
    local box_w = chord_box_width(chord, page.base)
    if x > page.left and x + box_w > page.right then
      x = page.left
      y = y + row_height + page.base * 0.9
      row_height = 0
    end
    local bottom = draw_chord(page, chord, x, y)
    x = x + box_w + page.base * 0.8
    row_height = math.max(row_height, bottom - y)
  end
  if #chords > 0 then
    page.y = y + row_height + page.base * 0.7
  end
  for _, error_line in ipairs(errors) do
    page.y = add_wrapped(page, error_line, page.left, page.y, math.max(9, page.base - 2), "text-muted", page.width)
  end
  return { scene = page.items }
end

local function parse_tab_line(line)
  local label, rest = line:match("^%s*([^|]-)%s*|(.*)$")
  if not label then
    return nil
  end
  label = trim(label)
  if label == "" or utf8_len(label) > 4 then
    return nil
  end
  if not (rest:find("%-") or rest:find("%d")) then
    return nil
  end
  rest = rest:gsub("%s+$", "")
  return { label = label, content = rest }
end

local function parse_markers(line)
  local chords = {}
  local pieces = {}
  local rest = line
  local original_column = 0
  local plain_column = 0
  while true do
    local open_at, close_at = rest:find("%[[^%]]+%]")
    if not open_at then
      break
    end
    local before = rest:sub(1, open_at - 1)
    if #before > 0 then
      local count = utf8_len(before)
      original_column = original_column + count
      plain_column = plain_column + count
      pieces[#pieces + 1] = before
    end
    local marker = rest:sub(open_at, close_at)
    local name = trim(rest:sub(open_at + 1, close_at - 1))
    chords[#chords + 1] = {
      name = name,
      original = original_column,
      plain = plain_column,
    }
    original_column = original_column + utf8_len(marker)
    rest = rest:sub(close_at + 1)
  end
  if #rest > 0 then
    pieces[#pieces + 1] = rest
  end
  return chords, table.concat(pieces)
end

local function render_tab(ctx)
  local lines = split_lines(ctx.body)
  local directives, content = parse_block(lines)
  local page = new_page(ctx)
  header(page, directives)

  local base = page.base
  local cell = base * 0.62
  local tab_offset = math.max(22, base * 1.55)
  local tab_x = page.left + tab_offset
  local errors = {}

  local function render_chord_row(chords, use_original, y)
    for _, chord in ipairs(chords) do
      local column = use_original and chord.original or chord.plain
      add_text(page, chord.name, tab_x + column * cell, y, base, "accent")
    end
    return y + base * 1.3
  end

  local function render_staff(staff)
    if #staff > 16 then
      errors[#errors + 1] = "Too many tab strings; showing the first 16."
      for i = #staff, 17, -1 do
        table.remove(staff, i)
      end
    end
    local gap = math.max(11, base * 0.96)
    local staff_h = (#staff - 1) * gap
    local max_cols = 0
    local max_limit = 160
    for _, row in ipairs(staff) do
      local chars = utf8_chars(row.content)
      if #chars > max_limit then
        row.content = table.concat(chars, "", 1, max_limit)
        chars = utf8_chars(row.content)
        if not row.truncated then
          row.truncated = true
          errors[#errors + 1] = "Tab truncated at 160 columns."
        end
      end
      if #chars > max_cols then
        max_cols = #chars
      end
    end
    local top = page.y + base * 0.35
    local content_x = tab_x
    local content_w = max_cols * cell
    for index, row in ipairs(staff) do
      local string_y = top + (index - 1) * gap
      local label_size = math.max(9, base - 3)
      local label_y = string_y - label_size * 0.58
      add_text(page, row.label, content_x - est_width(row.label, label_size, WIDTH_FACTOR) - 6, label_y, label_size, "text-muted")
      add_line(page, content_x, string_y, content_x + content_w, string_y, "text-muted", 0.9)
    end
    for index, row in ipairs(staff) do
      local string_y = top + (index - 1) * gap
      local chars = utf8_chars(row.content)
      local column = 1
      while column <= #chars do
        local char = chars[column]
        local x = content_x + (column - 1) * cell
        if char == "|" then
          add_line(page, x + cell / 2, top - 2, x + cell / 2, top + staff_h + 2, "text-muted", 1.1)
          column = column + 1
        elseif char:match("%d") then
          local token = char
          local last = column
          while last + 1 <= #chars and chars[last + 1]:match("%d") do
            last = last + 1
            token = token .. chars[last]
          end
          local token_w = (last - column + 1) * cell
          add_rect(page, x + 1, string_y - base * 0.72, token_w - 2, base * 1.44, 2, "surface")
          local size = base * 0.95
          add_text(page, token, x + (token_w - est_width(token, size, WIDTH_FACTOR)) / 2, string_y - size * 0.72, size, "text")
          column = last + 1
        elseif char == "-" or char == " " then
          column = column + 1
        else
          add_rect(page, x + 1, string_y - base * 0.66, cell - 2, base * 1.32, 2, "surface")
          local size = base * 0.82
          add_text(page, char, x + (cell - est_width(char, size, WIDTH_FACTOR)) / 2, string_y - size * 0.68, size, "text-muted")
          column = column + 1
        end
      end
    end
    page.y = top + staff_h + base * 1.15
    page.max_x = math.max(page.max_x, content_x + content_w)
  end

  local index = 1
  local rendered_any = false
  while index <= #content do
    local line = content[index]
    local t = trim(line)
    if t == "" then
      page.y = page.y + base * 0.8
      index = index + 1
    elseif parse_tab_line(line) then
      local staff = {}
      while index <= #content do
        local parsed = parse_tab_line(content[index])
        if not parsed then
          break
        end
        staff[#staff + 1] = parsed
        index = index + 1
      end
      render_staff(staff)
      rendered_any = true
    elseif line:find("%[") then
      local chords, plain = parse_markers(line)
      if #chords > 0 then
        if trim(plain) == "" then
          local y = render_chord_row(chords, true, page.y)
          page.y = y + base * 0.15
        else
          render_chord_row(chords, false, page.y)
          page.y = page.y + base * 1.28
          local max_width = page.right - tab_x
          local wrapped = wrap_lines(trim(plain), base, max_width)
          for _, lyric in ipairs(wrapped) do
            add_text(page, lyric, tab_x, page.y, base, "text")
            page.y = page.y + base * 1.28
          end
          page.y = page.y + base * 0.15
        end
        rendered_any = true
      else
        page.y = add_wrapped(page, t, tab_x, page.y, base, "text", page.right - tab_x)
      end
      index = index + 1
    else
      page.y = add_wrapped(page, t, tab_x, page.y, base, "text", page.right - tab_x)
      page.y = page.y + base * 0.15
      rendered_any = true
      index = index + 1
    end
  end

  if not rendered_any and #errors == 0 then
    placeholder(page, "Add chords like `[Am]`, tab lines like `e|--0---|` or lyric lines.")
  end
  for _, error_line in ipairs(errors) do
    page.y = add_wrapped(page, error_line, page.left, page.y, math.max(9, base - 2), "text-muted", page.width)
  end
  return { scene = page.items }
end

local function render_drums(ctx)
  local lines = split_lines(ctx.body)
  local directives, content = parse_block(lines)
  local page = new_page(ctx)
  header(page, directives)

  local base = page.base
  local rows = {}
  local errors = {}
  for _, line in ipairs(content) do
    local t = trim(line)
    if t ~= "" then
      local label, pattern = line:match("^%s*([^|]-)%s*|(.*)$")
      if not label then
        errors[#errors + 1] = "Expected `Label | pattern`: " .. t
      else
        label = trim(label)
        pattern = pattern:gsub("%s+", "")
        pattern = pattern:gsub("|", "")
        if label == "" then
          errors[#errors + 1] = "Drum row needs a label: " .. t
        else
          local steps = {}
          for _, char in ipairs(utf8_chars(pattern)) do
            steps[#steps + 1] = char
          end
          rows[#rows + 1] = { label = label, steps = steps }
        end
      end
    end
  end

  if #rows == 0 then
    placeholder(page, "Add rows like `HH | xxxx xxxx xxxx xxxx` and `SD | ....x.......x...`.")
  else
    local max_len = 0
    for _, row in ipairs(rows) do
      max_len = math.max(max_len, #row.steps)
    end
    local requested = tonumber(directives.steps) or 16
    local total = math.max(1, math.min(128, math.max(requested, max_len)))
    local beats = 4
    if directives.time then
      local numerator = directives.time:match("^(%d+)/%d+$")
      if numerator then
        beats = clamp(tonumber(numerator) or 4, 1, 16)
      end
    end
    local label_size = math.max(9, base - 2)
    local label_width = 0
    for _, row in ipairs(rows) do
      label_width = math.max(label_width, est_width(row.label, label_size, WIDTH_FACTOR))
    end
    label_width = label_width + 10
    local grid_x = page.left + label_width
    local available = page.right - grid_x
    local cell = clamp(available / total, 7, 22)
    local grid_w = cell * total
    local row_h = math.max(16, base * 1.3)
    local top = page.y + base * 1.25

    for beat = 1, beats do
      local at = 1 + math.floor((beat - 1) * total / beats + 0.5)
      if at <= total then
        local x = grid_x + (at - 1) * cell
        add_text(page, tostring(beat), x + 1, page.y, math.max(8, base - 3), "text-muted")
      end
    end
    for _, row in ipairs(rows) do
      local row_y = top
      local label_y = row_y + (row_h - label_size * 1.25) / 2
      add_text(page, row.label, page.left, label_y, label_size, "text")
      for step = 1, total do
        local x = grid_x + (step - 1) * cell
        local cx = x + cell / 2
        local cy = row_y + row_h / 2
        local char = row.steps[step] or "."
        if char == "X" or char == "O" or char == "*" then
          add_ellipse(page, cx, cy, cell * 0.28, cell * 0.28, "accent")
        elseif char == "x" or char == "o" or char == "#" or char == "1" then
          add_ellipse(page, cx, cy, cell * 0.23, cell * 0.23, "text")
        elseif char == "g" then
          add_ellipse(page, cx, cy, cell * 0.14, cell * 0.14, "text-muted")
        elseif char == "." or char == "-" or char == "_" then
          add_ellipse(page, cx, cy, math.max(1.2, cell * 0.07), math.max(1.2, cell * 0.07), "text-muted")
        else
          add_text(page, char, cx - cell * 0.25, cy - base * 0.5, math.max(8, base - 3), "text-muted")
        end
      end
      add_line(page, grid_x, row_y + row_h, grid_x + grid_w, row_y + row_h, "text-muted", 0.8)
      top = top + row_h
    end
    for beat = 1, beats do
      local at = 1 + math.floor((beat - 1) * total / beats + 0.5)
      if at <= total then
        local x = grid_x + (at - 1) * cell
        add_line(page, x, top - #rows * row_h, x, top, "text-muted", beat == 1 and 1.4 or 0.9)
      end
    end
    add_line(page, grid_x + grid_w, top - #rows * row_h, grid_x + grid_w, top, "text-muted", 1.0)
    page.max_x = math.max(page.max_x, grid_x + grid_w)
    page.y = top + base * 0.8
  end

  for _, error_line in ipairs(errors) do
    page.y = add_wrapped(page, error_line, page.left, page.y, math.max(9, base - 2), "text-muted", page.width)
  end
  return { scene = page.items }
end

local PITCH_INDEX = { C = 0, D = 1, E = 2, F = 3, G = 4, A = 5, B = 6 }
local DURATION_ALIASES = {
  w = 1,
  whole = 1,
  h = 2,
  half = 2,
  q = 4,
  quarter = 4,
  e = 8,
  eighth = 8,
  s = 16,
  sixteenth = 16,
}

local function parse_duration(value)
  if value == nil or value == "" then
    return 4
  end
  local number = tonumber(value)
  if not number then
    number = DURATION_ALIASES[value:lower()]
  end
  if number == 1 or number == 2 or number == 4 or number == 8 or number == 16 then
    return number
  end
  return 4
end

local function parse_note_token(token)
  if token == "|" or token == "||" then
    return { bar = true, double = token == "||" }
  end
  local head = token
  local duration = 4
  local before, suffix = token:match("^(.-)[:/]([%w]+)$")
  if before then
    head = before
    duration = parse_duration(suffix)
  end
  if head:lower() == "r" or head:lower() == "rest" then
    return { rest = true, duration = duration }
  end
  local letter, accidental, octave_text = head:match("^([A-Ga-g])([#bB]?)(%-?%d+)$")
  if not letter then
    return nil
  end
  local octave = tonumber(octave_text)
  local pitch = PITCH_INDEX[letter:upper()]
  if not octave or not pitch or octave < -1 or octave > 9 then
    return nil
  end
  if accidental == "B" then
    accidental = "b"
  end
  local diatonic = octave * 7 + pitch
  return {
    diatonic = diatonic,
    accidental = accidental,
    duration = duration,
  }
end

local function render_score(ctx)
  local lines = split_lines(ctx.body)
  local directives, content = parse_block(lines)
  local page = new_page(ctx)
  header(page, directives)

  local base = page.base
  local spacing = math.max(7, base * 0.62)
  local staff_h = spacing * 4
  local note_rx = spacing * 0.65
  local note_ry = spacing * 0.46
  local clef = (directives.clef or "treble"):lower()
  local bottom_index = clef == "bass" and 18 or 30
  local clef_label = clef == "bass" and "F" or "G"
  local time_text = directives.time

  local tokens = {}
  for _, line in ipairs(content) do
    local spaced = line:gsub("|", " | ")
    for token in spaced:gmatch("%S+") do
      tokens[#tokens + 1] = token
    end
  end

  if #tokens == 0 then
    placeholder(page, "Add notes like `C4 D4 E4 F4 | G4 A4 B4 C5 |` (optional `:w/:h/:q/:e` durations).")
    return { scene = page.items }
  end

  local errors = {}
  local layout = nil
  local function note_advance(duration)
    if duration == 1 then
      return base * 2.9
    elseif duration == 2 then
      return base * 2.55
    elseif duration == 4 then
      return base * 2.1
    elseif duration == 8 then
      return base * 1.65
    end
    return base * 1.45
  end

  local function new_system()
    if layout then
      page.y = layout.bottom + base * 1.15
    end
    local top = page.y
    local bottom = top + staff_h
    local left = page.left + base * 3.1
    local right = page.right - 2
    for line = 0, 4 do
      local y = top + line * spacing
      add_line(page, page.left + base * 1.7, y, right, y, "text-muted", 0.85)
    end
    local clef_size = base * 1.25
    add_text(page, clef_label, page.left + 4, top + spacing * 1.7, clef_size, "accent")
    if time_text then
      local numerator, denominator = time_text:match("^(%d+)/(%d+)$")
      if numerator and denominator then
        local size = math.max(9, base - 2)
        add_text(page, numerator, page.left + base * 1.95, top + spacing * 0.55, size, "text")
        add_text(page, denominator, page.left + base * 1.95, top + spacing * 2.15, size, "text")
      end
    end
    layout = {
      top = top,
      bottom = bottom,
      left = left,
      right = right,
      x = left,
      notes = 0,
    }
  end

  local function draw_rest(duration, x)
    local size = math.max(8, base - 4)
    local mid = layout.top + spacing * 2
    if duration == 1 then
      add_rect(page, x + base * 0.35, mid, base * 0.65, math.max(2.5, base * 0.18), 1, "text")
    elseif duration == 2 then
      add_rect(page, x + base * 0.35, mid - math.max(2.5, base * 0.18), base * 0.65, math.max(2.5, base * 0.18), 1, "text")
    else
      add_cubic_path(page, {
        { move = { x + base * 0.85, mid - spacing * 1.4 } },
        { line = { x + base * 0.4, mid - spacing * 0.15 } },
        { line = { x + base * 0.7, mid + spacing * 0.25 } },
        { line = { x + base * 0.32, mid + spacing * 1.25 } },
      }, nil, "text", 1.3)
      if duration >= 8 then
        add_ellipse(page, x + base * 0.55, mid - spacing * 0.15, size * 0.16, size * 0.16, "text")
      end
    end
  end

  local function draw_note(note, x)
    local step = note.diatonic - bottom_index
    local y = layout.bottom - step * (spacing / 2)
    local accidental_w = 0
    if note.accidental and note.accidental ~= "" then
      accidental_w = base * 0.55
      add_text(page, note.accidental, x, y - base * 0.85, math.max(9, base - 2), "text")
    end
    local cx = x + accidental_w + note_rx
    if step >= 10 then
      local ledger = 10
      while ledger <= step do
        local ly = layout.bottom - ledger * (spacing / 2)
        add_line(page, cx - note_rx * 1.5, ly, cx + note_rx * 1.5, ly, "text-muted", 0.85)
        ledger = ledger + 2
      end
    elseif step <= -2 then
      local ledger = -2
      while ledger >= step do
        local ly = layout.bottom - ledger * (spacing / 2)
        add_line(page, cx - note_rx * 1.5, ly, cx + note_rx * 1.5, ly, "text-muted", 0.85)
        ledger = ledger - 2
      end
    end
    local filled = note.duration == 4 or note.duration == 8 or note.duration == 16
    if filled then
      add_ellipse(page, cx, y, note_rx, note_ry, "text", nil, nil, -0.32)
    else
      add_ellipse(page, cx, y, note_rx, note_ry, "surface", "text", 1.15, -0.32)
    end
    if note.duration ~= 1 then
      local up = step < 4
      local stem_x = up and (cx + note_rx * 0.86) or (cx - note_rx * 0.86)
      local stem_y0 = y + (up and -note_ry * 0.15 or note_ry * 0.15)
      local stem_len = spacing * 3.1
      local stem_y1 = up and (y - stem_len) or (y + stem_len)
      add_line(page, stem_x, stem_y0, stem_x, stem_y1, "text", 1.15)
      local flags = note.duration == 8 and 1 or (note.duration == 16 and 2 or 0)
      for flag = 1, flags do
        local tip = stem_y1 + (up and 0 or -(flag - 1) * spacing * 0.9)
        if up then
          add_cubic_path(page, {
            { move = { stem_x, tip + (flag - 1) * spacing * 0.9 } },
            { cubic = { stem_x + spacing * 1.0, tip + spacing * 0.5, stem_x + spacing * 1.15, tip + spacing * 1.25, stem_x + spacing * 0.35, tip + spacing * 1.9 } },
          }, nil, "text", 1.15)
        else
          add_cubic_path(page, {
            { move = { stem_x, tip - (flag - 1) * spacing * 0.9 } },
            { cubic = { stem_x - spacing * 1.0, tip - spacing * 0.5, stem_x - spacing * 1.15, tip - spacing * 1.25, stem_x - spacing * 0.35, tip - spacing * 1.9 } },
          }, nil, "text", 1.15)
        end
      end
    end
    page.max_x = math.max(page.max_x, cx + note_rx)
  end

  local parsed_count = 0
  for _, token in ipairs(tokens) do
    local note = parse_note_token(token)
    if not note then
      errors[#errors + 1] = "Invalid note: " .. token
    elseif note.bar then
      if layout then
        local x = layout.x + base * 0.15
        add_line(page, x, layout.top, x, layout.bottom, "text", note.double and 1.8 or 1.2)
        if note.double then
          add_line(page, x + base * 0.28, layout.top, x + base * 0.28, layout.bottom, "text", 1.2)
          layout.x = x + base * 0.75
        else
          layout.x = x + base * 0.65
        end
        layout.notes = 0
      end
    else
      local advance = note_advance(note.duration) + ((note.accidental and note.accidental ~= "") and base * 0.5 or 0)
      if not layout then
        new_system()
      elseif layout.notes > 0 and layout.x + advance > layout.right then
        new_system()
      end
      if note.rest then
        draw_rest(note.duration, layout.x)
      else
        draw_note(note, layout.x)
      end
      layout.x = layout.x + advance
      layout.notes = layout.notes + 1
      parsed_count = parsed_count + 1
    end
  end
  if layout then
    local x = layout.x + base * 0.1
    add_line(page, x, layout.top, x, layout.bottom, "text", 1.6)
    page.y = layout.bottom + base * 0.8
    page.max_x = math.max(page.max_x, layout.x)
  end
  if parsed_count == 0 then
    placeholder(page, "Add notes like `C4 D4 E4 F4 | G4 A4 B4 C5 |` (optional `:w/:h/:q/:e` durations).")
  end
  for _, error_line in ipairs(errors) do
    page.y = add_wrapped(page, error_line, page.left, page.y, math.max(9, base - 2), "text-muted", page.width)
  end
  return { scene = page.items }
end

milly.block("tab", render_tab)
milly.block("tabs", render_tab)
milly.block("guitar", render_tab)
milly.block("chords", render_chords)
milly.block("chord", render_chords)
milly.block("drums", render_drums)
milly.block("drum", render_drums)
milly.block("score", render_score)
milly.block("staff", render_score)
