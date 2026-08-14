local util = require("vago.core.util")
local defaults = require("vago.data.recovery_routes")
local M = { route_generation = 0 }

local movement = {
  n = true, s = true, e = true, w = true, u = true, d = true,
  north = true, south = true, east = true, west = true, up = true, down = true,
  sanctum = true,
}

local function set(values)
  Vago.state.update("recovery", values, "recovery.changed")
end

local function cancel_timer()
  if rune.timer and rune.timer.cancel then rune.timer.cancel("vago-corpse-help") end
end

local function cancel_actions()
  Vago.actions.cancel(function(action)
    return action.kind == "recovery" or (action.sequence_key and action.sequence_key:find("^recovery:"))
  end)
  if Vago.actions.inflight and Vago.actions.inflight.kind == "recovery" then
    Vago.actions.fail("recovery interrupted", false)
  end
end

local function valid_route(route)
  if type(route) ~= "table" or util.trim(route.start_room) == "" or util.trim(route.start_zone) == "" or
      type(route.steps) ~= "table" or #route.steps == 0 then return false end
  for _, command in ipairs(route.steps) do
    command = util.lower(util.trim(command))
    if not movement[command] or command:find(";", 1, true) then return false end
  end
  return true
end

local function level_matches(route)
  local level = Vago.state.character.level
  if route.level and tonumber(route.level) ~= level then return false end
  if route.min_level and level < tonumber(route.min_level) then return false end
  if route.max_level and level > tonumber(route.max_level) then return false end
  return true
end

