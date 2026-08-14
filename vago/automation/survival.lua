local util = require("vago.core.util")
local M = { last_affects = nil, sanctuary_pending = false, recovery_pending = {} }

local divine = { cleric = true, priest = true, druid = true, vizier = true }
local flight_casters = {
  mage = true, wizard = true, sorcerer = true, stormlord = true,
  cleric = true, priest = true, druid = true, vizier = true,
}

local function grouped() return #(Vago.state.group.members or {}) > 1 end
local function is_lord() return Vago.state.character.level == 125 end

local function submit(command, key, opts)
  opts = opts or {}
  return Vago.actions.submit({
    command = command, key = "survival:" .. key, kind = "survival",
    priority = opts.priority or 100, expected_lag = opts.lag or 2,
    cooldown = opts.cooldown or 3, allow_suppressed = true,
    guard = function(state)
      if not state.session.connected or (state.recovery and state.recovery.active) then return false end
      local position = util.lower(state.vitals.position)
      return position ~= "dead" and position ~= "sleep" and position ~= "sleeping"
    end,
  })
end

local function request(message, key)
  if not grouped() then return false end
  return submit("gtell " .. message, "request:" .. key, { priority = 99, lag = 0.25, cooldown = 15 })
end

local function verify_sanctuary(delay, callback)
  rune.timer.after(delay, function()
    if Vago.state.affects.by_id.sanctuary then
      M.sanctuary_pending = false
      return
    end
    M.sanctuary_pending = false
    callback()
  end, { name = "vago-sanctuary-verify", group = "vago" })
end

local function cast_sanctuary(spell)
  return submit("cast " .. spell, "sanctuary", { priority = 100, cooldown = 5 })
end

function M.sanctuary_lost(source)
  local state, config = Vago.state, Vago.config
  if state.recovery.active then return false end
  state.affects.by_id.sanctuary = nil
  local room = util.lower(state.room.name)
  if config.recovery.sanctuary_excluded_rooms[room] or state.room.safe or M.sanctuary_pending then return false end
  if state.character.level < 125 and not state.affects.by_id.fortitude then return false end
  M.sanctuary_pending = true
  local class, level, sublevel = state.character.class_key, state.character.level, state.character.sublevel

  if level == 250 then
    M.sanctuary_pending = false
    return cast_sanctuary("sanctuary")
  end
  if level == 125 then
    if class == "priest" and sublevel >= 25 and grouped() then
      local steps = {}
      if state.combat.active and not state.affects.by_id.solitude then
        steps = { "quicken 9", "cast inno", "quicken off", "preach sanc" }
      else
        steps = { "preach sanc" }
      end
      Vago.actions.submit_sequence(steps, {
        key = "survival:sanctuary-priest", kind = "survival",
        priority = 100, expected_lag = 2, allow_suppressed = true,
      })
      if source ~= "priest-verification" then
        verify_sanctuary(15, function() M.sanctuary_lost("priest-verification") end)
      else
        M.sanctuary_pending = false
      end
      return true
    end
    if config.recovery.mday and grouped() then request("not sanced!", "sanctuary") end
    verify_sanctuary(30, function()
      if class == "berserker" or class == "sorcerer" then
        request("still not sanced!", "sanctuary-fallback")
      elseif not config.recovery.mday then
        cast_sanctuary((class == "monk" or class == "shadowfist") and "'iron monk'" or "sanctuary")
      else
        request("still not sanced!", "sanctuary-fallback")
      end
    end)
    return true
  end

  M.sanctuary_pending = false
  if (class == "monk" or class == "shadowfist") and level >= 30 then return cast_sanctuary("'iron monk'") end
  if divine[class] and level >= 23 then return cast_sanctuary("sanctuary") end
  if class ~= "berserker" and level == 51 and sublevel >= 45 then return cast_sanctuary("sanctuary") end
  return request("|BW|Sanctuary|N| is down - please sanc me", "sanctuary")
end

function M.recover_debuff(id, source)
  if M.recovery_pending[id] or Vago.state.recovery.active then return false end
  M.recovery_pending[id] = true
  local class = Vago.state.character.class_key
  local command
  if class == "priest" and is_lord() then
    command = id == "curse" and "preach clarify" or "preach panacea"
  elseif divine[class] then
    if id == "blindness" then command = "cast 'cure blindness' self"
    elseif id == "poison" then command = "cast 'cure poison' self"
    elseif id == "curse" then command = "cast 'remove curse' self" end
  end
  local accepted
  if command then accepted = submit(command, "debuff:" .. id, { priority = 100, cooldown = 5 })
  else accepted = request("I need " .. id .. " removed!", "debuff:" .. id) end
  if source ~= "verification" then
    rune.timer.after(15, function()
      M.recovery_pending[id] = nil
      if Vago.state.affects.by_id[id] then M.recover_debuff(id, "verification") end
    end, { name = "vago-debuff-verify-" .. id, group = "vago" })
  end
  return accepted
end

function M.flight_lost(source)
  if M.recovery_pending.fly or Vago.state.room.safe or Vago.state.recovery.active then return false end
  M.recovery_pending.fly = true
  local class = Vago.state.character.class_key
  local accepted
  if class == "priest" and is_lord() and Vago.state.character.sublevel >= 25 and grouped() then
    accepted = submit("preach fly", "flight", { priority = 100, cooldown = 5 })
  elseif flight_casters[class] then
    accepted = submit("cast 'fly' self", "flight", { priority = 100, cooldown = 5 })
  else
    accepted = request("I have lost flight!", "flight")
  end
  if source ~= "verification" then
    rune.timer.after(15, function()
      M.recovery_pending.fly = nil
      if not Vago.state.affects.by_id.fly then M.flight_lost("verification") end
    end, { name = "vago-flight-verify", group = "vago" })
  end
  return accepted
end

function M.forced_posture()
  if not (Vago.state.combat.active or Vago.state.recovery.active) then return false end
  return Vago.actions.submit({
    command = "stand", key = "survival:stand", kind = "survival",
    priority = 105, expected_lag = 0.5, allow_suppressed = true, cooldown = 2,
  })
end

function M.stand_first()
  local action = Vago.actions.inflight
  if not action or action.command == "stand" then return false end
  local retry = action.command
  local accepted = Vago.actions.submit_sequence({ "stand", retry }, {
    key = "survival:stand-retry", kind = "survival",
    priority = math.max(105, action.priority or 0), expected_lag = 1, allow_suppressed = true,
  })
  Vago.actions.fail("must stand first", false)
  return accepted
end

function M.on_affects(affects)
  local current = affects.by_id or {}
  if M.last_affects then
    if M.last_affects.sanctuary and not current.sanctuary then M.sanctuary_lost("gmcp") end
    for _, id in ipairs({ "blindness", "poison", "curse" }) do
      if not M.last_affects[id] and current[id] then M.recover_debuff(id, "gmcp") end
      if not current[id] then M.recovery_pending[id] = nil end
    end
    if M.last_affects.fly and not current.fly then M.flight_lost("gmcp") end
    if current.fly then M.recovery_pending.fly = nil end
  end
  M.last_affects = util.copy(current)
end

function M.setup()
  M.last_affects = util.copy(Vago.state.affects.by_id)
  Vago.events.on("affects.changed", M.on_affects, { name = "survival-affects", priority = 5 })
end

return M
