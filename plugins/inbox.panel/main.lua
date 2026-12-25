-- Inbox panel: a compact triage list over <vault>/Inbox (or @folder).
-- Reads note metadata and tasks from ctx (API v11) and opens notes with
-- `open:<path>` hits. No files are modified by the block.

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
    folder = "Inbox",
    tag = "",
    status = "",
    search = "",
    limit = 12,
    sort = "date",
    hints = true,
    tags = {},
    folders = {},
    archive = "Archive",
    undo = true,
    capture = true,
  }
  local terms = {}
  local function list(value)
    local out = {}
    for item in tostring(value):gmatch("[^,]+") do
      local text = trim(item)
      if text ~= "" then
        out[#out + 1] = text
      end
    end
    return out
  end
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
          elseif key == "folder" then
            if value ~= "" then
              options.folder = value
            end
          elseif key == "tag" then
            options.tag = string.lower(value:gsub("^#", ""))
          elseif key == "status" then
            options.status = string.lower(value)
          elseif key == "search" or key == "query" then
            options.search = value
          elseif key == "limit" then
            local number = tonumber(value)
            if number then
              options.limit = clamp(math.floor(number), 1, 50)
            end
          elseif key == "sort" then
            local sort = value:lower()
            if sort == "date" or sort == "modified" then
              options.sort = "date"
            elseif sort == "title" or sort == "name" then
              options.sort = "title"
            end
          elseif key == "hints" then
            options.hints = parse_bool(value, true)
          elseif key == "tags" then
            options.tags = list(value)
          elseif key == "folders" then
            options.folders = list(value)
          elseif key == "archive" then
            if value == "" or string.lower(value) == "off" or string.lower(value) == "none" then
              options.archive = ""
            else
              options.archive = value
            end
          elseif key == "undo" then
            options.undo = parse_bool(value, true)
          elseif key == "capture" then
            options.capture = parse_bool(value, true)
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

local function field(note, names)
  if not note or type(note.fields) ~= "table" then
    return nil
  end
  for key, value in pairs(note.fields) do
    local lower = string.lower(tostring(key))
    for _, name in ipairs(names) do
      if lower == name then
        return value
      end
    end
  end
  return nil
end

local function tags_of(note)
  local value = field(note, { "tags", "tag" })
  local tags = {}
  if type(value) == "string" then
    for item in value:gmatch("[^,]+") do
      local tag = trim(item):gsub("^#", "")
      if tag ~= "" then
        tags[#tags + 1] = tag
      end
    end
  elseif type(value) == "table" then
    for _, item in ipairs(value) do
      local tag = trim(tostring(item)):gsub("^#", "")
      if tag ~= "" then
        tags[#tags + 1] = tag
      end
    end
  end
  return tags
end

local function status_of(note)
  local value = field(note, { "status", "state" })
  if type(value) == "string" then
    return trim(value)
  end
  return ""
end

local function source_of(note)
  local value = field(note, { "source", "url" })
  if type(value) == "string" then
    return trim(value)
  end
  return ""
end

local function stem_of(path)
  local text = tostring(path or ""):gsub("\\", "/")
  local name = text:match("([^/]+)$") or text
  return (name:gsub("%.[Mm][Dd]$", ""))
end

local function civil_date(ms)
  local days = math.floor((tonumber(ms) or 0) / 86400000)
  local z = days + 719468
  local era = math.floor(z / 146097)
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local year = yoe + era * 400
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local day = doy - math.floor((153 * mp + 2) / 5) + 1
  local month = mp + (mp < 10 and 3 or -9)
  if month <= 2 then
    year = year + 1
  end
  return string.format("%04d-%02d-%02d", year, month, day)
end

local function date_of(note)
  local created = field(note, { "created", "date" })
  if type(created) == "string" then
    local found = trim(created):match("^(%d%d%d%d%-%d%d%-%d%d)")
    if found then
      return found
    end
  end
  local path = tostring(note.path or "")
  local from_path = path:match("(%d%d%d%d%-%d%d%-%d%d)")
  if from_path then
    return from_path
  end
  local modified = tonumber(note.modified_ms) or 0
  if modified > 0 then
    return civil_date(modified)
  end
  return ""
end

local function under_folder(path, folder)
  local lower = string.lower(tostring(path or "")):gsub("\\", "/")
  local prefix = string.lower(trim(folder)):gsub("^/+", ""):gsub("/+$", "")
  if prefix == "" then
    return true
  end
  return lower == prefix or lower:sub(1, #prefix + 1) == prefix .. "/"
end

local function hint_titles(note, all_notes, notes_by_title)
  local hints = {}
  local seen = {}
  local title = string.lower(trim(note.title or stem_of(note.path)))
  local function add(target)
    if not target or target == note.path then
      return
    end
    local name = stem_of(target)
    local key = string.lower(name)
    if key == "" or key == title or seen[key] or #hints >= 2 then
      return
    end
    seen[key] = true
    hints[#hints + 1] = name
  end

  local ref_value = field(note, { "project", "parent", "links", "related" })
  local refs = {}
  if type(ref_value) == "string" then
    refs[#refs + 1] = ref_value
  elseif type(ref_value) == "table" then
    for _, item in ipairs(ref_value) do
      refs[#refs + 1] = tostring(item)
    end
  end
  for _, ref in ipairs(refs) do
    local cleaned = trim(ref):gsub("^%[%[", ""):gsub("%]%]$", ""):gsub("^([^|]+).*$", "%1")
    local match = notes_by_title[string.lower(cleaned)]
    if match then
      add(match.path)
    end
  end
  if #hints > 0 then
    return hints
  end

  local words = {}
  for word in title:gmatch("[%w]+") do
    if utf8_len(word) >= 4 and not seen["w:" .. word] then
      seen["w:" .. word] = true
      words[#words + 1] = word
    end
  end
  for _, other in ipairs(all_notes) do
    if other.path ~= note.path then
      local other_title = string.lower(trim(other.title or stem_of(other.path)))
      for _, word in ipairs(words) do
        if other_title:find(word, 1, true) then
          add(other.path)
          break
        end
      end
    end
    if #hints >= 2 then
      break
    end
  end
  return hints
end

local function render(ctx)
  local options = parse_block(ctx.body)
  local page = new_page(ctx)
  local base = page.base
  local small = math.max(9, base - 3)
  local y = 8

  add_text(
    page,
    fit_text(options.title or "Inbox", max_chars(page, 8, base + 2)),
    8,
    y,
    base + 2,
    "text"
  )
  y = y + (base + 2) * 1.55

  local toolbar_x = 8
  if options.capture then
    local label = "+ New capture"
    add_text(page, label, toolbar_x, y, small, "accent")
    local width = est_width(label, small) + 12
    page.hits[#page.hits + 1] = {
      id = "new:" .. options.folder,
      x = toolbar_x - 4,
      y = y - 4,
      w = width,
      h = small + 12,
    }
    toolbar_x = toolbar_x + width + 4
  end
  if options.undo then
    local label = "Undo"
    local width = est_width(label, small) + 12
    if toolbar_x + width <= page.width - 8 then
      add_text(page, label, toolbar_x, y, small, "text-muted")
      page.hits[#page.hits + 1] = {
        id = "undo:inbox",
        x = toolbar_x - 4,
        y = y - 4,
        w = width,
        h = small + 12,
      }
    end
  end
  if options.capture or options.undo then
    y = y + small + 14
  end

  local notes = ctx.notes or {}
  local tasks_by_path = {}
  for _, task in ipairs(ctx.tasks or {}) do
    if task.path and not task.done then
      tasks_by_path[task.path] = (tasks_by_path[task.path] or 0) + 1
    end
  end
  local notes_by_title = {}
  for _, note in ipairs(notes) do
    if note.title and note.title ~= "" then
      notes_by_title[string.lower(trim(note.title))] = note
    end
    if note.path then
      notes_by_title[string.lower(stem_of(note.path))] = note
    end
  end

  local inbox = {}
  for _, note in ipairs(notes) do
    if note.path and under_folder(note.path, options.folder) then
      inbox[#inbox + 1] = note
    end
  end
  table.sort(inbox, function(a, b)
    local am = tonumber(a.modified_ms) or 0
    local bm = tonumber(b.modified_ms) or 0
    if am ~= bm then
      return am > bm
    end
    return string.lower(a.path or "") < string.lower(b.path or "")
  end)

  if #inbox == 0 then
    y = add_hint(page, y, "Inbox is empty. Capture a page with milly://capture or save a note in Inbox/.")
    return finish(page)
  end

  local needle = string.lower(options.search)
  local visible = {}
  for _, note in ipairs(inbox) do
    local tags = tags_of(note)
    local tag_text = string.lower(table.concat(tags, " "))
    local status = string.lower(status_of(note))
    local haystack = string.lower(table.concat({
      note.title or "",
      note.path or "",
      tag_text,
      status,
      source_of(note),
    }, " "))
    local tag_ok = options.tag == ""
    if not tag_ok then
      for _, tag in ipairs(tags) do
        if string.lower(tag) == options.tag then
          tag_ok = true
          break
        end
      end
    end
    local status_ok = options.status == "" or status == options.status
    local search_ok = needle == "" or haystack:find(needle, 1, true) ~= nil
    if tag_ok and status_ok and search_ok then
      visible[#visible + 1] = note
    end
  end

  if options.sort == "title" then
    table.sort(visible, function(a, b)
      local left = string.lower(a.title or stem_of(a.path))
      local right = string.lower(b.title or stem_of(b.path))
      if left ~= right then
        return left < right
      end
      return string.lower(a.path or "") < string.lower(b.path or "")
    end)
  end

  local matched = #visible
  if matched > options.limit then
    local limited = {}
    for position = 1, options.limit do
      limited[position] = visible[position]
    end
    visible = limited
  end

  local summary = #inbox .. (#inbox == 1 and " inbox note" or " inbox notes")
  if matched ~= #inbox then
    summary = summary .. " - showing " .. #visible .. " of " .. matched
  elseif #visible ~= #inbox then
    summary = summary .. " - showing " .. #visible
  end
  add_text(
    page,
    fit_text(summary, max_chars(page, 8, math.max(10, base - 2))),
    8,
    y,
    math.max(10, base - 2),
    "text-muted"
  )
  y = y + math.max(16, base * 1.55)

  if #visible == 0 then
    y = add_hint(page, y, "No inbox notes match this filter.")
    return finish(page)
  end

  local title_size = base + 1
  local has_actions = #options.tags > 0 or #options.folders > 0 or options.archive ~= ""
  for _, note in ipairs(visible) do
    local title = fit_text(note.title or stem_of(note.path), max_chars(page, 8, title_size))
    add_text(page, title, 8, y + 1, title_size, "text")

    local date = date_of(note)
    if date ~= "" then
      local date_text = fit_text(date, 10)
      add_text(
        page,
        date_text,
        math.max(8, page.width - est_width(date_text, small) - 8),
        y + 3,
        small,
        "text-muted"
      )
    end

    local chip_x = 8
    local chip_y = y + title_size * 1.45 + 2
    local tags = tags_of(note)
    for index = 1, math.min(#tags, 3) do
      chip_x = add_chip(page, "#" .. tags[index], chip_x, chip_y, small, "accent")
    end
    local status = status_of(note)
    if status ~= "" then
      chip_x = add_chip(page, fit_text(status, 12), chip_x, chip_y, small, "text-muted")
    end
    local open_tasks = tasks_by_path[note.path] or 0
    if open_tasks > 0 then
      chip_x = add_chip(
        page,
        open_tasks .. (open_tasks == 1 and " task" or " tasks"),
        chip_x,
        chip_y,
        small,
        "text-muted"
      )
    end

    local detail_y = chip_y + small + 10
    local path_detail = note.path or ""
    add_text(
      page,
      fit_text(path_detail, max_chars(page, 8, small)),
      8,
      detail_y,
      small,
      "text-muted"
    )
    local cursor_y = detail_y + small * 1.5
    if options.hints then
      local hints = hint_titles(note, notes, notes_by_title)
      local hint_text = #hints > 0 and ("Links: [[" .. table.concat(hints, "]], [[") .. "]]")
        or "Links: none yet"
      add_text(
        page,
        fit_text(hint_text, max_chars(page, 8, small)),
        8,
        cursor_y,
        small,
        "text-muted"
      )
      cursor_y = cursor_y + small * 1.5
    end

    if has_actions and note.path then
      local action_y = cursor_y + 2
      local action_x = 8
      local function action_chip(label, id, color)
        local text = fit_text(label, 18)
        if action_x + est_width(text, small) + 16 > page.width - 8 then
          return
        end
        local width = est_width(text, small) + 10
        add_chip(page, text, action_x, action_y, small, color)
        page.hits[#page.hits + 1] = {
          id = id,
          x = action_x - 2,
          y = action_y - 2,
          w = width + 4,
          h = small + 10,
        }
        action_x = action_x + width + 4
      end
      for _, tag in ipairs(options.tags) do
        action_chip("+" .. tag, "tag:" .. note.path .. "|" .. tag, "accent")
      end
      for _, folder in ipairs(options.folders) do
        action_chip("Move: " .. folder, "move:" .. note.path .. "|" .. folder, "text")
      end
      if options.archive ~= "" then
        action_chip("Archive", "move:" .. note.path .. "|" .. options.archive, "accent")
      end
      cursor_y = action_y + small + 10
    else
      cursor_y = cursor_y + 4
    end

    local row_h = math.max(34, cursor_y - y)
    if note.path then
      page.hits[#page.hits + 1] = {
        id = "open:" .. note.path,
        x = 4,
        y = y,
        w = math.max(page.width - 8, 40),
        h = row_h,
      }
    end
    y = y + row_h
  end

  return finish(page)
end

milly.block("inbox", render, { notes = true, tasks = true })
milly.block("triage", render, { notes = true, tasks = true })