function M.match_route()
  local routes = {}
  for _, route in ipairs(defaults) do routes[#routes + 1] = route end
  for _, route in ipairs(Vago.config.recovery.routes or {}) do routes[#routes + 1] = route end
  for _, route in ipairs(routes) do
    if valid_route(route) and level_matches(route) and
        util.lower(route.start_room) == util.lower(Vago.state.room.name) and
        util.lower(route.start_zone) == util.lower(Vago.state.room.zone) then
      return route
    end
  end
end

local function prominent_warning(message)
  set({ phase = "blocked", warning = message, route = nil })
  rune.echo(rune.style.red(rune.style.bold("RECOVERY PAUSED:")) .. " " .. message)
end

local function finish_route(generation)
  if generation ~= M.route_generation or not Vago.state.recovery.active then return end
  local percent = Vago.state.self_hp_percent()
  local request = percent < 0.35 and "full" or (percent < 0.75 and "split" or "heal")
  local steps = {}
  for _, bot in ipairs(Vago.config.recovery.heal_bots or {}) do
    if type(bot) == "table" then
      local name = util.trim(bot.name)
      local command = util.trim(bot.command)
      if command ~= "" then steps[#steps + 1] = command
      elseif name ~= "" then steps[#steps + 1] = "tell " .. name .. " " .. request end
    elseif util.trim(bot) ~= "" then
      steps[#steps + 1] = "tell " .. util.trim(bot) .. " " .. request
    end
  end
  if Vago.config.recovery.sleep_after then steps[#steps + 1] = "sleep" end
  if #steps == 0 then
    set({ active = false, phase = "complete", warning = "" })
    return
  end
  set({ phase = "healing" })
  Vago.actions.submit_sequence(steps, {
    key = "recovery:finish", kind = "recovery", priority = 900,
    expected_lag = 1, allow_suppressed = true,
    on_success = function()
      if generation == M.route_generation then set({ active = false, phase = "complete", warning = "" }) end
    end,
    on_failure = function(_, reason)
      prominent_warning("healing/sleep sequence failed: " .. tostring(reason))
    end,
  })
end

local function move_step(route, generation, index)
  if generation ~= M.route_generation or not Vago.state.recovery.active then return end
  if index > #route.steps then finish_route(generation); return end
  local command = util.lower(util.trim(route.steps[index]))
  local previous_room = tostring(Vago.state.room.id or "")
  set({ phase = "moving " .. tostring(index) .. "/" .. tostring(#route.steps) })
  local accepted, reason = Vago.actions.submit({
    command = command, key = "recovery:move:" .. tostring(index), kind = "recovery",
    priority = 900, expected_lag = 1, allow_suppressed = true,
    on_success = function()
      -- Room.Info can arrive just after Char.Vitals clears lag. Give that GMCP
      -- update a brief one-shot window before deciding movement failed.
      rune.timer.after(0.5, function()
        if generation ~= M.route_generation or not Vago.state.recovery.active then return end
        local current = tostring(Vago.state.room.id or "")
        if previous_room ~= "" and current ~= "" and current ~= previous_room then
          move_step(route, generation, index + 1)
        else
          prominent_warning("room did not change after '" .. command .. "' (verification failed)")
        end
      end, { name = "vago-recovery-room-verify", group = "vago" })
    end,
    on_failure = function(_, failure)
      prominent_warning("room did not change after '" .. command .. "' (" .. tostring(failure) .. ")")
    end,
  })
  if not accepted then prominent_warning("could not queue recovery movement: " .. tostring(reason)) end
end

function M.retry()
  if not Vago.state.recovery.active then return false, "not active" end
  cancel_actions()
  local route = M.match_route()
  if not route then
    prominent_warning("no guarded route matches " .. tostring(Vago.state.room.name) ..
      " [" .. tostring(Vago.state.room.zone) .. "]; no movement was sent")
    return false, "no route"
  end
  M.route_generation = M.route_generation + 1
  set({ route = route.name or "configured", phase = "route matched", warning = "" })
  move_step(route, M.route_generation, 1)
  return true
end

local function schedule_corpse_help()
  cancel_timer()
  set({ corpse_help_pending = true })
  rune.timer.after(tonumber(Vago.config.recovery.corpse_help_seconds) or 600, function()
    if not Vago.state.recovery.corpse_help_pending then return end
    local steps = {}
    for _, helper in ipairs(Vago.config.recovery.corpse_helpers or {}) do
      if util.trim(helper) ~= "" then
        steps[#steps + 1] = "tell " .. util.trim(helper) .. " req " .. Vago.state.character.name
      end
    end
    if #steps > 0 then
      Vago.actions.submit_sequence(steps, {
        key = "recovery:corpse-help", kind = "recovery", priority = 900,
        expected_lag = 0.25, allow_suppressed = true,
      })
    end
  end, { name = "vago-corpse-help", group = "vago" })
end

function M.start(reason)
  if not Vago.config.recovery.enabled then return false, "disabled" end
  if Vago.state.recovery.active then return false, "already active" end
  M.route_generation = M.route_generation + 1
  Vago.state.set_combat(false, "", "death")
  Vago.actions.cancel(function() return true end)
  if Vago.actions.inflight then Vago.actions.fail("death", false) end
  set({ active = true, reason = reason or "death", phase = "locating", route = nil,
    started_at = os.time(), warning = "" })
  schedule_corpse_help()
  Vago.actions.submit_sequence({ "wake", "look" }, {
    key = "recovery:locate", kind = "recovery", priority = 900,
    expected_lag = 0.5, allow_suppressed = true,
    on_success = function()
      rune.gmcp.send("Room.Info")
      M.retry()
    end,
    on_failure = function(_, failure)
      prominent_warning("could not wake and locate the death room: " .. tostring(failure))
    end,
  })
  return true
end

function M.corpse_looted()
  cancel_timer()
  set({ corpse_help_pending = false })
end

function M.cancel(reason)
  M.route_generation = M.route_generation + 1
  cancel_actions()
  cancel_timer()
  set({ active = false, phase = "cancelled", reason = reason or "manual",
    route = nil, warning = "", corpse_help_pending = false })
  return true
end

function M.interrupt(reason)
  if not Vago.state.recovery.active then return false end
  M.route_generation = M.route_generation + 1
  cancel_actions()
  prominent_warning("recovery interrupted by " .. tostring(reason) .. "; use recovery retry after state refresh")
  return true
end

function M.status()
  local recovery = Vago.state.recovery
  return string.format("%s | phase=%s | route=%s | corpse-help=%s%s",
    recovery.active and "ACTIVE" or "inactive", recovery.phase or "idle",
    recovery.route or "none", recovery.corpse_help_pending and "pending" or "off",
    recovery.warning ~= "" and (" | " .. recovery.warning) or "")
end

function M.setup()
  Vago.events.on("session.disconnected", function()
    cancel_timer()
    if Vago.state.recovery.active then set({ corpse_help_pending = false, phase = "disconnected" }) end
  end, { name = "recovery-disconnect" })
  Vago.events.on("session.connected", function()
    if Vago.state.recovery.active then M.interrupt("reconnect") end
  end, { name = "recovery-reconnect" })
end

return M
