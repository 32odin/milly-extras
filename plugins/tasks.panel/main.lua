-- Task panel: render indexed Markdown tasks from the vault as a checklist.
-- Toggling a checkbox is handled by the host through the `task:` scene hit;
-- the plugin only reads tasks supplied in `ctx.tasks`.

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

local function add_check_path(page, x, y, size, color, width)
  page.items[#page.items + 1] = {
    path = {
      segments = {
        { move = { x + size * 0.24, y + size * 0.52 } },
        { line = { x + size * 0.44, y + size * 0.72 } },
        { line = { x + size * 0.78, y + size * 0.30 } },
      },
      stroke = color,
      stroke_width = width or 1.8,
    },
  }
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
    status = "open",
    path = "",
    search = "",
    limit = 50,
    group = true,
    sort = "note",
    invalid_status = nil,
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
          elseif key == "status" or key == "filter" then
            local status = value:lower()
            if status == "open" or status == "todo" then
              options.status = "open"
            elseif status == "done" or status == "closed" then
              options.status = "done"
            elseif status == "all" then
              options.status = "all"
            else
              options.invalid_status = value
            end
          elseif key == "path" or key == "folder" then
            options.path = value
          elseif key == "search" or key == "query" then
            options.search = value
          elseif key == "limit" then
            local number = tonumber(value)
            if number then
              options.limit = clamp(math.floor(number), 1, 200)
            end
          elseif key == "sort" or key == "order" then
            local sort = value:lower()
            if sort == "note" or sort == "text" or sort == "status" then
              options.sort = sort
            end
          elseif key == "group" or key == "group_by_note" then
            options.group = parse_bool(value, true)
          end
        end
      else
        terms[#terms + 1] = text
      end
    end
  end
  if #terms > 0 then
    local extra = table.concat(terms, " ")
    options.search = trim(options.search .. " " .. extra)
  end
  return options
end

local function matches(task, options)
  local done = task.done == true
  if options.status == "open" and done then
    return false
  end
  if options.status == "done" and not done then
    return false
  end
  local path = string.lower(task.path or "")
  local title = string.lower(task.title or "")
  if options.path ~= "" then
    local needle = string.lower(options.path)
    if not path:find(needle, 1, true) and not title:find(needle, 1, true) then
      return false
    end
  end
  if options.search ~= "" then
    local needle = string.lower(options.search)
    local haystack = path .. " " .. title .. " " .. string.lower(task.text or "")
    if not haystack:find(needle, 1, true) then
      return false
    end
  end
  return true
end

local function sort_tasks(tasks, sort)
  table.sort(tasks, function(a, b)
    if sort == "status" and a.done ~= b.done then
      return a.done ~= true
    end
    if sort == "text" then
      local left = string.lower(a.text or "")
      local right = string.lower(b.text or "")
      if left ~= right then
        return left < right
      end
    end
    local left = string.lower(a.path or "")
    local right = string.lower(b.path or "")
    if left ~= right then
      return left < right
    end
    return (a.line or 0) < (b.line or 0)
  end)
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
  add_text(page, fit_text(message, max_chars(page, 8, page.base)), 8, y, math.max(10, page.base - 2), "text-muted")
  return y + math.max(14, page.base * 1.4)
end

local function finish(page, height)
  local scene = page.items
  scene.hits = page.hits
  return { scene = scene }
end

local function render(ctx)
  local options = parse_block(ctx.body)
  local page = new_page(ctx)
  local base = page.base
  local y = 8

  if options.title then
    add_text(page, fit_text(options.title, max_chars(page, 8, base + 2)), 8, y, base + 2, "text")
    y = y + (base + 2) * 1.55
  end

  if options.invalid_status then
    y = add_hint(page, y, "Unknown @status `" .. options.invalid_status .. "`. Use open, done or all.")
    return finish(page, y + 4)
  end

  local tasks = ctx.tasks or {}
  local total = #tasks
  local open_count = 0
  local done_count = 0
  local visible = {}
  for _, task in ipairs(tasks) do
    if task.done then
      done_count = done_count + 1
    else
      open_count = open_count + 1
    end
    if matches(task, options) then
      visible[#visible + 1] = task
    end
  end
  sort_tasks(visible, options.sort)
  local matched = #visible
  if matched > options.limit then
    local limited = {}
    for index = 1, options.limit do
      limited[index] = visible[index]
    end
    visible = limited
  end

  if total == 0 then
    y = add_hint(page, y, "No Markdown tasks found in this scope.")
    return finish(page, y + 4)
  end

  local summary = "Showing " .. #visible .. " of " .. total .. " · " .. open_count .. " open · " .. done_count .. " done"
  add_text(page, fit_text(summary, max_chars(page, 8, math.max(10, base - 2))), 8, y, math.max(10, base - 2), "text-muted")
  y = y + math.max(16, base * 1.55)

  if #visible == 0 then
    y = add_hint(page, y, "No tasks match this filter.")
    return finish(page, y + 4)
  end

  local box = clamp(base, 12, 16)
  local row_h = math.max(24, base * 1.75)
  local text_x = 8 + box + 8
  local last_path = nil
  local row_chars = max_chars(page, text_x, base)

  for _, task in ipairs(visible) do
    local path = task.path or ""
    if options.group and path ~= last_path then
      if last_path ~= nil then
        y = y + 4
      end
      local label = task.title
      if label == nil or label == "" then
        label = path
      end
      add_text(page, fit_text(label, max_chars(page, 8, math.max(10, base - 1))), 8, y, math.max(10, base - 1), "text-muted")
      y = y + math.max(14, base * 1.35)
      last_path = path
    end

    local bx = 8
    local by = y + (row_h - box) / 2
    local done = task.done == true
    if done then
      add_rect(page, bx, by, box, box, 3, nil, "accent", 1.6)
      add_check_path(page, bx, by, box, "accent", 1.8)
    else
      add_rect(page, bx, by, box, box, 3, nil, "text-muted", 1.4)
    end

    local label = task.text or ""
    add_text(
      page,
      fit_text(label, row_chars),
      text_x,
      y + (row_h - base) / 2 - 1,
      base,
      done and "text-muted" or "text"
    )
    if task.path and task.line then
      page.hits[#page.hits + 1] = {
        id = "task:" .. task.path .. "|" .. task.line,
        x = 4,
        y = y,
        w = 28,
        h = row_h,
      }
    end
    y = y + row_h
  end

  return finish(page, y + 8)
end

milly.block("tasks", render, { tasks = true })
milly.block("task", render, { tasks = true })
