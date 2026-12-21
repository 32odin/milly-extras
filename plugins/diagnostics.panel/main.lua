-- Diagnostics panel: list note titles shared by more than one note.
-- Uses `ctx.notes` (vault_read) and opens notes through `open:<path>` hits.

local function trim(value)
  if type(value) ~= "string" then
    return ""
  end
  local text = value:gsub("^%s+", "")
  text = text:gsub("%s+$", "")
  return text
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
  return #utf8_chars(value)
end

local function est_width(value, size)
  return utf8_len(value) * size * 0.56
end

local function fit_text(value, max_chars)
  local chars = utf8_chars(value)
  if #chars <= max_chars then
    return value
  end
  if max_chars <= 1 then
    return ":"
  end
  local out = {}
  for i = 1, max_chars - 1 do
    out[i] = chars[i]
  end
  return table.concat(out) .. ":"
end

local function split_lines(body)
  local lines = {}
  local text = (body or "") .. "\n"
  for line in text:gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  return lines
end

local function parse_bool(value, default)
  local text = trim(value):lower()
  if text == "" then
    return default
  end
  if text == "true" or text == "yes" or text == "1" or text == "on" then
    return true
  end
  if text == "false" or text == "no" or text == "0" or text == "off" then
    return false
  end
  return default
end

