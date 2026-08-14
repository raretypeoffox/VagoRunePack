local M = {}

local function handle(item)
  function item:disable() self.enabled = false end
  function item:enable() self.enabled = true end
  function item:remove() self.removed = true end
  function item:cancel() self:remove() end
  return item
end

local function registry()
  return { items = {}, by_name = {} }
end

local function add(reg, kind, pattern, action, opts)
  opts = opts or {}
  local item = handle({ kind = kind, pattern = pattern, action = action, opts = opts, enabled = true })
  if opts.name and reg.by_name[opts.name] then reg.by_name[opts.name]:remove() end
  reg.items[#reg.items + 1] = item
  if opts.name then reg.by_name[opts.name] = item end
  return item
end

function M.new()
  local sent, echoed, stored, session_stored = {}, {}, {}, {}
  local alias_reg, trigger_reg, timer_reg, hook_reg, gmcp_reg = registry(), registry(), registry(), registry(), registry()
  local command_reg, bar_reg = registry(), registry()
  local rune = { sent = sent, echoed = echoed, config_dir = "tests", version = "stub", debug = false,
    state = { connected = false, address = nil, width = 100, height = 40 } }
  function rune.send_raw(text) sent[#sent + 1] = text; return true end
  rune.send = rune.send_raw
  function rune.echo(text) echoed[#echoed + 1] = text end
  function rune.connect(address) rune.connected_to = address end
  rune.bindings = registry()
  function rune.bind(key, action, opts) return add(rune.bindings, "bind", key, action, opts) end
  rune.style = setmetatable({ bold = function(value) return value end }, { __index = function() return function(value) return value end end })
  rune.store = { get = function(key) return stored[key] end, set = function(key, value) stored[key] = value; return true end,
    delete = function(key) stored[key] = nil end }
  rune.session = {
    get = function(key) return session_stored[key] end,
    set = function(key, value) session_stored[key] = tostring(value) end,
    delete = function(key) session_stored[key] = nil end,
  }

  rune.alias = { _registry = alias_reg }
  function rune.alias.exact(pattern, action, opts) return add(alias_reg, "exact", pattern, action, opts) end
  function rune.alias.regex(pattern, action, opts) return add(alias_reg, "regex", pattern, action, opts) end

  rune.trigger = { _registry = trigger_reg }
  for _, kind in ipairs({ "exact", "starts", "contains", "regex" }) do
    rune.trigger[kind] = function(pattern, action, opts) return add(trigger_reg, kind, pattern, action, opts) end
  end

  rune.timer = { _registry = timer_reg }
  function rune.timer.after(seconds, action, opts) return add(timer_reg, "after", seconds, action, opts) end
  function rune.timer.every(seconds, action, opts) return add(timer_reg, "every", seconds, action, opts) end
  function rune.timer.cancel(name) local item = timer_reg.by_name[name]; if item then item:remove() end end

  rune.hooks = { _registry = hook_reg }
  function rune.hooks.on(event, action, opts) return add(hook_reg, event, event, action, opts) end
  function rune.hooks.emit(event, ...)
    for _, item in ipairs(hook_reg.items) do if not item.removed and item.enabled and item.kind == event then item.action(...) end end
  end

  rune.gmcp = { _registry = gmcp_reg, subscriptions = {}, sent = {}, enabled = false }
  function rune.gmcp.subscribe(package) rune.gmcp.subscriptions[package] = true end
  function rune.gmcp.on(package, action, opts) return add(gmcp_reg, package, package, action, opts) end
  function rune.gmcp.send(package, value)
    rune.gmcp.last_send = { package, value }
    rune.gmcp.sent[#rune.gmcp.sent + 1] = rune.gmcp.last_send
    return true
  end
  function rune.gmcp.is_enabled() return rune.gmcp.enabled end
  function rune.gmcp.emit(package, data)
    for _, item in ipairs(gmcp_reg.items) do if not item.removed and item.enabled and item.kind == package then item.action(data, package) end end
  end

  rune.command = { _registry = command_reg }
  function rune.command.add(name, action, description, opts)
    opts = opts or {}; opts.name = name; opts.description = description
    return add(command_reg, "command", name, action, opts)
  end

  rune.ui = { _registry = bar_reg }
  function rune.ui.bar(name, render, opts) return add(bar_reg, "bar", name, render, opts) end
  function rune.ui.layout(layout) rune.ui.current_layout = layout end
  function rune.ui.refresh_bars() rune.ui.refresh_count = (rune.ui.refresh_count or 0) + 1 end
  rune.pane = {
    create = function(name) rune.pane[name] = rune.pane[name] or { lines = {}, visible = false } end,
    toggle = function(name) rune.pane[name].visible = not rune.pane[name].visible end,
    show = function(name) if rune.pane[name] then rune.pane[name].visible = true end end,
    hide = function(name) if rune.pane[name] then rune.pane[name].visible = false end end,
    write = function(name, line) rune.pane[name].lines[#rune.pane[name].lines + 1] = line end,
    clear = function(name) if rune.pane[name] then rune.pane[name].lines = {} end end,
    scroll_up = function() end, scroll_down = function() end,
    scroll_to_bottom = function(name) if rune.pane[name] then rune.pane[name].at_bottom = true end end,
  }
  return rune
end

return M
