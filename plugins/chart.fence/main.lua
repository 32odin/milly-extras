-- Chart blocks: render ```chart fences as bar, line or pie charts with the
-- neutral Scene API. Data may be CSV, JSON or simple YAML-like lines.

-- Chart series colours are content colours (Brush::Color is the documented
-- exception for charts), chosen to keep >= 3:1 contrast on both light editor
-- backgrounds (#ffffff) and dark ones (#0f131a) while staying hue-distinct.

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

local PALETTE = {
  "#2563eb",
  "#15803d",
  "#b45309",
  "#dc2626",
  "#7c3aed",
  "#0e7490",
  "#be185d",
  "#4d7c0f",
}

local WIDTH_FACTOR = 0.58

local function format_number(value)
  if math.abs(value - math.floor(value + 0.5)) < 0.0001 then
    return tostring(math.floor(value + 0.5))
  end
  local text = string.format("%.2f", value)
  text = text:gsub("0+$", "")
  text = text:gsub("%.$", "")
  return text
end

local function add_line(page, x1, y1, x2, y2, color, width)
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

local function add_path(page, segments, fill, stroke, stroke_width)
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

local function parse_json(text)
  local pos = 1
  local length = #text
  local function skip()
    while pos <= length and text:sub(pos, pos):match("%s") do
      pos = pos + 1
    end
  end
  local parse_value
  local function parse_string()
    pos = pos + 1
    local parts = {}
    while pos <= length do
      local ch = text:sub(pos, pos)
      if ch == '"' then
        pos = pos + 1
        return table.concat(parts)
      end
      if ch == "\\" then
        pos = pos + 1
        local esc = text:sub(pos, pos)
        local simple = {
          ['"'] = '"', ["\\"] = "\\", ["/"] = "/",
          b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
        }
        if simple[esc] then
          parts[#parts + 1] = simple[esc]
          pos = pos + 1
        elseif esc == "u" then
          local hex = text:sub(pos + 1, pos + 4)
          local code = tonumber(hex, 16)
          if code then
            parts[#parts + 1] = utf8.char(code)
          else
            parts[#parts + 1] = "?"
          end
          pos = pos + 5
        else
          parts[#parts + 1] = esc
          pos = pos + 1
        end
      else
        parts[#parts + 1] = ch
        pos = pos + 1
      end
    end
    error("unterminated string")
  end
  local function parse_object()
    pos = pos + 1
    local entries = {}
    skip()
    if text:sub(pos, pos) == "}" then
      pos = pos + 1
      return { __json_object = true, entries = entries }
    end
    while true do
      skip()
      if text:sub(pos, pos) ~= '"' then
        error("expected key")
      end
      local key = parse_string()
      skip()
      if text:sub(pos, pos) ~= ":" then
        error("expected colon")
      end
      pos = pos + 1
      entries[#entries + 1] = { key, parse_value() }
      skip()
      local ch = text:sub(pos, pos)
      if ch == "}" then
        pos = pos + 1
        return { __json_object = true, entries = entries }
      end
      if ch ~= "," then
        error("expected comma")
      end
      pos = pos + 1
    end
  end
  local function parse_array()
    pos = pos + 1
    local items = {}
    skip()
    if text:sub(pos, pos) == "]" then
      pos = pos + 1
      return items
    end
    while true do
      items[#items + 1] = parse_value()
      skip()
      local ch = text:sub(pos, pos)
      if ch == "]" then
        pos = pos + 1
        return items
      end
      if ch ~= "," then
        error("expected comma")
      end
      pos = pos + 1
    end
  end
  parse_value = function()
    skip()
    local ch = text:sub(pos, pos)
    if ch == '"' then
      return parse_string()
    elseif ch == "{" then
      return parse_object()
    elseif ch == "[" then
      return parse_array()
    end
    local rest = text:sub(pos)
    if rest:sub(1, 4) == "true" then
      pos = pos + 4
      return true
    elseif rest:sub(1, 5) == "false" then
      pos = pos + 5
      return false
    elseif rest:sub(1, 4) == "null" then
      pos = pos + 4
      return nil
    end
    local number = rest:match("^%-?%d+%.?%d*[eE]?[%+%-]?%d*")
    if number and number ~= "" then
      pos = pos + #number
      local value = tonumber(number)
      if not value then
        error("invalid number")
      end
      return value
    end
    error("unexpected token")
  end
  local value = parse_value()
  skip()
  if pos <= length then
    error("trailing data")
  end
  return value
end

local function json_object_field(entry, names)
  for _, pair in ipairs(entry.entries) do
    local key = tostring(pair[1]):lower()
    for _, name in ipairs(names) do
      if key == name then
        return pair[2]
      end
    end
  end
  return nil
end

local function normalize_json(value)
  local out = {}
  if type(value) == "table" and value.__json_object then
    for _, pair in ipairs(value.entries) do
      local number = tonumber(pair[2])
      if number then
        out[#out + 1] = { label = tostring(pair[1]), value = number }
      end
    end
    return out
  end
  if type(value) ~= "table" then
    return out
  end
  for _, entry in ipairs(value) do
    if type(entry) == "table" and entry.__json_object then
      local label = json_object_field(entry, { "label", "name", "x", "key" })
      local number = tonumber(json_object_field(entry, { "value", "y", "count" }))
      if label and number then
        out[#out + 1] = { label = tostring(label), value = number }
      end
    elseif type(entry) == "number" then
      out[#out + 1] = { label = tostring(#out + 1), value = entry }
    elseif type(entry) == "table" and #entry >= 2 then
      local number = tonumber(entry[2])
      if number then
        out[#out + 1] = { label = tostring(entry[1]), value = number }
      end
    end
  end
  return out
end

local function split_csv(line, delimiter)
  local cells = {}
  local cell = ""
  local quoted = false
  local i = 1
  while i <= #line do
    local ch = line:sub(i, i)
    if ch == '"' then
      if quoted and line:sub(i + 1, i + 1) == '"' then
        cell = cell .. '"'
        i = i + 1
      else
        quoted = not quoted
      end
    elseif ch == delimiter and not quoted then
      cells[#cells + 1] = trim(cell)
      cell = ""
    else
      cell = cell .. ch
    end
    i = i + 1
  end
  cells[#cells + 1] = trim(cell)
  return cells
end

local function detect_delimiter(lines)
  for _, line in ipairs(lines) do
    local t = trim(line)
    if t ~= "" then
      local tabs = select(2, t:gsub("\t", ""))
      local semis = select(2, t:gsub(";", ""))
      local commas = select(2, t:gsub(",", ""))
      if tabs > 0 and tabs >= semis and tabs >= commas then
        return "\t"
      elseif semis > commas and semis > 0 then
        return ";"
      elseif commas > 0 then
        return ","
      end
      return nil
    end
  end
  return nil
end

local function parse_csv(lines, delimiter)
  local out = {}
  local first = true
  for _, line in ipairs(lines) do
    if trim(line) ~= "" then
      local cells = split_csv(line, delimiter)
      if #cells >= 2 then
        local number = tonumber(cells[2])
        if first and number == nil then
          first = false
        else
          first = false
          if number then
            out[#out + 1] = { label = cells[1] ~= "" and cells[1] or tostring(#out + 1), value = number }
          end
        end
      end
    end
  end
  return out
end

local function parse_yaml(lines)
  local out = {}
  local pending = nil
  local function flush()
    if pending and pending.label ~= nil and pending.value ~= nil then
      out[#out + 1] = pending
    end
    pending = nil
  end
  for _, line in ipairs(lines) do
    local text = trim(line)
    if text ~= "" then
      local item = text:match("^%-%s*(.+)$")
      if item then
        flush()
        local key, rest = item:match("^([^:]+):%s*(.+)$")
        if key and rest then
          local number = tonumber(trim(rest))
          if number then
            out[#out + 1] = { label = trim(key), value = number }
          else
            pending = { label = trim(rest) }
          end
        else
          local number = tonumber(item)
          if number then
            out[#out + 1] = { label = tostring(#out + 1), value = number }
          else
            pending = { label = trim(item) }
          end
        end
      else
        local key, rest = text:match("^([^:]+):%s*(.+)$")
        if key and rest then
          local lower = trim(key):lower()
          local number = tonumber(trim(rest))
          if pending and number and (lower == "value" or lower == "y" or lower == "count") then
            pending.value = number
          elseif pending and (lower == "label" or lower == "name" or lower == "x" or lower == "key") then
            pending.label = trim(rest)
          elseif number then
            flush()
            out[#out + 1] = { label = trim(key), value = number }
          end
        end
      end
    end
  end
  flush()
  return out
end

local function parse_data(raw)
  local text = trim(raw)
  if text == "" then
    return nil, "Add data as CSV (label,value), JSON or simple YAML lines."
  end
  local first = text:sub(1, 1)
  if first == "{" or first == "[" then
    local ok, decoded = pcall(parse_json, text)
    if not ok then
      return nil, "Invalid JSON: " .. tostring(decoded)
    end
    local out = normalize_json(decoded)
    if #out == 0 then
      return nil, "JSON needs numbers, a map or objects with label/value."
    end
    return out
  end
  local lines = split_lines(text)
  local delimiter = detect_delimiter(lines)
  local out
  if delimiter then
    out = parse_csv(lines, delimiter)
  else
    out = parse_yaml(lines)
  end
  if #out == 0 then
    return nil, "No numeric values found. Use label,value rows or JSON/YAML data."
  end
  return out
end

local function parse_block(body, default_type)
  local options = { type = default_type or "bar", height = 220 }
  local data_lines = {}
  for _, line in ipairs(split_lines(body)) do
    local text = trim(line)
    if text:sub(1, 2) == "//" then
      -- comment
    elseif text:sub(1, 1) == "@" then
      local key, value = text:match("^@([%w_-]+)%s+(.*)$")
      if not key then
        key = text:match("^@([%w_-]+)")
        value = ""
      end
      if key then
        key = key:lower()
        value = trim(value or "")
        if key == "type" or key == "kind" then
          options.type = value:lower()
        elseif key == "title" then
          options.title = value
        elseif key == "height" then
          local number = tonumber(value)
          if number then
            options.height = clamp(number, 160, 360)
          end
        elseif key == "max" then
          local number = tonumber(value)
          if number and number > 0 then
            options.max = number
          end
        elseif key == "unit" then
          options.unit = value
        end
      end
    else
      data_lines[#data_lines + 1] = line
    end
  end
  local data, err = parse_data(table.concat(data_lines, "\n"))
  return options, data, err
end

local function new_page(ctx, height)
  local base = clamp(tonumber(ctx.font_size) or 14, 10, 18)
  local available = tonumber(ctx.width) or 480
  local width = clamp(available, 320, 720)
  return {
    items = {},
    base = base,
    width = width,
    height = height,
  }
end

local function add_title(page, options)
  if options.title and options.title ~= "" then
    add_text(page, fit_text(options.title, math.floor((page.width - 16) / (page.base * WIDTH_FACTOR))), 8, 4, page.base + 2, "text")
    return 32
  end
  return 14
end

local function add_hint(page, start, message)
  add_text(page, fit_text(message, math.floor((page.width - 16) / (page.base * WIDTH_FACTOR))), 8, start, math.max(10, page.base - 2), "text-muted")
  return start + page.base * 1.4
end

local function render_axes(page, options, data, values)
  local top = add_title(page, options)
  local left = 48
  local right = page.width - 14
  local bottom = page.height - 28
  local plot_w = math.max(60, right - left)
  local plot_h = math.max(60, bottom - top)
  local max_value = options.max or 1
  for _, item in ipairs(data) do
    if item.value > max_value then
      max_value = item.value
    end
  end
  if max_value <= 0 then
    max_value = 1
  end
  local tick_size = math.max(9, page.base - 3)
  for step = 0, 2 do
    local fraction = step / 2
    local y = bottom - plot_h * fraction
    add_line(page, left, y, right, y, step == 0 and "border" or "text-muted", 1)
    local label = format_number(max_value * fraction)
    add_text(page, label, math.max(2, left - 8 - est_width(label, tick_size, WIDTH_FACTOR)), y - tick_size / 2, tick_size, "text-muted")
  end
  add_line(page, left, top, left, bottom, "border", 1)
  return left, top, right, bottom, plot_w, plot_h, max_value
end

local function render_bar_line(page, options, data, kind)
  local left, top, right, bottom, plot_w, plot_h, max_value = render_axes(page, options, data, data)
  local count = #data
  local slot = plot_w / count
  local label_size = math.max(9, page.base - 3)
  local max_chars = math.max(2, math.floor((slot - 2) / (label_size * WIDTH_FACTOR)))
  local palette = kind == "bar" and "accent" or "accent"
  if kind == "bar" then
    local bar_w = clamp(slot * 0.62, 4, 36)
    for index, item in ipairs(data) do
      local ratio = clamp(item.value / max_value, 0, 1)
      local h = plot_h * ratio
      local x = left + slot * (index - 1) + (slot - bar_w) / 2
      local y = bottom - h
      if h > 0.5 then
        add_rect(page, x, y, bar_w, h, math.min(3, bar_w / 2), palette)
      end
      local label = fit_text(item.label, max_chars)
      local label_x = x + (bar_w - est_width(label, label_size, WIDTH_FACTOR)) / 2
      add_text(page, label, math.max(left, label_x), bottom + 6, label_size, "text-muted")
      if count <= 14 and slot >= 18 then
        local value = format_number(item.value)
        local value_size = math.max(9, page.base - 4)
        local value_x = x + (bar_w - est_width(value, value_size, WIDTH_FACTOR)) / 2
        add_text(page, value, math.max(left, value_x), math.max(top, y - value_size - 2), value_size, "text-muted")
      end
    end
    return
  end
  local segments = {}
  for index, item in ipairs(data) do
    local ratio = clamp(item.value / max_value, 0, 1)
    local x = left + slot * (index - 0.5)
    local y = bottom - plot_h * ratio
    if index == 1 then
      segments[#segments + 1] = { move = { x, y } }
    else
      segments[#segments + 1] = { line = { x, y } }
    end
    add_rect(page, x - 2.5, y - 2.5, 5, 5, 1.5, "accent")
    local label = fit_text(item.label, max_chars)
    add_text(page, label, math.max(left, x - est_width(label, label_size, WIDTH_FACTOR) / 2), bottom + 6, label_size, "text-muted")
  end
  if #segments >= 2 then
    add_path(page, segments, nil, "accent", 2)
  end
end

local function arc_to(segments, cx, cy, r, start_angle, end_angle)
  local delta = end_angle - start_angle
  local steps = math.max(1, math.ceil(math.abs(delta) / (math.pi / 2)))
  local step = delta / steps
  local k = 4 / 3 * math.tan(step / 4)
  for index = 0, steps - 1 do
    local a0 = start_angle + index * step
    local a1 = a0 + step
    local x0 = cx + r * math.cos(a0)
    local y0 = cy + r * math.sin(a0)
    local x3 = cx + r * math.cos(a1)
    local y3 = cy + r * math.sin(a1)
    local x1 = x0 - k * r * math.sin(a0)
    local y1 = y0 + k * r * math.cos(a0)
    local x2 = x3 + k * r * math.sin(a1)
    local y2 = y3 - k * r * math.cos(a1)
    segments[#segments + 1] = { cubic = { x1, y1, x2, y2, x3, y3 } }
  end
end

local function render_pie(page, options, data)
  local positive = {}
  local total = 0
  for _, item in ipairs(data) do
    if item.value > 0 then
      positive[#positive + 1] = item
      total = total + item.value
    end
  end
  if total <= 0 or #positive == 0 then
    local y = add_title(page, options)
    add_hint(page, y, "Pie charts need at least one positive value.")
    return
  end
  local row = math.max(16, page.base * 1.25)
  local title_h = add_title(page, options)
  local legend_y = title_h
  local radius = clamp(math.min((page.height - title_h - 16) / 2, (page.width - 40) * 0.27), 26, 110)
  local cx = 24 + radius
  local cy = title_h + math.max(radius + 4, (#positive * row) / 2)
  local angle = -math.pi / 2
  for index, item in ipairs(positive) do
    local sweep = item.value / total * math.pi * 2
    local color = PALETTE[(index - 1) % #PALETTE + 1]
    local segments = { { move = { cx, cy } } }
    local x0 = cx + radius * math.cos(angle)
    local y0 = cy + radius * math.sin(angle)
    segments[#segments + 1] = { line = { x0, y0 } }
    if #positive == 1 then
      arc_to(segments, cx, cy, radius, angle, angle + sweep)
    else
      arc_to(segments, cx, cy, radius, angle, angle + sweep)
    end
    segments[#segments + 1] = { close = true }
    add_path(page, segments, color, "surface", 1)
    angle = angle + sweep
  end
  local legend_x = cx + radius + 20
  local legend_w = math.max(80, page.width - legend_x - 12)
  local label_max = math.max(4, math.floor((legend_w - 18) / (page.base * WIDTH_FACTOR)))
  local legend_size = math.max(10, page.base - 1)
  for index, item in ipairs(positive) do
    local y = legend_y + (index - 1) * row
    local color = PALETTE[(index - 1) % #PALETTE + 1]
    add_rect(page, legend_x, y + 2, 10, 10, 2, color)
    local percent = format_number(item.value / total * 100)
    local label = fit_text(item.label, label_max)
    add_text(page, label .. "  " .. format_number(item.value) .. " (" .. percent .. "%)", legend_x + 16, y, legend_size, "text")
  end
end

local function render(ctx)
  local options, data, err = parse_block(ctx.body, "bar")
  local kind = (options.type or "bar"):lower()
  if kind == "column" or kind == "columns" then
    kind = "bar"
  elseif kind == "donut" or kind == "doughnut" then
    kind = "pie"
  end
  local valid_kind = kind == "bar" or kind == "line" or kind == "pie"
  local needed_height = options.height or 220
  if valid_kind and kind == "pie" and data then
    local rows = 0
    for _, item in ipairs(data) do
      if item.value > 0 then
        rows = rows + 1
      end
    end
    needed_height = math.max(needed_height, 36 + rows * math.max(16, 14 * 1.25) + 12)
  end
  local page = new_page(ctx, needed_height)
  if not valid_kind then
    local y = add_title(page, options)
    add_hint(page, y, "Unknown chart type `" .. options.type .. "`. Use @type bar, line or pie.")
    return { scene = page.items }
  end
  if not data then
    local y = add_title(page, options)
    add_hint(page, y, err or "No chart data.")
    return { scene = page.items }
  end
  if kind == "pie" then
    render_pie(page, options, data)
  else
    render_bar_line(page, options, data, kind)
  end
  return { scene = page.items }
end

milly.block("chart", render)
