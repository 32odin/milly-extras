-- Bases kanban view: group notes into columns by a property and render the
-- board with cards through the neutral Scene API and theme tokens.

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

local function field_keys(notes)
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
  return keys
end

local function render(ctx)
  local scene = {}
  local base = clamp(tonumber(ctx.font_size) or 14, 10, 18)
  local width = math.max(280, tonumber(ctx.width) or 520)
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

  local group_property = cfg.group_by or "status"
  local groups = {}
  local labels = {}
  for _, note in ipairs(notes) do
    local label = trim(value_text(field(note, group_property)))
    local key = label:lower()
    local none = false
    if key == "" then
      key = "\0none"
      label = "No value"
      none = true
    end
    local group = groups[key]
    if not group then
      group = { label = label, none = none, notes = {} }
      groups[key] = group
      labels[#labels + 1] = key
    end
    group.notes[#group.notes + 1] = note
  end
  table.sort(labels, function(a, b)
    local left = groups[a]
    local right = groups[b]
    if left.none ~= right.none then
      return not left.none
    end
    return left.label:lower() < right.label:lower()
  end)

  local fields = {}
  local function excluded(key)
    local lower = key:lower()
    return lower == "file.name"
      or lower == "file.path"
      or lower == "file.folder"
      or lower == group_property:lower()
  end
  for _, key in ipairs(cfg.order) do
    if not excluded(key) then
      fields[#fields + 1] = key
    end
  end
  if #fields == 0 and #cfg.order == 0 then
    for _, key in ipairs(field_keys(notes)) do
      if not excluded(key) then
        fields[#fields + 1] = key
      end
      if #fields >= 2 then
        break
      end
    end
  end
  if #fields > 2 then
    local cut = {}
    for index = 1, 2 do
      cut[index] = fields[index]
    end
    fields = cut
  end

  local gap = 10
  local usable = math.max(120, width - 8)
  local target_column = 170
  local max_columns = math.min(4, math.max(1, math.floor((usable + gap) / (target_column + gap))))
  local columns_per_row = math.min(max_columns, #labels)
  local column_width = (usable - gap * (columns_per_row - 1)) / columns_per_row
  local pad = 10
  local title_size = base + 1
  local meta_size = math.max(9, base - 2)
  local card_pad = 8
  local column_inner = column_width - pad * 2
  local card_inner = column_inner - card_pad * 2
  local max_cards = 8

  local layouts = {}
  for _, key in ipairs(labels) do
    local group = groups[key]
    local cards = {}
    local shown = math.min(#group.notes, max_cards)
    for index = 1, shown do
      local note = group.notes[index]
      local title_lines = wrap_lines(note.title or "", title_size, card_inner, 2)
      local lines = {}
      for _, field_name in ipairs(fields) do
        local value = value_text(field(note, field_name))
        if value ~= "" then
          for _, line in ipairs(wrap_lines(field_name .. ": " .. value, meta_size, card_inner, 1)) do
            lines[#lines + 1] = line
          end
        end
        if #lines >= 3 then
          break
        end
      end
      if #lines > 3 then
        local cut = {}
        for line_index = 1, 3 do
          cut[line_index] = lines[line_index]
        end
        lines = cut
      end
      local height = card_pad * 2 + #title_lines * title_size * 1.35
      if #lines > 0 then
        height = height + 2 + #lines * meta_size * 1.35
      end
      cards[#cards + 1] = { title = title_lines, lines = lines, height = math.max(42, height) }
    end
    local header_height = title_size * 1.4 + 6
    local column_height = pad + header_height + pad
    for _, card in ipairs(cards) do
      column_height = column_height + card.height + 8
    end
    if #cards > 0 then
      column_height = column_height - 8
    end
    local more = #group.notes - shown
    if more > 0 then
      column_height = column_height + 8 + meta_size * 1.35
    end
    layouts[#layouts + 1] = {
      group = group,
      cards = cards,
      more = more,
      header_height = header_height,
      height = column_height,
    }
  end

  local y = 4
  local start = 1
  while start <= #layouts do
    local row = {}
    local row_height = 0
    for column = 1, columns_per_row do
      local layout = layouts[start + column - 1]
      if layout then
        row[column] = layout
        row_height = math.max(row_height, layout.height)
      end
    end
    for column = 1, columns_per_row do
      local layout = row[column]
      if layout then
        local x = 4 + (column - 1) * (column_width + gap)
        add_rect(scene, x, y, column_width, layout.height, 8, "background", "text-muted", 0.8)
        local header = layout.group.label .. " (" .. #layout.group.notes .. ")"
        add_text(scene, fit_text_width(header, title_size, column_inner), x + pad, y + pad, title_size, "accent")
        local card_y = y + pad + layout.header_height
        for _, card in ipairs(layout.cards) do
          add_rect(scene, x + pad, card_y, column_inner, card.height, 6, "surface", "text-muted", 0.6)
          local text_y = card_y + card_pad
          for _, line in ipairs(card.title) do
            add_text(scene, line, x + pad + card_pad, text_y, title_size, "text")
            text_y = text_y + title_size * 1.35
          end
          text_y = text_y + 2
          for _, line in ipairs(card.lines) do
            add_text(scene, line, x + pad + card_pad, text_y, meta_size, "text-muted")
            text_y = text_y + meta_size * 1.35
          end
          card_y = card_y + card.height + 8
        end
        if layout.more > 0 then
          add_text(
            scene,
            fit_text_width("… +" .. layout.more .. " more", meta_size, column_inner),
            x + pad,
            card_y,
            meta_size,
            "text-muted"
          )
        end
      end
    end
    start = start + columns_per_row
    y = y + row_height + gap
  end
  return { scene = scene }
end

milly.base_view("kanban", render)
