local M = {
  active = false, enabled = false, display = "closed", view = "All",
  history = {}, registrations = {}, last_height = 0,
}

local COMPACT_HEIGHT = 10
local HISTORY_LIMIT = 1000
local HISTORY_TRIM_TO = 500
local views = {
  { key = "f1", name = "All" },
  { key = "f2", name = "Public" },
  { key = "f3", name = "Group" },
  { key = "f4", name = "Buddy" },
  { key = "f5", name = "Info", label = "INFO" },
}
local public_kinds = { Public = true, Lord = true, Hero = true, Team = true, Legend = true }

function M.kind(line)
  line = tostring(line or "")
  if line:match("^%[[^%]]+ INFO%]:") then return "Info" end
  if line:match(" tells? the group '") then return "Group" end
  if line:match(" tells you '") or line:match("^You tell ") or line:match("^You dream of ") or
    line:match(" but you tell ") then return "Tell" end
  if line:match(" buddychats? '") then return "Buddy" end
  if line:match(" [Ll]ordchats? '") then return "Lord" end
  if line:match(" [Hh]erochats? '") then return "Hero" end
  if line:match(" [Tt]eamchats? '") then return "Team" end
  if line:match(" [Ll]egendchats? '") then return "Legend" end
  if line:match(" [Nn]?[Cc]hats? '") or line:match(" quests? '") then return "Public" end
  if line:match(" says? '") or line:match(" asks? '") or line:match(" exclaims? '") then return "Say" end
  return nil
end

function M.matches(view, kind)
  if view == "All" then return kind ~= "Info" end
  if view == "Public" then return public_kinds[kind] == true end
  return view == kind
end

local function remember(record)
  M.history[#M.history + 1] = record
  if #M.history <= HISTORY_LIMIT then return false end
  local trimmed = {}
  for index = #M.history - HISTORY_TRIM_TO + 1, #M.history do
    trimmed[#trimmed + 1] = M.history[index]
  end
  M.history = trimmed
  return true
end

local function render_record(kind, line)
  local style = rune.style
  local colors = {
    Tell = style.cyan, Group = style.green, Buddy = style.magenta,
    Lord = style.yellow, Hero = style.yellow, Team = style.blue,
    Legend = style.yellow, Public = style.yellow, Say = style.white, Info = style.blue,
  }
  return style.gray(os.date("[%H:%M] ")) .. (colors[kind] or style.white)(line)
end

function M.rebuild()
  if not M.enabled then return end
  rune.pane.clear("chat")
  for _, record in ipairs(M.history) do
    if M.matches(M.view, record.kind) then rune.pane.write("chat", record.rendered) end
  end
  rune.pane.scroll_to_bottom("chat")
end

local function apply_layout()
  if M.display == "expanded" then
    M.last_height = tonumber(rune.state and rune.state.height) or 0
  end
  if Vago.ui and Vago.ui.status then Vago.ui.status.apply_layout() end
  if rune.ui.refresh_bars then rune.ui.refresh_bars() end
end

function M.write(line, clean_line)
  local kind = M.enabled and M.kind(clean_line or line) or nil
  if not kind then return false end
  local record = { kind = kind, rendered = render_record(kind, line) }
  local trimmed = remember(record)
  if trimmed then
    M.rebuild()
  elseif M.matches(M.view, kind) then
    rune.pane.write("chat", record.rendered)
  end
  if M.display == "expanded" then
    local height = tonumber(rune.state and rune.state.height) or 0
    if height ~= M.last_height then apply_layout() end
  end
  return true
end

function M.pane_height()
  if M.display ~= "expanded" then return COMPACT_HEIGHT - 1 end
  local terminal_height = tonumber(rune.state and rune.state.height) or 0
  if terminal_height <= 0 then terminal_height = 24 end
  local dropdown_height = math.max(COMPACT_HEIGHT, math.floor(terminal_height / 2))
  return dropdown_height - 1
end

function M.layout_entries()
  if not M.enabled or M.display == "closed" then return nil end
  return { "vago-chat-tabs", { name = "chat", height = M.pane_height() } }
end

function M.set_display(display)
  if not M.enabled then return false end
  if display ~= "closed" and display ~= "compact" and display ~= "expanded" then return false end
  M.display = display
  if display == "closed" then rune.pane.hide("chat") else rune.pane.show("chat") end
  apply_layout()
  return true
end

function M.cycle()
  if not M.enabled then return false end
  if M.display == "closed" then return M.set_display("compact") end
  if M.display == "compact" then return M.set_display("expanded") end
  return M.set_display("closed")
end

function M.select(view)
  if not M.enabled then return false end
  local valid = view == "All" or view == "Public" or view == "Group" or view == "Buddy" or view == "Info"
  if not valid then return false end
  M.view = view
  M.rebuild()
  if M.display == "closed" then return M.set_display("compact") end
  apply_layout()
  return true
end

function M.render_tabs()
  if not M.enabled or M.display == "closed" then return nil end
  local labels = {}
  for _, item in ipairs(views) do
    local label = string.upper(item.key) .. " " .. (item.label or item.name)
    if item.name == M.view then
      labels[#labels + 1] = rune.style.bold(rune.style.cyan(label))
    else
      labels[#labels + 1] = rune.style.gray(label)
    end
  end
  return table.concat(labels, "  ")
end

local function register(handle)
  M.registrations[#M.registrations + 1] = handle
end

local function register_runtime()
  register(rune.ui.bar("vago-chat-tabs", M.render_tabs,
    { name = "vago-chat-tabs", group = "vago-chat" }))
  register(rune.bind("`", M.cycle, { name = "vago-chat-toggle", group = "vago-chat" }))
  register(rune.bind("shift+pageup", function() rune.pane.scroll_up("chat", 5) end,
    { name = "vago-chat-up", group = "vago-chat" }))
  register(rune.bind("shift+pagedown", function() rune.pane.scroll_down("chat", 5) end,
    { name = "vago-chat-down", group = "vago-chat" }))
  for _, item in ipairs(views) do
    local view = item.name
    register(rune.bind(item.key, function() M.select(view) end,
      { name = "vago-chat-" .. string.lower(view), group = "vago-chat" }))
  end

  local function capture(_, context)
    if context and context.line then M.write(context.line:raw(), context.line:clean()) end
  end
  local pattern = "(^\\[[^\\]]+ INFO\\]:.*$)|" ..
    "(^.+ (tells the group|tells you|tell|buddychats?|lordchats?|herochats?|[nN]?[cC]hats?|quests?|teamchats?|legendchats?|says?|asks?|exclaims?) .+$)|" ..
    "(^You dream of .+$)"
  register(rune.trigger.regex(pattern, capture,
    { name = "vago-chat-capture", group = "vago-chat" }))
end

function M.setup(force)
  if not force and not Vago.config.ui.chat then return M end
  if force then Vago.config.ui.chat = true end
  if M.enabled then
    apply_layout()
    return M
  end
  M.enabled, M.active = true, true
  M.display, M.view, M.last_height = "closed", "All", 0
  M.history, M.registrations = {}, {}
  rune.pane.create("chat")
  register_runtime()
  apply_layout()
  return M
end

function M.disable()
  M.enabled, M.active = false, false
  M.display, M.view, M.last_height = "closed", "All", 0
  if rune.pane then
    rune.pane.hide("chat")
    if rune.pane.clear then rune.pane.clear("chat") end
  end
  for _, handle in ipairs(M.registrations) do
    if handle and handle.remove then handle:remove() end
  end
  M.registrations, M.history = {}, {}
  apply_layout()
end

return M
