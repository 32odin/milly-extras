-- Lua 5.4 tests for milly-extras packs and shared helpers.
-- Usage: lua5.4 scripts/lua/run_tests.lua <repo-root> [plugin-id ...]

local root = arg[1]
assert(root, "usage: lua5.4 scripts/lua/run_tests.lua <repo-root> [plugin-id ...]")
assert(_VERSION == "Lua 5.4", "Lua 5.4 is required, got " .. _VERSION)

local plugin_names = {}
for index = 2, #arg do
  plugin_names[#plugin_names + 1] = arg[index]
end
assert(#plugin_names > 0, "no plugin ids passed")

local passed = 0
local failed = 0

local function fail(message, level)
  error(message, (level or 1) + 1)
end

local function check(value, message)
  if not value then
    fail(message or "assertion failed", 2)
  end
end

local function eq(actual, expected, message)
  if actual ~= expected then
    fail(
      (message or "values differ")
        .. ": expected "
        .. tostring(expected)
        .. ", got "
        .. tostring(actual),
      2
    )
  end
end

local function near(actual, expected, message)
  if type(actual) ~= "number" or math.abs(actual - expected) > 0.001 then
    fail(
      (message or "numbers differ")
        .. ": expected "
        .. tostring(expected)
        .. ", got "
        .. tostring(actual),
      2
    )
  end
end

local function test(name, fn)
  local ok, err = xpcall(fn, function(message)
    return debug.traceback(tostring(message), 2)
  end)
  if ok then
    passed = passed + 1
    io.write("ok - " .. name .. "\n")
  else
    failed = failed + 1
    io.write("not ok - " .. name .. "\n" .. tostring(err) .. "\n")
  end
end

local function read_file(path)
  local handle, err = io.open(path, "rb")
  if not handle then
    fail("cannot read " .. path .. ": " .. tostring(err), 2)
  end
  local data = handle:read("*a")
  handle:close()
  return data
end

local function stdlib_functions()
  local source = read_file(root .. "/scripts/stdlib.lua")
  source = source
    .. "\nreturn {\n"
    .. "  utf8_chars = utf8_chars,\n"
    .. "  utf8_len = utf8_len,\n"
    .. "  trim = trim,\n"
    .. "  clamp = clamp,\n"
    .. "  est_width = est_width,\n"
    .. "  fit_text = fit_text,\n"
    .. "  fit_text_width = fit_text_width,\n"
    .. "  split_lines = split_lines,\n"
    .. "  add_text = add_text,\n"
    .. "  add_rect = add_rect,\n"
    .. "}\n"
  local env = setmetatable({}, { __index = _G })
  local chunk, err = load(source, "@scripts/stdlib.lua", "t", env)
  check(chunk, "stdlib compile failed: " .. tostring(err))
  return chunk()
end

local function load_plugin(name)
  local reg = {
    blocks = {},
    tabs = {},
    commands = {},
    base_views = {},
    settings = {},
  }
  local milly = {
    block = function(id, fn, options)
      reg.blocks[id] = { fn = fn, options = options }
    end,
    tab = function(id, title, fn, options)
      reg.tabs[id] = { title = title, fn = fn, options = options }
    end,
    command = function(id, title, fn, options)
      reg.commands[id] = { title = title, fn = fn, options = options }
    end,
    base_view = function(kind, fn)
      reg.base_views[kind] = fn
    end,
    setting = function(key, title, default, options)
      reg.settings[key] = { title = title, default = default, options = options }
    end,
    view = function() end,
    event = function() end,
    log = function() end,
  }
  local path = root .. "/plugins/" .. name .. "/main.lua"
  local env = setmetatable({ milly = milly }, { __index = _G })
  local chunk, err = loadfile(path, "t", env)
  check(chunk, name .. " failed to compile: " .. tostring(err))
  local ok, load_err = pcall(chunk)
  check(ok, name .. " failed to load: " .. tostring(load_err))
  return reg
end

local function count_keys(table_value)
  local count = 0
  for _ in pairs(table_value) do
    count = count + 1
  end
  return count
end

local function has_text_containing(scene, needle)
  for _, item in ipairs(scene or {}) do
    if type(item) == "table" and type(item.text) == "string" and item.text:find(needle, 1, true) then
      return true
    end
  end
  return false
end

local function has_exact_text(scene, expected)
  for _, item in ipairs(scene or {}) do
    if type(item) == "table" and item.text == expected then
      return true
    end
  end
  return false
end

local function has_rect(scene)
  for _, item in ipairs(scene or {}) do
    if type(item) == "table" and type(item.rect) == "table" then
      return true
    end
  end
  return false
end

local function has_hit(scene, expected)
  for _, hit in ipairs((scene and scene.hits) or {}) do
    if hit.id == expected then
      return true
    end
  end
  return false
end

local function hits_scene(result)
  check(type(result) == "table" and type(result.scene) == "table", "render returned no scene")
  return result.scene
end

test("plugins compile, load and register handlers", function()
  for _, name in ipairs(plugin_names) do
    local reg = load_plugin(name)
    local total = count_keys(reg.blocks)
      + count_keys(reg.tabs)
      + count_keys(reg.commands)
      + count_keys(reg.base_views)
    check(total > 0, name .. " did not register any callbacks")
  end
end)

test("shared stdlib helpers", function()
  local stdlib = stdlib_functions()

  eq(stdlib.trim("  hello \t\n"), "hello", "trim")
  eq(stdlib.trim(42), "", "trim non-string")
  eq(stdlib.clamp(12, 0, 10), 10, "clamp high")
  eq(stdlib.clamp(-2, 0, 10), 0, "clamp low")
  eq(stdlib.utf8_len("Привет"), 6, "utf8_len")
  eq(#stdlib.utf8_chars("Привет"), 6, "utf8_chars")

  local lines = stdlib.split_lines("a\r\nb")
  eq(#lines, 2, "split_lines count")
  eq(lines[1], "a", "split_lines CRLF")
  eq(lines[2], "b", "split_lines last line")

  eq(stdlib.est_width("abc", 10), 16.8, "est_width default factor")
  near(stdlib.est_width("abc", 10, 0.62), 18.6, "est_width custom factor")
  eq(stdlib.fit_text("abcdef", 4), "abc…", "fit_text truncates with ellipsis")
  eq(stdlib.fit_text("abc", 4), "abc", "fit_text keeps short text")
  eq(stdlib.fit_text("abcdef", 1), "…", "fit_text single char")
  eq(stdlib.fit_text_width("abcdef", 10, 25), "abc…", "fit_text_width truncates")
  eq(stdlib.fit_text_width("abc", 10, 25), "abc", "fit_text_width keeps short text")

  local page = { items = {}, base = 12, max_x = 0 }
  stdlib.add_text(page, "hi", 10, 5)
  eq(#page.items, 1, "add_text appends to page")
  eq(page.items[1].text, "hi", "add_text text")
  eq(page.items[1].size, 12, "add_text default size")
  eq(page.items[1].color, "text", "add_text default colour")
  near(page.max_x, 10 + 2 * 12 * 0.56, "add_text updates page max_x")

  local scene = {}
  stdlib.add_text(scene, 7, 1, 2, 10, "accent")
  eq(#scene, 1, "add_text appends to scene")
  eq(scene[1].text, "7", "add_text stringifies values")
  eq(scene[1].color, "accent", "add_text colour")
  stdlib.add_rect(scene, 1, 2, 30, 4, 2, "surface", "border", 0.8)
  eq(#scene, 2, "add_rect appends to scene")
  eq(scene[2].rect.w, 30, "add_rect width")
  eq(scene[2].rect.stroke_width, 0.8, "add_rect stroke width")

  local rect_page = { items = {}, base = 14, max_x = 4, text_factor = 0.62 }
  stdlib.add_text(rect_page, "hi", 10, 5, 10)
  near(rect_page.max_x, 10 + 2 * 10 * 0.62, "add_text respects page text_factor")
  stdlib.add_rect(rect_page, 20, 1, 30, 4)
  eq(rect_page.max_x, 50, "add_rect updates page max_x")
end)

test("chart parses CSV, JSON and YAML-like data", function()
  local render = load_plugin("chart.fence").blocks.chart.fn

  local csv = hits_scene(render({ body = "label,value\nJan,12\nFeb,19", width = 480, font_size = 14 }))
  check(has_exact_text(csv, "Jan"), "CSV label Jan")
  check(has_exact_text(csv, "Feb"), "CSV label Feb")
  check(has_exact_text(csv, "12"), "CSV value 12")
  check(has_exact_text(csv, "19"), "CSV value 19")
  check(has_rect(csv), "CSV bars are drawn")

  local json = hits_scene(render({
    body = '[{"label":"A","value":4},{"label":"B","value":7}]',
    width = 480,
    font_size = 14,
  }))
  check(has_exact_text(json, "A"), "JSON label A")
  check(has_exact_text(json, "B"), "JSON label B")
  check(has_exact_text(json, "7"), "JSON value 7")

  local yaml = hits_scene(render({
    body = "- label: X\n  value: 3\n- label: Y\n  value: 5",
    width = 480,
    font_size = 14,
  }))
  check(has_exact_text(yaml, "X"), "YAML label X")
  check(has_exact_text(yaml, "Y"), "YAML label Y")
  check(has_exact_text(yaml, "5"), "YAML value 5")

  local pie = hits_scene(render({
    body = "@type pie\n@title Split\nA,1\nB,2",
    width = 480,
    font_size = 14,
  }))
  check(has_text_containing(pie, "Split"), "pie title")
  check(has_text_containing(pie, "33.33"), "pie percentage")
  check(has_text_containing(pie, "66.67"), "pie percentage for 2/3")
end)

test("chart degrades gracefully on bad input", function()
  local render = load_plugin("chart.fence").blocks.chart.fn

  local bad_json = hits_scene(render({
    body = '[{"label":"A","value":',
    width = 480,
    font_size = 14,
  }))
  check(has_text_containing(bad_json, "Invalid JSON"), "malformed JSON renders a hint")

  local unknown = hits_scene(render({
    body = "@type radar\nA,1",
    width = 480,
    font_size = 14,
  }))
  check(has_text_containing(unknown, "Unknown chart type"), "unknown type renders a hint")

  local empty = hits_scene(render({ body = "", width = 480, font_size = 14 }))
  check(has_text_containing(empty, "Add data"), "empty chart renders a hint")
end)

test("fsrs panel queues due and new cards", function()
  local render = load_plugin("fsrs.panel").blocks.fsrs.fn
  local notes = {
    {
      path = "Cards/a.md",
      title = "A",
      fields = {
        fsrs = true,
        deck = "Geo",
        front = "Q1",
        back = "A1",
        state = "review",
        reps = 2,
        due = "2026-12-25",
      },
    },
    {
      path = "Cards/b.md",
      title = "B",
      fields = {
        fsrs = "true",
        deck = "Geo",
        front = "Q2",
        back = "A2",
        state = "new",
        due = "2026-12-26",
      },
    },
    {
      path = "Cards/c.md",
      title = "C",
      fields = {
        fsrs = true,
        deck = "Math",
        front = "Q3",
        state = "new",
      },
    },
    {
      path = "Cards/d.md",
      title = "D",
      fields = {
        fsrs = true,
        front = "Q4",
        last_review = "2026-12-25 10:00",
        reps = 1,
      },
    },
  }
  local scene = hits_scene(render({
    body = "",
    width = 520,
    font_size = 14,
    today = "2026-12-25",
    notes = notes,
  }))
  check(has_hit(scene, "undo:fsrs"), "undo hit")
  check(has_hit(scene, "review:Cards/a.md|good"), "due review card is queued")
  check(has_hit(scene, "review:Cards/c.md|good"), "new due card is queued")
  check(not has_hit(scene, "review:Cards/b.md|good"), "future card is not queued")
  check(not has_hit(scene, "review:Cards/d.md|good"), "reviewed-today card is not queued")
  check(has_text_containing(scene, "2 due (1 review, 1 new)"), "summary counts")
  check(has_text_containing(scene, "Q1"), "front is shown")
  check(has_text_containing(scene, "A1"), "answer is shown")
  check(not has_text_containing(scene, "Q4"), "reviewed card is not listed")

  local filtered = hits_scene(render({
    body = "@deck Math",
    width = 520,
    font_size = 14,
    today = "2026-12-25",
    notes = notes,
  }))
  check(has_hit(filtered, "review:Cards/c.md|good"), "deck filter keeps matching card")
  check(not has_hit(filtered, "review:Cards/a.md|good"), "deck filter hides other deck")
  check(has_text_containing(filtered, "1 due (0 review, 1 new)"), "deck filter summary")
end)

test("bases card, kanban and calendar views render notes", function()
  local notes = {
    { path = "Notes/Alpha.md", title = "Alpha", fields = { status = "todo", due = "2026-12-25" } },
    { path = "Notes/Beta.md", title = "Beta", fields = { status = "done", due = "2026-12-26" } },
  }

  local cards = load_plugin("bases.cards").base_views.cards
  local card_scene = hits_scene(cards({
    body = "views:\n  - type: cards\n    limit: 1",
    width = 520,
    font_size = 14,
    notes = notes,
  }))
  check(has_exact_text(card_scene, "Alpha"), "cards shows the first note")
  check(not has_exact_text(card_scene, "Beta"), "cards respects limit")
  check(has_rect(card_scene), "cards draws a card frame")

  local kanban = load_plugin("bases.kanban").base_views.kanban
  local board = hits_scene(kanban({
    body = "views:\n  - type: kanban\n    groupBy: status",
    width = 520,
    font_size = 14,
    notes = notes,
  }))
  check(has_exact_text(board, "todo (1)"), "kanban todo group")
  check(has_exact_text(board, "done (1)"), "kanban done group")
  check(has_exact_text(board, "Alpha"), "kanban todo card")
  check(has_exact_text(board, "Beta"), "kanban done card")

  local calendar = load_plugin("bases.calendar").base_views.calendar
  local month = hits_scene(calendar({
    body = "",
    width = 640,
    font_size = 14,
    notes = notes,
  }))
  check(has_text_containing(month, "December 2026"), "calendar month heading")
  check(has_exact_text(month, "25"), "calendar day 25")
  check(has_exact_text(month, "26"), "calendar day 26")
end)

test("tasks panel renders open tasks and toggle hits", function()
  local render = load_plugin("tasks.panel").blocks.tasks.fn
  local scene = hits_scene(render({
    body = "@limit 10",
    width = 480,
    font_size = 14,
    tasks = {
      { text = "Write tests", done = false, path = "notes.md", title = "Notes", line = 3 },
      { text = "Done task", done = true, path = "notes.md", title = "Notes", line = 5 },
    },
  }))
  check(has_text_containing(scene, "Write tests"), "open task text")
  check(not has_text_containing(scene, "Done task"), "done task hidden by default")
  check(has_hit(scene, "task:notes.md|3"), "open task hit")

  local all_scene = hits_scene(render({
    body = "@status all",
    width = 480,
    font_size = 14,
    tasks = {
      { text = "Write tests", done = false, path = "notes.md", title = "Notes", line = 3 },
      { text = "Done task", done = true, path = "notes.md", title = "Notes", line = 5 },
    },
  }))
  check(has_text_containing(all_scene, "Done task"), "status all shows done tasks")
  check(has_hit(all_scene, "task:notes.md|5"), "done task hit")
end)

test("today tab shows the daily note, recent tasks and omnibox search", function()
  local reg = load_plugin("today.panel")
  local render_tab = reg.tabs.today.fn
  local notes = {
    { path = "Daily notes/2026-12-25.md", title = "2026-12-25", modified_ms = 1766620800000, fields = {} },
    { path = "Notes/Other.md", title = "Other note", modified_ms = 1766534400000, fields = {} },
  }
  local tasks = {
    { text = "Ship tests", done = false, path = "Notes/Other.md", title = "Other note", line = 7 },
  }
  local scene = hits_scene(render_tab({
    today = "2026-12-25",
    hour = 9,
    width = 480,
    font_size = 14,
    query = "",
    notes = notes,
    tasks = tasks,
  }))
  check(has_exact_text(scene, "Good morning"), "greeting")
  check(has_text_containing(scene, "Today's note"), "today section")
  check(has_text_containing(scene, "Ship tests"), "task shown")
  check(has_hit(scene, "command:daily.open"), "today note card opens daily note")
  check(has_hit(scene, "open:Notes/Other.md"), "recent note hit")
  check(has_hit(scene, "task:Notes/Other.md|7"), "task hit")
  check(has_hit(scene, "refresh"), "refresh hit")

  local searched = hits_scene(render_tab({
    today = "2026-12-25",
    hour = 9,
    width = 480,
    font_size = 14,
    query = "other",
    notes = notes,
    tasks = tasks,
  }))
  check(has_text_containing(searched, "Search results"), "omnibox opens search results")
  check(has_hit(searched, "open:Notes/Other.md"), "omnibox search hit")
  check(not has_hit(searched, "open:Daily notes/2026-12-25.md"), "non-matching note filtered")
end)

test("music blocks parse chords and tabs", function()
  local reg = load_plugin("music.blocks")
  local chord_scene = hits_scene(reg.blocks.chords.fn({
    body = "A: 002220",
    width = 480,
    font_size = 14,
  }))
  check(has_exact_text(chord_scene, "A"), "chord name")
  check(#chord_scene > 5, "chord grid is drawn")

  local tab_scene = hits_scene(reg.blocks.tab.fn({
    body = "e|---0---|\nB|---1---|",
    width = 480,
    font_size = 14,
  }))
  check(#tab_scene > 5, "tab staff is drawn")
  check(not has_text_containing(tab_scene, "Add notes"), "valid tab is not a placeholder")
end)

local function insert_ids(scene)
  local ids = {}
  for _, hit in ipairs((scene and scene.hits) or {}) do
    if hit.id:sub(1, 23) == "command:symbols.insert|" then
      ids[#ids + 1] = hit.id
    end
  end
  return ids
end

local function has_any_hit(scene, expected)
  for _, hit in ipairs((scene and scene.hits) or {}) do
    if hit.id == expected then
      return true
    end
  end
  return false
end

test("symbols picker opens tabbed symbol and emoji grids", function()
  local reg = load_plugin("symbols.insert")
  check(reg.commands["symbols.open"].options.ribbon, "symbols open command is a ribbon button")
  check(reg.settings["symbols.favorites"], "favorites setting is registered")
  check(reg.commands["symbols.insert"], "generic insert command is registered")

  local ctx = {
    note_path = "Notes/Plan.md",
    settings = { ["symbols.favorites"] = "° ⌀ rub" },
    font_size = 14,
  }
  local scene = hits_scene(reg.commands["symbols.open"].fn(ctx))
  check(has_any_hit(scene, "command:symbols.tab.favorites"), "favorites tab hit")
  check(has_any_hit(scene, "command:symbols.tab.recent"), "recent tab hit")
  check(has_any_hit(scene, "command:symbols.tab.symbols"), "symbols tab hit")
  check(has_any_hit(scene, "command:symbols.tab.emoji"), "emoji tab hit")
  check(has_any_hit(scene, "command:symbols.insert|°"), "degree tile")
  check(has_any_hit(scene, "command:symbols.insert|⌀"), "diameter tile")
  check(has_any_hit(scene, "command:symbols.insert|₽"), "ruble tile")
  check(has_any_hit(scene, "command:symbols.insert|€"), "euro tile")
  check(has_exact_text(scene, "°"), "degree glyph is drawn")
  eq(#insert_ids(scene), 48, "classic symbol grid size")

  local emoji = hits_scene(reg.commands["symbols.tab.emoji"].fn(ctx))
  check(has_any_hit(emoji, "command:symbols.insert|😀"), "grin emoji tile")
  check(has_any_hit(emoji, "command:symbols.insert|✅"), "check emoji tile")
  check(has_any_hit(emoji, "command:symbols.insert|❤️"), "heart emoji tile")
  check(has_exact_text(emoji, "😀"), "emoji glyph is drawn")
  eq(#insert_ids(emoji), 48, "emoji grid size")
end)

test("symbols picker favorites accept arbitrary glyphs and emoji", function()
  local reg = load_plugin("symbols.insert")
  local ctx = {
    note_path = "Notes/Plan.md",
    settings = { ["symbols.favorites"] = "° diameter rub ✓ 🦀 euro" },
    font_size = 14,
  }
  local scene = hits_scene(reg.commands["symbols.tab.favorites"].fn(ctx))
  check(has_any_hit(scene, "command:symbols.insert|°"), "favorite degree")
  check(has_any_hit(scene, "command:symbols.insert|⌀"), "favorite by name")
  check(has_any_hit(scene, "command:symbols.insert|₽"), "favorite alias")
  check(has_any_hit(scene, "command:symbols.insert|✓"), "arbitrary custom glyph")
  check(has_any_hit(scene, "command:symbols.insert|🦀"), "arbitrary emoji")
  check(has_any_hit(scene, "command:symbols.insert|€"), "favorite euro by name")
  check(not has_any_hit(scene, "command:symbols.insert|¥"), "non-favorite hidden")

  local empty = hits_scene(reg.commands["symbols.tab.favorites"].fn({
    note_path = "Notes/Plan.md",
    settings = { ["symbols.favorites"] = "" },
    font_size = 14,
  }))
  check(has_text_containing(empty, "No favorites yet"), "empty favorites hint")
  check(#insert_ids(empty) == 0, "no tiles for empty favorites")
end)

test("symbols picker inserts values and remembers session recents", function()
  local reg = load_plugin("symbols.insert")
  local ctx = {
    note_path = "Notes/Plan.md",
    settings = { ["symbols.favorites"] = "" },
    font_size = 14,
  }
  local empty = hits_scene(reg.commands["symbols.tab.recent"].fn(ctx))
  check(has_text_containing(empty, "Recent symbols will appear"), "empty recent hint")

  local missing = reg.commands["symbols.insert"].fn({ args = {} })
  eq(missing.insert, nil, "missing argument inserts nothing")
  local degree = reg.commands["symbols.insert"].fn({ args = { value = "°" } })
  eq(degree.insert, "°", "degree insertion text")
  check(degree.message == nil, "insertion does not spam a toast")
  local diameter = reg.commands["symbols.insert"].fn({ args = { value = "⌀" } })
  eq(diameter.insert, "⌀", "diameter insertion text")
  local emoji = reg.commands["symbols.insert"].fn({ args = { value = "😀" } })
  eq(emoji.insert, "😀", "emoji insertion text")

  local scene = hits_scene(reg.commands["symbols.tab.recent"].fn(ctx))
  local order = insert_ids(scene)
  eq(#order, 3, "three recent values")
  eq(order[1], "command:symbols.insert|😀", "newest emoji first")
  eq(order[2], "command:symbols.insert|⌀", "older symbol second")
  eq(order[3], "command:symbols.insert|°", "oldest symbol third")

  reg.commands["symbols.insert"].fn({ args = { value = "°" } })
  local updated = hits_scene(reg.commands["symbols.tab.recent"].fn(ctx))
  local counts = {}
  local first = nil
  for _, id in ipairs(insert_ids(updated)) do
    counts[id] = (counts[id] or 0) + 1
    first = first or id
  end
  eq(first, "command:symbols.insert|°", "reused symbol moves to front")
  eq(counts["command:symbols.insert|°"], 1, "recent list has no duplicates")
  eq(counts["command:symbols.insert|😀"], 1, "older recent emoji kept")
end)

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then
  os.exit(1)
end
io.write("all " .. tostring(passed) .. " lua tests passed\n")
