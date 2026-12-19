-- Insert a Markdown callout at the cursor.
local CALLOUTS = {
  { id = "callout.insert.note", kind = "note", title = "Callout: note", label = "Note" },
  { id = "callout.insert.tip", kind = "tip", title = "Callout: tip", label = "Tip" },
  { id = "callout.insert.warning", kind = "warning", title = "Callout: warning", label = "Warning" },
  { id = "callout.insert.question", kind = "question", title = "Callout: question", label = "Question" },
}

local function register(callout)
  local kind = callout.kind
  local label = callout.label
  milly.command(callout.id, callout.title, function()
    return {
      insert = "\n> [!" .. kind .. "] " .. label .. "\n> ",
      message = "Inserted " .. kind .. " callout",
    }
  end, { menus = { "note" } })
end

for _, callout in ipairs(CALLOUTS) do
  register(callout)
end
