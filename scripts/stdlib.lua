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
