-- Bases calendar view: place notes with an ISO date property on month grids.
-- Parses the small YAML subset needed for view options and draws everything
-- through the neutral Scene API with theme tokens.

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

local function wrap_lines(value, size, max_width, max_lines)
  value = tostring(value or ""):gsub("%s+", " ")
  if trim(value) == "" then
    return {}
  end
  local result = {}
  local current = ""
  for word in value:gmatch("%S+") do
    local candidate = current == "" and word or (current .. " " .. word)
    if current ~= "" and est_width(candidate, size) > max_width then
      result[#result + 1] = fit_text_width(current, size, max_width)
      current = word
    else
      current = candidate
    end
  end
  if current ~= "" then
    result[#result + 1] = fit_text_width(current, size, max_width)
  end
  if max_lines and #result > max_lines then
    local cut = {}
    for i = 1, max_lines do
      cut[i] = result[i]
    end
    cut[max_lines] = fit_text_width(result[max_lines] .. " …", size, max_width)
    return cut
  end
  return result
end

local function indent_of(line)
  local spaces = line:match("^(%s*)") or ""
  return #spaces
end

local function is_blank(line)
  local text = trim(line)
  return text == "" or text:sub(1, 1) == "#"
end

local function unquote(value)
  value = trim(value)
  local first = value:sub(1, 1)
  if (first == '"' or first == "'") and #value >= 2 and value:sub(-1) == first then
    value = value:sub(2, -2)
    if first == "'" then
      value = value:gsub("''", "'")
    end
    return value
  end
  value = value:gsub("%s+#.*$", "")
  return trim(value)
end

local function parse_inline_list(value)
  value = trim(value)
  local inner = value:match("^%[(.*)%]$")
  if not inner then
    return nil
  end
  local out = {}
  if trim(inner) == "" then
    return out
  end
  for part in (inner .. ","):gmatch("(.-),") do
    local item_value = unquote(part)
    if item_value ~= "" then
      out[#out + 1] = item_value
    end
  end
  return out
end

local function key_value(trimmed)
  local key, value = trimmed:match("^([%w_%-%.]+)%s*:%s*(.-)%s*$")
  if not key then
    return nil, nil
  end
  return key:lower(), value
end

local function parse_properties(lines)
  local properties = {}
  for index, line in ipairs(lines) do
    if indent_of(line) == 0 and trim(line):match("^properties%s*:") then
      local child_indent = nil
      for next_index = index + 1, #lines do
        local child = lines[next_index]
        if not is_blank(child) then
          local ind = indent_of(child)
          if ind == 0 then
            break
          end
          if not child_indent then
            child_indent = ind
          end
          if ind == child_indent then
            local text = trim(child)
            local key = text:match("^([^:]+):")
            if key then
              local name = unquote(key)
              if name ~= "" then
                properties[#properties + 1] = name
              end
            end
          end
        end
      end
      break
    end
  end
  return properties
end

local function first_view_block(lines)
  for index, line in ipairs(lines) do
    if indent_of(line) == 0 and trim(line):match("^views%s*:") then
      for candidate = index + 1, #lines do
        local raw = lines[candidate]
        local text = trim(raw)
        if not is_blank(raw) then
          local ind = indent_of(raw)
          if ind == 0 and not text:match("^%-") then
            return nil
          end
          if text:match("^%-") then
            local base_indent = ind
            local block = {
              { indent = base_indent + 2, text = trim(text:gsub("^%-%s*", "")) },
            }
            for next_index = candidate + 1, #lines do
              local child = lines[next_index]
              local child_text = trim(child)
              if not is_blank(child) then
                local child_indent = indent_of(child)
                if child_indent <= base_indent then
                  break
                end
                block[#block + 1] = { indent = child_indent, text = child_text }
              end
            end
            return block
          end
        end
      end
      return nil
    end
  end
  return nil
end

local function parse_view_block(block)
  local cfg = {
    order = {},
    card_width = nil,
    limit = nil,
    group_by = nil,
    date = nil,
  }
  if not block or #block == 0 then
    return cfg
  end
  local key_indent = block[1].indent

  local function block_items(index)
    local items = {}
    for next_index = index + 1, #block do
      local child = block[next_index]
      if child.indent <= key_indent then
        break
      end
      local item = child.text:match("^%-%s*(.+)$")
      if item then
        local value = unquote(item)
        if value ~= "" then
          items[#items + 1] = value
        end
      end
    end
    return items
  end

  for index, line in ipairs(block) do
    if line.indent == key_indent then
      local key, value = key_value(line.text)
      if key == "order" then
        local list = parse_inline_list(value)
        if list then
          cfg.order = list
        else
          cfg.order = block_items(index)
        end
      elseif key == "limit" then
        local number = tonumber(unquote(value))
        if number then
          cfg.limit = math.max(1, math.floor(number))
        end
      elseif key == "cardwidth" or key == "cardsize" then
        local number = tonumber(unquote(value))
        if number then
          cfg.card_width = clamp(number, 120, 480)
        end
      elseif key == "groupby" then
        local prop = unquote(value)
        if prop:match("^%s*{") then
          local nested = prop:match("property%s*:%s*([^,}]+)")
          if nested then
            cfg.group_by = unquote(nested)
          end
        elseif prop ~= "" then
          cfg.group_by = prop
        else
          for next_index = index + 1, #block do
            local child = block[next_index]
            if child.indent <= key_indent then
              break
            end
            local child_key, child_value = key_value(child.text)
            if child_key == "property" and child_value then
              local nested = unquote(child_value)
              if nested ~= "" then
                cfg.group_by = nested
              end
              break
            end
          end
        end
      elseif key == "date" or key == "dateproperty" then
        local prop = unquote(value)
        if prop ~= "" then
          cfg.date = prop
        else
          for next_index = index + 1, #block do
            local child = block[next_index]
            if child.indent <= key_indent then
              break
            end
            local child_key, child_value = key_value(child.text)
            if child_key == "property" and child_value then
              local nested = unquote(child_value)
              if nested ~= "" then
                cfg.date = nested
              end
              break
            end
          end
        end
      end
    end
  end
  return cfg
end

local function parse_view(body)
  local lines = split_lines(body)
  local cfg = parse_view_block(first_view_block(lines))
  if #cfg.order == 0 then
    cfg.order = parse_properties(lines)
  end
  return cfg
end

local function field(note, name)
  if not note then
    return nil
  end
  local lower = tostring(name):lower()
  if lower == "file.name" or lower == "name" then
    return note.title
  end
  if lower == "file.path" or lower == "path" then
    return note.path
  end
  if lower == "file.folder" or lower == "folder" then
    local path = tostring(note.path or ""):gsub("\\", "/")
    return path:match("^(.*)/[^/]+$") or ""
  end
  for key, value in pairs(note.fields or {}) do
    if tostring(key):lower() == lower then
      return value
    end
  end
  return nil
end

local function value_text(value)
  if value == nil then
    return ""
  end
  if type(value) == "table" then
    local parts = {}
    for _, item in ipairs(value) do
      parts[#parts + 1] = tostring(item)
    end
    return table.concat(parts, ", ")
  end
  if type(value) == "number" then
    if value == math.floor(value) then
      return tostring(math.floor(value))
    end
    return tostring(value)
  end
  if type(value) == "boolean" then
    return value and "yes" or "no"
  end
  return tostring(value)
end

local function days_in_month(year, month)
  local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
  if month == 2 and ((year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0) then
    return 29
  end
  return days[month]
end

local function weekday_sunday0(year, month, day)
  local offsets = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
  if month < 3 then
    year = year - 1
  end
  return (year + math.floor(year / 4) - math.floor(year / 100) + math.floor(year / 400) + offsets[month] + day) % 7
end

local function iso_date(value)
  local text = value_text(value)
  local year, month, day = text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
  if not year then
    return nil
  end
  year = tonumber(year)
  month = tonumber(month)
  day = tonumber(day)
  if year < 1 or month < 1 or month > 12 then
    return nil
  end
  if day < 1 or day > days_in_month(year, month) then
    return nil
  end
  return year, month, day
end

local function has_valid_date(notes, property)
  for _, note in ipairs(notes) do
    if iso_date(field(note, property)) then
      return true
    end
  end
  return false
end

local function find_date_property(notes, wanted)
  if wanted and wanted ~= "" then
    return wanted, has_valid_date(notes, wanted)
  end
  for _, candidate in ipairs({ "date", "due", "created", "updated", "scheduled" }) do
    if has_valid_date(notes, candidate) then
      return candidate, true
    end
  end
  local seen = {}
  local keys = {}
  for _, note in ipairs(notes) do
    for key, _ in pairs(note.fields or {}) do
      local lower = tostring(key):lower()
      if not seen[lower] then
        seen[lower] = true
        keys[#keys + 1] = tostring(key)
      end
    end
  end
  table.sort(keys, function(a, b)
    return tostring(a):lower() < tostring(b):lower()
  end)
  for _, key in ipairs(keys) do
    if has_valid_date(notes, key) then
      return key, true
    end
  end
  return nil, false
end

local month_names = {
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
}
local weekday_names = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

local function render(ctx)
  local scene = {}
  local base = clamp(tonumber(ctx.font_size) or 14, 10, 18)
  local width = math.max(260, tonumber(ctx.width) or 520)
  local cfg = parse_view(ctx.body)
  local notes = ctx.notes or {}
  if cfg.limit and #notes > cfg.limit then
    local limited = {}
    for index = 1, cfg.limit do
      limited[index] = notes[index]
    end
    notes = limited
  end
  if #notes == 0 then
    add_text(scene, "No notes match this base.", 4, 4, base, "text-muted")
    return { scene = scene }
  end

  local date_property, has_dates = find_date_property(notes, cfg.date)
  if not date_property or not has_dates then
    local message = "No notes with a valid date."
    if cfg.date and cfg.date ~= "" then
      message = "No notes with a valid date in `" .. cfg.date .. "`."
    end
    add_text(scene, message, 4, 4, base, "text-muted")
    return { scene = scene }
  end

  local months = {}
  local month_keys = {}
  for _, note in ipairs(notes) do
    local year, month, day = iso_date(field(note, date_property))
    if year then
      local key = string.format("%04d-%02d", year, month)
      local bucket = months[key]
      if not bucket then
        bucket = { year = year, month = month, days = {}, count = 0 }
        months[key] = bucket
        month_keys[#month_keys + 1] = key
      end
      local day_notes = bucket.days[day]
      if not day_notes then
        day_notes = {}
        bucket.days[day] = day_notes
      end
      day_notes[#day_notes + 1] = note
      bucket.count = bucket.count + 1
    end
  end
  table.sort(month_keys)
  for _, key in ipairs(month_keys) do
    local bucket = months[key]
    for _, day_notes in pairs(bucket.days) do
      table.sort(day_notes, function(a, b)
        return tostring(a.title or ""):lower() < tostring(b.title or ""):lower()
      end)
    end
  end

  local outer = 4
  local panel_width = math.min(width - outer * 2, 560)
  if panel_width < 200 then
    panel_width = math.max(160, width - outer * 2)
  end
  local pad = 12
  local inner_width = panel_width - pad * 2
  local cell_gap = 2
  local cell_width = (inner_width - cell_gap * 6) / 7
  local cell_height = clamp(cell_width * 0.85 + 22, 42, 78)
  local header_size = base + 2
  local header_height = header_size * 1.6
  local weekday_size = math.max(9, base - 2)
  local weekday_height = weekday_size * 1.6
  local day_size = math.max(9, base - 3)
  local day_height = day_size * 1.35
  local event_size = math.max(8, base - 4)
  local event_height = event_size * 1.35
  local max_events = math.max(0, math.floor((cell_height - 6 - day_height) / event_height))
  max_events = math.min(max_events, 4)

  local y = outer
  for _, key in ipairs(month_keys) do
    local bucket = months[key]
    local offset = (weekday_sunday0(bucket.year, bucket.month, 1) + 6) % 7
    local days = days_in_month(bucket.year, bucket.month)
    local rows = math.ceil((offset + days) / 7)
    local grid_height = rows * cell_height + (rows - 1) * cell_gap
    local panel_height = pad + header_height + weekday_height + grid_height + pad
    add_rect(scene, outer, y, panel_width, panel_height, 8, "surface", "text-muted", 0.8)
    local header = month_names[bucket.month] .. " " .. tostring(bucket.year) .. " (" .. bucket.count .. ")"
    add_text(scene, fit_text_width(header, header_size, inner_width), outer + pad, y + pad, header_size, "accent")
    local weekday_y = y + pad + header_height
    for column = 1, 7 do
      local label = weekday_names[column]
      local label_width = est_width(label, weekday_size)
      local cell_x = outer + pad + (column - 1) * (cell_width + cell_gap)
      local text_x = cell_x + math.max(0, (cell_width - label_width) / 2)
      add_text(scene, label, text_x, weekday_y, weekday_size, "text-muted")
    end
    local grid_y = weekday_y + weekday_height
    for day = 1, days do
      local cell_index = offset + day - 1
      local row = math.floor(cell_index / 7)
      local column = cell_index % 7
      local cell_x = outer + pad + column * (cell_width + cell_gap)
      local cell_y = grid_y + row * (cell_height + cell_gap)
      local day_notes = bucket.days[day]
      local has_notes = day_notes ~= nil and #day_notes > 0
      add_rect(
        scene,
        cell_x,
        cell_y,
        cell_width,
        cell_height,
        4,
        "background",
        has_notes and "accent" or nil,
        0.8
      )
      add_text(scene, tostring(day), cell_x + 4, cell_y + 3, day_size, has_notes and "accent" or "text-muted")
      if has_notes and max_events > 0 then
        local text_y = cell_y + 3 + day_height
        local shown = math.min(#day_notes, max_events)
        for index = 1, shown do
          local label = tostring(day_notes[index].title or day_notes[index].path or "?")
          if index == max_events and #day_notes > max_events then
            label = "+" .. tostring(#day_notes - (max_events - 1)) .. " more"
          end
          add_text(
            scene,
            fit_text_width(label, event_size, cell_width - 6),
            cell_x + 3,
            text_y,
            event_size,
            "text"
          )
          text_y = text_y + event_height
        end
      end
    end
    y = y + panel_height + 10
  end
  return { scene = scene }
end

milly.base_view("calendar", render)
