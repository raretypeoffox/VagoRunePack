local util = require("vago.core.util")
local M = {}

local adaptive = { warrior = true, bodyguard = true, ripper = true, paladin = true }

local function active(state, id) return state.affects.by_id[id] ~= nil end

local function stance(command, id)
  return { command = command, key = "combat:stance:" .. id, cooldown = 30,
    priority = 75, expected_lag = 1 }
end

local function available_stance(state, id, command)
  if active(state, id) or active(state, id .. "_exhaust") then return nil end
  return stance(command, id)
end

local function adaptive_stance(class, state, config)
  if not adaptive[class] or state.character.level < 48 then return nil end
  if config.automation.autorescue then
    local action = available_stance(state, "stance_protective", "stance protective")
    if action then return action end
    if active(state, "stance_protective_exhaust") then
      return available_stance(state, "stance_surefoot", "stance surefoot")
    end
    return nil
  end
  return available_stance(state, "stance_surefoot", "stance surefoot")
end

local function soldier_stance(state)
  if not (state.character.level == 125 or state.character.sublevel >= 101) then return nil end
  local action = available_stance(state, "stance_echelon", "stance echelon")
  if action then return action end
  if not active(state, "stance_echelon") then
    return available_stance(state, "stance_square", "stance square")
  end
end

local function rescue_pending(config)
  if not config.automation.autorescue then return false end
  local rescue = Vago and Vago.automation and Vago.automation.rescue
  for _ in pairs(rescue and rescue.pending or {}) do return true end
  return false
end

local function opponent_name(state)
  local name = util.lower(state.combat.opponent)
  if name == "" then name = util.lower(state.character.opponent) end
  return name
end

function M.current_chakra(state)
  local name = opponent_name(state)
  if name == "" or state.combat.chakra_ambiguous[name] then return nil end
  return state.combat.chakras[name]
end

function M.record_chakra(mob, chakra, state)
  state = state or Vago.state
  local name, value = util.lower(mob), util.lower(chakra)
  if name == "" or not value:match("^%w+$") then return false end
  state.combat.chakras, state.combat.chakra_ambiguous = state.combat.chakras or {}, state.combat.chakra_ambiguous or {}
  if state.combat.chakra_ambiguous[name] then return false, "ambiguous" end
  local previous = state.combat.chakras[name]
  if previous and previous ~= value then
    state.combat.chakras[name], state.combat.chakra_ambiguous[name] = nil, true
    return false, "ambiguous"
  end
  state.combat.chakras[name] = value
  if state.events then state.events.emit("combat.chakra", name, value) end
  return true
end

function M.reset_chakras(state)
  state = state or Vago.state
  state.combat.chakras, state.combat.chakra_ambiguous = {}, {}
end

function M.probe_chakras(players, state, config)
  state, config = state or Vago.state, config or Vago.config
  if state.character.level ~= 125 or
      (state.character.class_key ~= "monk" and state.character.class_key ~= "shadowfist") or
      state.room.safe then return false end
  M.reset_chakras(state)
  local submitted = false
  for _, player in ipairs(players or {}) do
    local number = tonumber(player.name)
    local fullname = util.lower(player.fullname)
    if number and fullname:find("fighting", 1, true) then
      local accepted = Vago.actions.submit({ command = "look " .. tostring(number) .. " chakra",
        key = "combat:chakra-probe:" .. tostring(number), cooldown = 60,
        priority = 55, expected_lag = 1 })
      submitted = accepted or submitted
    end
  end
  return submitted
end

local function monk_rescue_stance(state, config)
  if not config.automation.autorescue or not
      (state.character.level == 125 or state.character.sublevel > 101) then return nil end
  local action = available_stance(state, "bear_stance", "stance bear")
  if action then return action end
  if not active(state, "bear_stance") then return available_stance(state, "emu_stance", "stance emu") end
end

local function shadow_stance(state)
  local level, sublevel = state.character.level, state.character.sublevel
  if level == 51 and sublevel > 100 then
    if state.self_hp_percent() < 0.75 and not active(state, "vampire_fang_exhaust") then
      return available_stance(state, "vampire_fang", "stance vampire fang")
    end
    local action = available_stance(state, "spectral_fang", "stance spectral fang")
    if action then return action end
    if active(state, "spectral_fang_exhaust") then
      return available_stance(state, "vampire_fang", "stance vampire fang")
    end
  elseif level == 125 and not active(state, "vampire_fang") and not active(state, "spectral_fang") then
    local command, control
    if not active(state, "vampire_fang_exhaust") and
        (state.self_hp_percent() < 0.75 or active(state, "spectral_fang_exhaust")) then
      command, control = "stance vampire fang", "ctr vital stay"
    elseif not active(state, "spectral_fang_exhaust") then
      command, control = "stance spectral fang", "ctr push stay"
    end
    if command then return { steps = { command, control }, key = "combat:shadowfist:fang",
      cooldown = 30, priority = 75, expected_lag = 1 } end
  end
end

local function qi_inner(class, state, config)
  local options = (config.class and config.class[class]) or {}
  local minimum = tonumber(options.min_inner_qi) or 7
  local chakra, qi = M.current_chakra(state), tonumber(state.vitals.inner_qi) or 0
  if chakra and state.character.sublevel >= 100 and qi >= minimum then
    return "qi " .. (class == "shadowfist" and "drain " or "invert ") .. chakra, 15
  elseif chakra and qi >= minimum then
    return "qi strike " .. chakra, 15
  elseif active(state, "stone_fist") and qi >= minimum then
    return "qi punch", 5
  elseif active(state, "dagger_hand") and qi >= minimum then
    return "qi thrust", 5
  end
  return class == "shadowfist" and "vital" or "kick", 5
end

local function qi_action(class, state, config)
  if state.character.level ~= 125 then return nil, false end
  local options = (config.class and config.class[class]) or {}
  if options.qi_enabled == false then return nil, false end
  local steps, cooldown = {}, 5
  local outer_minimum = tonumber(options.min_outer_qi) or 10
  local opponent_level = tonumber(state.character.opponent_level) or 0
  if state.vitals.outer_qi >= outer_minimum and
      opponent_level > (tonumber(options.outer_opponent_level) or 180) then
    steps[#steps + 1] = state.character.sublevel >= 250 and "qi wave" or "qi blast"
  end
  if not rescue_pending(config) and state.vitals.lag <= 0 then
    local command, inner_cooldown = qi_inner(class, state, config)
    steps[#steps + 1], cooldown = command, math.max(cooldown, inner_cooldown)
  end
  if #steps == 0 then return nil, true end
  local spec = { key = "combat:" .. class .. ":qi", cooldown = cooldown,
    priority = 68, expected_lag = 1 }
  if #steps == 1 then spec.command = steps[1] else spec.steps = steps end
  return spec, true
end

function M.next_action(class, state, config)
  if not state.combat.active or state.character.class_key ~= class or not config.automation.autostance then return nil, false end
  local action = adaptive_stance(class, state, config)
  if action then return action, true end
  if class == "soldier" then
    action = soldier_stance(state)
    if action then return action, true end
  elseif class == "monk" then
    action = monk_rescue_stance(state, config)
    if action then return action, true end
    return qi_action(class, state, config)
  elseif class == "shadowfist" then
    action = shadow_stance(state)
    if action then return action, true end
    return qi_action(class, state, config)
  end
  return nil, false
end

function M.wrap(policy, class)
  local fallback = policy.next_skill
  policy.next_skill = function(state, config)
    local action, handled = M.next_action(class, state, config)
    if handled then return action end
    return fallback(state, config)
  end
  return policy
end

return M
