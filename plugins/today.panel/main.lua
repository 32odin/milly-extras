-- Today panel: a compact dashboard for a daily or home note. Shows a greeting
-- and date, a card for today's note, recently modified notes and open tasks.
-- Resolved notes use `open:` hits; open tasks toggle through `task:` hits.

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
    name = nil,
    recent = 5,
    task_limit = 5,
    greeting = true,
    daily = "",
  }
  for _, raw in ipairs(split_lines(body)) do
    local text = trim(raw)
    if text == "" or text:match("^//") or text:match("^#") then
      -- comment or blank line
    elseif text:sub(1, 1) == "@" then
      local key, value = text:match("^@([%w_-]+)%s*(.*)$")
      if key then
        key = key:lower()
        value = trim(value)
        if key == "title" then
          options.title = value ~= "" and value or nil
        elseif key == "name" then
          options.name = value ~= "" and value or nil
        elseif key == "recent" then
          local number = tonumber(value)
          if number then
            options.recent = clamp(math.floor(number), 0, 10)
          end
        elseif key == "tasks" or key == "task_limit" then
          local number = tonumber(value)
          if number then
            options.task_limit = clamp(math.floor(number), 0, 10)
          end
        elseif key == "greeting" then
          options.greeting = parse_bool(value, true)
        elseif key == "daily" or key == "folder" then
          options.daily = value
        end
      end
    end
  end
  return options
end

local function greeting(hour)
  if hour < 5 then
    return "Good night"
  elseif hour < 12 then
    return "Good morning"
  elseif hour < 17 then
    return "Good afternoon"
  elseif hour < 22 then
    return "Good evening"
  end
  return "Good night"
end

local function note_stem(path)
  local text = tostring(path or "")
  text = text:gsub("\\", "/")
  local name = text:match("([^/]+)$") or text
  return (name:gsub("%.[Mm][Dd]$", ""))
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

local function add_section(page, y, label)
  add_text(page, label, 8, y, math.max(10, page.base - 1), "text-muted")
  return y + math.max(16, page.base * 1.4)
end

local function finish(page)
  local scene = page.items
  scene.hits = page.hits
  return { scene = scene }
end

local function is_today(note, today, daily)
  if today == "" then
    return false
  end
  local path = note.path or ""
  local title = trim(note.title or "")
  local stem = note_stem(path)
  if stem ~= today and title ~= today then
    return false
  end
  if daily ~= "" then
    local lower = string.lower(path)
    if not lower:find(string.lower(daily), 1, true) then
      return false
    end
  end
  return true
end