local function parse_block(body)
  local options = {
    title = nil,
    search = "",
    limit = 20,
    min = 2,
    ignore_case = true,
  }
  local terms = {}
  for _, raw in ipairs(split_lines(body)) do
    local text = trim(raw)
    if text ~= "" and not text:match("^//") and not text:match("^#") then
      if text:sub(1, 1) == "@" then
        local key, value = text:match("^@([%w_-]+)%s*(.*)$")
        if key then
          key = key:lower()
          value = trim(value)
          if key == "title" then
            options.title = value ~= "" and value or nil
          elseif key == "search" or key == "query" then
            options.search = value
          elseif key == "limit" then
            local number = tonumber(value)
            if number then
              options.limit = clamp(math.floor(number), 1, 50)
            end
          elseif key == "min" then
            local number = tonumber(value)
            if number then
              options.min = clamp(math.floor(number), 2, 10)
            end
          elseif key == "case" or key == "ignore_case" then
            options.ignore_case = parse_bool(value, true)
          end
        end
      else
        terms[#terms + 1] = text
      end
    end
  end
  if #terms > 0 then
    options.search = trim(options.search .. " " .. table.concat(terms, " "))
  end
  return options
end

local function add_text(page, value, x, y, size, color)
  if value == nil or value == "" then
    return
  end
  size = size or page.base
  page.items[#page.items + 1] = {
    text = tostring(value),
    x = x,
    y = y,
    size = size,
    color = color or "text",
  }
  page.max_x = math.max(page.max_x, x + est_width(tostring(value), size))
end

local function add_rect(page, x, y, w, h, radius, fill, stroke, stroke_width)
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
  page.items[#page.items + 1] = { rect = rect }
  page.max_x = math.max(page.max_x, x + w)
end

local function add_chip(page, label, x, y, size, color)
  local text = tostring(label or "")
  if text == "" then
    return x
  end
  local width = est_width(text, size) + 10
  local height = size + 6
  add_rect(page, x, y, width, height, 4, "surface", "text-muted", 1)
  add_text(page, text, x + 5, y + 3, size, color or "text-muted")
  return x + width + 5
end

local function new_page(ctx)
  local base = clamp(tonumber(ctx.font_size) or 14, 10, 18)
  local available = tonumber(ctx.width) or 480
  return {
    items = {},
    hits = {},
    base = base,
    width = clamp(available, 280, 720),
    max_x = 0,
  }
end

local function max_chars(page, x, size)
  local width = math.max(page.width - x - 8, size * 2)
  return math.max(2, math.floor(width / (size * 0.58)))
end

local function add_hint(page, y, message)
  add_text(
    page,
    fit_text(message, max_chars(page, 8, page.base)),
    8,
    y,
    math.max(10, page.base - 2),
    "text-muted"
  )
  return y + math.max(14, page.base * 1.4)
end

local function finish(page)
  local scene = page.items
  scene.hits = page.hits
  return { scene = scene }
end

local function render(ctx)
  local options = parse_block(ctx.body)
  local page = new_page(ctx)
  local base = page.base
  local y = 8

  add_text(
    page,
    fit_text(options.title or "Duplicate note names", max_chars(page, 8, base + 2)),
    8,
    y,
    base + 2,
    "text"
  )
  y = y + (base + 2) * 1.55

  local groups = {}
  local by_title = {}
  local note_count = 0
  for _, note in ipairs(ctx.notes or {}) do
    if note.path and note.path ~= "" then
      note_count = note_count + 1
      local title = trim(note.title or "")
      if title == "" then
        title = note.path
      end
      local key = options.ignore_case and string.lower(title) or title
      local group = by_title[key]
      if not group then
        group = { title = title, notes = {} }
        by_title[key] = group
        groups[#groups + 1] = group
      end
      group.notes[#group.notes + 1] = { path = note.path, title = title }
    end
  end

  local duplicates = {}
  for _, group in ipairs(groups) do
    if #group.notes >= options.min then
      table.sort(group.notes, function(a, b)
        return string.lower(a.path) < string.lower(b.path)
      end)
      group.search = string.lower(group.title)
      for _, note in ipairs(group.notes) do
        group.search = group.search .. " " .. string.lower(note.path)
      end
      duplicates[#duplicates + 1] = group
    end
  end

  table.sort(duplicates, function(a, b)
    if #a.notes ~= #b.notes then
      return #a.notes > #b.notes
    end
    local left = string.lower(a.title)
    local right = string.lower(b.title)
    if left ~= right then
      return left < right
    end
    return a.title < b.title
  end)

  if #duplicates == 0 then
    y = add_hint(page, y, "Every note title is unique in this scope.")
    return finish(page)
  end

  local duplicate_notes = 0
  for _, group in ipairs(duplicates) do
    duplicate_notes = duplicate_notes + #group.notes
  end
  local summary = tostring(#duplicates)
    .. (#duplicates == 1 and " duplicate name" or " duplicate names")
    .. " · "
    .. tostring(duplicate_notes)
    .. " notes of "
    .. tostring(note_count)
  add_text(
    page,
    fit_text(summary, max_chars(page, 8, math.max(10, base - 2))),
    8,
    y,
    math.max(10, base - 2),
    "text-muted"
  )
  y = y + math.max(16, base * 1.55)

  local needle = string.lower(options.search)
  local visible = {}
  for _, group in ipairs(duplicates) do
    if needle == "" or group.search:find(needle, 1, true) then
      visible[#visible + 1] = group
    end
  end
  if #visible == 0 then
    y = add_hint(page, y, "No duplicate names match this filter.")
    return finish(page)
  end
  if #visible > options.limit then
    local limited = {}
    for position = 1, options.limit do
      limited[position] = visible[position]
    end
    visible = limited
  end

  local small = math.max(9, base - 3)
  local title_size = base + 1
  local path_row = math.max(20, base * 1.55)
  for index, group in ipairs(visible) do
    if index > 1 then
      y = y + 6
    end
    local title_room = math.max(4, math.floor((page.width - 80) / (title_size * 0.58)))
    local shown_title = fit_text(group.title, title_room)
    add_text(page, shown_title, 8, y, title_size, "text")
    add_chip(
      page,
      "x" .. #group.notes,
      8 + est_width(shown_title, title_size) + 8,
      y + 1,
      small,
      "accent"
    )
    y = y + title_size * 1.6
    for _, note in ipairs(group.notes) do
      add_text(
        page,
        fit_text(note.path, max_chars(page, 18, base - 1)),
        18,
        y + 2,
        base - 1,
        "text-muted"
      )
      page.hits[#page.hits + 1] = {
        id = "open:" .. note.path,
        x = 4,
        y = y,
        w = math.max(page.width - 8, 40),
        h = path_row,
      }
      y = y + path_row
    end
  end

  return finish(page)
end

milly.block("diagnostics", render, { notes = true })
milly.block("duplicates", render, { notes = true })
