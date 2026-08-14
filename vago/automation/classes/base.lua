local util = require("vago.core.util")
local spells = require("vago.automation.spells")
local M = {}

local function class_config(config) return type(config.class) == "table" and config.class or {} end

local function generic_skill(name, spec, state, config)
  if not spec.skill or not config.automation.autoskill then return nil end
  if spec.qi and state.character.level == 125 then
    local minimum = tonumber(class_config(config).min_qi) or 1
    if (state.vitals.inner_qi + state.vitals.outer_qi) < minimum then return nil end
  end
  local stance = util.lower(config.automation.stance):gsub("%s+", "_")
  if config.automation.autostance and not spec.manages_stance and stance ~= "" and
      not state.affects.by_id["stance_" .. stance] then
    return { command = "stance " .. config.automation.stance, key = "combat:" .. name .. ":stance",
      cooldown = 4, priority = 75, expected_lag = 1 }
  end
  local skill = util.trim(config.automation.skill)
  if skill == "" then return nil end
  return { command = skill, key = "combat:" .. name .. ":skill", cooldown_key = "combat:skill",
    cooldown = 0.5, priority = 60, expected_lag = 2 }
end

local function cast_special(name, spec, state, config)
  local options = class_config(config)
  if spec.quickcast and options.quickcast ~= false and not state.affects.by_id.quickcast_exhaust then
    local hp = util.percent(state.character.opponent_hp, state.character.opponent_maxhp)
    local opponent_level = tonumber(state.character.opponent_level) or 0
    local command
    if state.character.level == 125 and opponent_level > 140 and hp > 0.40 then
      command = "quickcast mindwipe eye"
    elseif state.character.level == 51 and state.character.sublevel > 250 and opponent_level > 60 and hp > 0.40 then
      command = "quickcast fear"
    end
    if command then
      return { command = command, key = "combat:" .. name .. ":quickcast",
        cooldown = 30, priority = 70, expected_lag = 1 }
    end
  end
  if spec.kinetic and util.trim(options.kinetic_command) ~= "" and
      not state.affects.by_id.kinetic_chain then
    return { command = util.trim(options.kinetic_command), key = "combat:" .. name .. ":kinetic",
      cooldown = 15, priority = 70, expected_lag = 2 }
  end
end

local function skill_special(name, spec, state, config)
  local options = class_config(config)
  if spec.ammo and state.vitals.max_ammo > 0 and state.vitals.ammo <= 0 then
    local reload = util.trim(options.reload_command)
    if reload == "" then reload = "reload" end
    return { command = reload, key = "combat:" .. name .. ":reload",
      cooldown = 3, priority = 70, expected_lag = 1 }
  end
  if spec.dance and util.trim(options.dance) ~= "" then
    local dance = util.lower(options.dance):gsub("%s+", "_")
    if not state.affects.by_id[dance] and not state.affects.by_id[dance .. "_exhaust"] then
      return { command = "stance " .. util.trim(options.dance), key = "combat:" .. name .. ":dance",
        cooldown = 5, priority = 70, expected_lag = 1 }
    end
  end
  if spec.rally and state.character.level == 51 and config.automation.autostance and
      not state.affects.by_id.rally then
    return { command = "rally", key = "combat:" .. name .. ":rally",
      cooldown = 60, priority = 70, expected_lag = 1 }
  end
end

function M.new(name, spec)
  spec = spec or {}
  local policy = { name = name, allows_cast = spec.cast == true, allows_skill = spec.skill == true }
  local function active(state) return state.character.class_key == name and state.combat.active end
  function policy.next_cast(state, config)
    if not active(state) or not spec.cast or not config.automation.autocast then return nil end
    return cast_special(name, spec, state, config) or spells.next_cast(state, config)
  end
  function policy.next_skill(state, config)
    if not active(state) then return nil end
    return skill_special(name, spec, state, config) or generic_skill(name, spec, state, config)
  end
  function policy.next_action(state, config)
    return policy.next_cast(state, config) or policy.next_skill(state, config)
  end
  return policy
end

return M
