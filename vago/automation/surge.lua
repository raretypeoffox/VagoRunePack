local util = require("vago.core.util")
local M = {}

local maximums = {
  necromancer = 1, paladin = 1, soldier = 1, berserker = 1, bodyguard = 1, ripper = 1,
  rogue = 2, warrior = 2, archer = 2, assassin = 2, priest = 2, druid = 2,
  cleric = 3, monk = 3, bladedancer = 3, black_circle_initiate = 3, shadowfist = 3, stormlord = 3,
  psionicist = 4, fury = 4, vizier = 4,
  mage = 5, wizard = 5, mindbender = 5, sorcerer = 5,
}

local function clamp(value, maximum)
  value, maximum = tonumber(value) or 1, tonumber(maximum) or 5
  return math.max(1, math.min(value, maximum))
end

function M.maximum(state)
  if state.character.level == 250 then return 5 end
  return maximums[state.character.class_key] or 5
end

local function cost_modifier(config, kind)
  return tonumber(config.modifiers and config.modifiers[kind .. "_cost"]) or 1
end

function M.stop_mana(state, config)
  if state.character.level ~= 125 then return 3500 end
  local class = state.character.class_key
  if class == "mage" then return 9000 * cost_modifier(config, "arcane") end
  if class == "wizard" or class == "sorcerer" or class == "stormlord" then
    return 10000 * cost_modifier(config, "arcane")
  end
  if class == "mindbender" or class == "psionicist" then return 9000 * cost_modifier(config, "psionic") end
  return 3500
end

function M.level(spell, state, config)
  if state.character.shadowed and state.character.level == 125 then return 1 end
  local maximum = M.maximum(state)
  local level = clamp(config.automation.surge, maximum)
  if level <= 1 or state.character.level == 250 or config.automation.autosurge == false then return level end
  local stop = M.stop_mana(state, config)
  local mana = tonumber(state.vitals.mana) or 0
  if mana < stop then return 1 end
  if state.character.class_key == "wizard" and state.affects.by_id.ether_crash == 1 and
      util.lower(spell) == util.lower(config.automation.cast_spell_aoe) then
    return maximum
  end
  if mana > stop * 8 then level = level + 2
  elseif mana > stop * 4 then level = level + 1 end
  if level < 5 and util.lower(spell) == "signature spell" then level = level + 1 end
  return clamp(level, maximum)
end

function M.steps(command, spell, expected_lag, state, config, allow)
  local level = allow == false and 1 or M.level(spell, state, config)
  if level <= 1 then return { { command = command, expected_lag = expected_lag,
    retry_on_failure = true, max_retries = 1 } }, level end
  local function reset_surge()
    if Vago and Vago.actions then
      Vago.actions.submit({ command = "surge off", key = "combat:surge-cleanup",
        priority = 119, expected_lag = 0.25, allow_suppressed = true })
    end
  end
  return {
    { command = "surge " .. level, expected_lag = 0.25 },
    { command = command, expected_lag = expected_lag, retry_on_failure = true,
      max_retries = 1, on_failure = reset_surge },
    { command = "surge off", expected_lag = 0.25, allow_suppressed = true },
  }, level
end

return M