local function render_dashboard(ctx, options, query, tabbed)
  local page = new_page(ctx)
  local base = page.base
  local small = math.max(9, base - 3)
  local y = 8

  local today = tostring(ctx.today or "")
  local hour = clamp(tonumber(ctx.hour) or 0, 0, 23)
  local date_line = today ~= "" and today or "Date unavailable"
  local heading
  if options.title then
    heading = options.title
    if options.greeting then
      local greet = greeting(hour)
      if options.name then
        greet = greet .. ", " .. options.name
      end
      date_line = greet .. " · " .. date_line
    end
  elseif options.greeting then
    heading = greeting(hour)
    if options.name then
      heading = heading .. ", " .. options.name
    end
  else
    heading = "Today"
  end

  add_text(
    page,
    fit_text(heading, max_chars(page, 8, base + 4)),
    8,
    y,
    base + 4,
    "text"
  )
  y = y + (base + 4) * 1.45
  add_text(
    page,
    fit_text(date_line, max_chars(page, 8, base)),
    8,
    y,
    base,
    "text-muted"
  )
  if tabbed then
    local refresh = "Refresh"
    local refresh_size = math.max(10, base - 2)
    local refresh_w = est_width(refresh, refresh_size)
    local refresh_x = math.max(8, page.width - refresh_w - 10)
    add_text(page, refresh, refresh_x, y, refresh_size, "link")
    page.hits[#page.hits + 1] = {
      id = "refresh",
      x = refresh_x - 4,
      y = y - 3,
      w = refresh_w + 8,
      h = refresh_size + 8,
    }
  end
  y = y + base * 1.65

  local notes = ctx.notes or {}
  local tasks = ctx.tasks or {}
  local needle = string.lower(trim(query or ""))

  if tabbed and needle ~= "" then
    local matches = {}
    for _, note in ipairs(notes) do
      local path = tostring(note.path or "")
      local title = tostring(note.title or "")
      local hay = string.lower(title .. " " .. path)
      if hay:find(needle, 1, true) then
        matches[#matches + 1] = note
      end
    end
    y = add_section(page, y, "Search results")
    if #matches == 0 then
      y = add_hint(page, y, "No notes match this search.")
      return finish(page)
    end
    local row_h = math.max(28, base * 2.2)
    for index = 1, math.min(#matches, 8) do
      local note = matches[index]
      add_text(
        page,
        fit_text(note.title or note.path or "", max_chars(page, 8, base)),
        8,
        y + 1,
        base,
        "text"
      )
      add_text(
        page,
        fit_text(note.path or "", max_chars(page, 8, small)),
        8,
        y + base * 1.35 + 2,
        small,
        "text-muted"
      )
      page.hits[#page.hits + 1] = {
        id = "open:" .. note.path,
        x = 4,
        y = y,
        w = math.max(page.width - 8, 40),
        h = row_h,
      }
      y = y + row_h
    end
    return finish(page)
  end

  if #notes == 0 and #tasks == 0 and not tabbed then
    y = add_hint(page, y, "Notes and tasks will appear here once the vault is indexed.")
    return finish(page)
  end

  local by_path = {}
  local today_note = nil
  for _, note in ipairs(notes) do
    if note.path then
      by_path[note.path] = note
      if not today_note and is_today(note, today, options.daily) then
        today_note = note
      end
    end
  end

  -- Today's note card
  y = add_section(page, y, "Today's note")
  if today_note or tabbed then
    local card_h = math.max(42, base * 3.0)
    add_rect(page, 8, y, page.width - 16, card_h, 6, "surface", "text-muted", 1)
    add_text(
      page,
      fit_text(today_note and (today_note.title or today_note.path or "Today") or "Open today's note", max_chars(page, 16, base + 1)),
      16,
      y + 7,
      base + 1,
      "text"
    )
    local detail
    if today_note then
      detail = today_note.path or ""
    else
      detail = "Create with Daily notes: open today"
    end
    add_text(
      page,
      fit_text(detail, max_chars(page, 16, small)),
      16,
      y + base * 1.6 + 5,
      small,
      "text-muted"
    )
    local hit_id
    if tabbed then
      hit_id = "command:daily.open"
    else
      hit_id = "open:" .. today_note.path
    end
    page.hits[#page.hits + 1] = {
      id = hit_id,
      x = 4,
      y = y,
      w = math.max(page.width - 8, 40),
      h = card_h,
    }
    y = y + card_h + 10
  else
    y = add_hint(page, y, "Today's note is not created yet. Use Daily notes: open today to create it.")
    y = y + 4
  end

  -- Recent notes
  if options.recent > 0 then
    local recent = {}
    for _, note in ipairs(notes) do
      local modified = tonumber(note.modified_ms) or 0
      if modified > 0 and (not today_note or note.path ~= today_note.path) then
        recent[#recent + 1] = note
      end
    end
    table.sort(recent, function(a, b)
      local left = tonumber(a.modified_ms) or 0
      local right = tonumber(b.modified_ms) or 0
      if left ~= right then
        return left > right
      end
      return string.lower(a.path or "") < string.lower(b.path or "")
    end)
    y = add_section(page, y, "Recent notes")
    if #recent == 0 then
      y = add_hint(page, y, "No recent notes yet.")
    else
      local row_h = math.max(28, base * 2.2)
      for index = 1, math.min(#recent, options.recent) do
        local note = recent[index]
        add_text(
          page,
          fit_text(note.title or note.path or "", max_chars(page, 8, base)),
          8,
          y + 1,
          base,
          "text"
        )
        add_text(
          page,
          fit_text(note.path or "", max_chars(page, 8, small)),
          8,
          y + base * 1.35 + 2,
          small,
          "text-muted"
        )
        page.hits[#page.hits + 1] = {
          id = "open:" .. note.path,
          x = 4,
          y = y,
          w = math.max(page.width - 8, 40),
          h = row_h,
        }
        y = y + row_h
      end
      y = y + 4
    end
  end

  -- Open tasks
  if options.task_limit > 0 then
    local open = {}
    for _, task in ipairs(tasks) do
      if not task.done then
        open[#open + 1] = task
      end
    end
    table.sort(open, function(a, b)
      local a_today = today_note and a.path == today_note.path
      local b_today = today_note and b.path == today_note.path
      if a_today ~= b_today then
        return a_today
      end
      local left = by_path[a.path]
      local right = by_path[b.path]
      local lm = left and tonumber(left.modified_ms) or 0
      local rm = right and tonumber(right.modified_ms) or 0
      if lm ~= rm then
        return lm > rm
      end
      local lp = string.lower(a.path or "")
      local rp = string.lower(b.path or "")
      if lp ~= rp then
        return lp < rp
      end
      return (a.line or 0) < (b.line or 0)
    end)
    y = add_section(page, y, "Open tasks")
    if #open == 0 then
      y = add_hint(page, y, "No open tasks.")
    else
      local row_h = math.max(30, base * 2.4)
      local box = clamp(base, 11, 15)
      local text_x = 8 + box + 8
      for index = 1, math.min(#open, options.task_limit) do
        local task = open[index]
        local box_y = y + 2
        add_rect(page, 8, box_y, box, box, 3, nil, "text-muted", 1.4)
        add_text(
          page,
          fit_text(task.text or "", max_chars(page, text_x, base)),
          text_x,
          y + 1,
          base,
          "text"
        )
        local where = task.title or note_stem(task.path)
        if task.path and task.line then
          where = where .. ":" .. task.line
        end
        add_text(
          page,
          fit_text(where, max_chars(page, text_x, small)),
          text_x,
          y + base * 1.35 + 2,
          small,
          "text-muted"
        )
        if task.path and task.line then
          page.hits[#page.hits + 1] = {
            id = "task:" .. task.path .. "|" .. task.line,
            x = 4,
            y = y,
            w = math.max(page.width - 8, 40),
            h = row_h,
          }
        end
        y = y + row_h
      end
    end
  end

  return finish(page)
end

local function render_block(ctx)
  return render_dashboard(ctx, parse_block(ctx.body), "", false)
end

local function render_tab(ctx)
  local options = parse_block("")
  options.recent = 5
  options.task_limit = 5
  return render_dashboard(ctx, options, ctx.query or "", true)
end

milly.block("today", render_block, { notes = true, tasks = true })
milly.block("daily", render_block, { notes = true, tasks = true })
milly.tab("today", "Today", render_tab, {
  notes = true,
  tasks = true,
  omnibox = "Search notes…",
})
milly.command("today.open", "Today: open dashboard", function()
  return { tab = "today" }
end, { ribbon = true, menus = {} })
