-- FSRS cards panel: list due Markdown flashcard notes and emit review hits.
-- Cards stay regular notes; the host writes the FSRS schedule fields on click.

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
  local text = trim(tostring(value)):lower()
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
    deck = "",
    tag = "",
    search = "",
    limit = 10,
    new_limit = 5,
    answer = true,
    undo = true,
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
          elseif key == "deck" then
            options.deck = string.lower(value)
          elseif key == "tag" then
            options.tag = string.lower(value:gsub("^#", ""))
          elseif key == "search" or key == "query" then
            options.search = value
          elseif key == "limit" then
            local number = tonumber(value)
            if number then
              options.limit = clamp(math.floor(number), 1, 50)
            end
          elseif key == "new-limit" or key == "new_limit" then
            local number = tonumber(value)
            if number then
              options.new_limit = clamp(math.floor(number), 0, 50)
            end
          elseif key == "answer" or key == "show-answer" then
            options.answer = parse_bool(value, true)
          elseif key == "undo" then
            options.undo = parse_bool(value, true)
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

local function text_of(value)
  if type(value) == "string" then
    return trim(value)
  elseif type(value) == "number" or type(value) == "boolean" then
    return tostring(value)
  elseif type(value) == "table" and type(value[1]) == "string" then
    return trim(value[1])
  end
  return ""
end

local function num_of(value, default)
  local number = tonumber(text_of(value))
  if number == nil then
    return default or 0
  end
  return number
end

local function stem_of(path)
  local text = tostring(path or ""):gsub("\\", "/")
  local name = text:match("([^/]+)$") or text
  return (name:gsub("%.[Mm][Dd]$", ""))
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

local function is_card(note)
  if not note or not note.path then
    return false
  end
  local flag = field(note, { "fsrs", "card", "flashcard" })
  if type(flag) == "boolean" then
    if flag then
      return true
    end
  else
    local text = text_of(flag):lower()
    if text == "true" or text == "yes" or text == "1" or text == "on" then
      return true
    end
  end
  local kind = text_of(field(note, { "type", "kind" })):lower()
  if kind == "card" or kind == "flashcard" then
    return true
  end
  local deck = text_of(field(note, { "deck" }))
  return deck ~= ""
end

local function card_info(note, today)
  local state = text_of(field(note, { "state", "fsrs_state" })):lower()
  local reps = num_of(field(note, { "reps", "reviews" }), 0)
  local lapses = num_of(field(note, { "lapses" }), 0)
  if state == "" then
    state = reps > 0 and "review" or "new"
  end
  local due = text_of(field(note, { "due", "next_review" }))
  local last = text_of(field(note, { "last_review", "reviewed" }))
  local front = text_of(field(note, { "front", "question", "q" }))
  if front == "" then
    front = trim(note.title or "") ~= "" and trim(note.title) or stem_of(note.path)
  end
  local back = text_of(field(note, { "back", "answer", "a" }))
  local deck = text_of(field(note, { "deck" }))
  local reviewed_today = today ~= "" and last:gsub(" .*$", "") == today
  local is_new = state == "new" or reps == 0
  local is_due = false
  if not reviewed_today then
    if is_new then
      is_due = due == "" or due <= today
    else
      is_due = due == "" or due <= today
    end
  end
  return {
    note = note,
    path = note.path,
    title = note.title or stem_of(note.path),
    front = front,
    back = back,
    deck = deck,
    state = state,
    due = due,
    last_review = last,
    reps = reps,
    lapses = lapses,
    is_new = is_new,
    is_due = is_due,
    reviewed_today = reviewed_today,
    search = string.lower(table.concat({ front, back, deck, note.path or "", state }, " ")),
  }
end

local function render(ctx)
  local options = parse_block(ctx.body)
  local page = new_page(ctx)
  local base = page.base
  local small = math.max(9, base - 3)
  local y = 8
  local today = tostring(ctx.today or "")

  add_text(
    page,
    fit_text(options.title or "FSRS cards", max_chars(page, 8, base + 2)),
    8,
    y,
    base + 2,
    "text"
  )
  y = y + (base + 2) * 1.55

  if options.undo then
    local label = "Undo"
    local width = est_width(label, small) + 12
    add_text(page, label, 8, y, small, "text-muted")
    page.hits[#page.hits + 1] = {
      id = "undo:fsrs",
      x = 4,
      y = y - 4,
      w = width,
      h = small + 12,
    }
    y = y + small + 12
  end

  local cards = {}
  local total = 0
  for _, note in ipairs(ctx.notes or {}) do
    if is_card(note) then
      local card = card_info(note, today)
      local deck_ok = options.deck == "" or string.lower(card.deck) == options.deck
      local tag_ok = options.tag == ""
      if not tag_ok then
        for _, tag in ipairs(tags_of(note)) do
          if string.lower(tag) == options.tag then
            tag_ok = true
            break
          end
        end
      end
      local needle = string.lower(options.search)
      local search_ok = needle == "" or card.search:find(needle, 1, true) ~= nil
      if deck_ok and tag_ok and search_ok then
        total = total + 1
        cards[#cards + 1] = card
      end
    end
  end

  if total == 0 then
    y = add_hint(page, y, "No flashcards yet. Add fsrs: true, deck: and back: frontmatter to a Markdown note.")
    return finish(page)
  end

  local due_reviews = {}
  local new_cards = {}
  local reviewed_today = 0
  for _, card in ipairs(cards) do
    if card.reviewed_today then
      reviewed_today = reviewed_today + 1
    elseif card.is_due then
      if card.is_new then
        new_cards[#new_cards + 1] = card
      else
        due_reviews[#due_reviews + 1] = card
      end
    end
  end
  table.sort(due_reviews, function(a, b)
    if a.due ~= b.due then
      return a.due < b.due
    end
    return string.lower(a.path) < string.lower(b.path)
  end)
  table.sort(new_cards, function(a, b)
    return string.lower(a.path) < string.lower(b.path)
  end)

  local total_due = #due_reviews + #new_cards
  local queue = {}
  for index = 1, math.min(#due_reviews, options.limit) do
    queue[#queue + 1] = due_reviews[index]
  end
  local room = options.limit - #queue
  if room > 0 and options.new_limit > 0 then
    for index = 1, math.min(#new_cards, math.min(room, options.new_limit)) do
      queue[#queue + 1] = new_cards[index]
    end
  end

  local summary = total
    .. (total == 1 and " card" or " cards")
    .. " - "
    .. total_due
    .. " due ("
    .. #due_reviews
    .. " review, "
    .. #new_cards
    .. " new)"
    .. " - "
    .. reviewed_today
    .. " reviewed today"
  add_text(
    page,
    fit_text(summary, max_chars(page, 8, math.max(10, base - 2))),
    8,
    y,
    math.max(10, base - 2),
    "text-muted"
  )
  y = y + math.max(16, base * 1.55)

  if #queue == 0 then
    local message = total_due == 0 and "No cards due today." or "Daily limit reached."
    y = add_hint(page, y, message)
    return finish(page)
  end

  local title_size = base + 1
  for _, card in ipairs(queue) do
    local title = fit_text(card.front ~= "" and card.front or card.title, max_chars(page, 8, title_size))
    add_text(page, title, 8, y + 1, title_size, "text")

    local chip_x = 8
    local chip_y = y + title_size * 1.45 + 2
    chip_x = add_chip(page, card.state == "" and "new" or card.state, chip_x, chip_y, small, card.is_new and "accent" or "text-muted")
    if card.deck ~= "" then
      chip_x = add_chip(page, fit_text(card.deck, 14), chip_x, chip_y, small, "text-muted")
    end
    if card.due ~= "" then
      chip_x = add_chip(page, "due " .. fit_text(card.due, 10), chip_x, chip_y, small, "text-muted")
    end
    if card.reps > 0 then
      chip_x = add_chip(page, "x" .. card.reps, chip_x, chip_y, small, "text-muted")
    end

    local cursor_y = chip_y + small + 10
    if options.answer and card.back ~= "" then
      add_text(
        page,
        fit_text(card.back, max_chars(page, 8, small)),
        8,
        cursor_y,
        small,
        "text-muted"
      )
      cursor_y = cursor_y + small * 1.5
    end

    local action_y = cursor_y + 2
    local action_x = 8
    local function grade_chip(label, rating)
      local text = label
      local width = est_width(text, small) + 10
      if action_x + width + 4 > page.width - 8 then
        return
      end
      add_chip(page, text, action_x, action_y, small, "accent")
      page.hits[#page.hits + 1] = {
        id = "review:" .. card.path .. "|" .. rating,
        x = action_x - 2,
        y = action_y - 2,
        w = width + 4,
        h = small + 10,
      }
      action_x = action_x + width + 4
    end
    grade_chip("Again", "again")
    grade_chip("Hard", "hard")
    grade_chip("Good", "good")
    grade_chip("Easy", "easy")

    local row_h = math.max(34, action_y + small + 10 - y)
    page.hits[#page.hits + 1] = {
      id = "open:" .. card.path,
      x = 4,
      y = y,
      w = math.max(page.width - 8, 40),
      h = row_h,
    }
    y = y + row_h
  end

  return finish(page)
end

milly.block("fsrs", render, { notes = true })
milly.block("cards", render, { notes = true })
milly.block("flashcards", render, { notes = true })
