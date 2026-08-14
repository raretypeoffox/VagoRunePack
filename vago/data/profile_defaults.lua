local util = require("vago.core.util")
local M = { initialized = nil }

local frenzy_classes = {
  berserker = true, archer = true, assassin = true, fusilier = true, soldier = true,
  psionicist = true, rogue = true, black_circle_initiate = true, druid = true, fury = true,
}

local function caster(result, spell, single, aoe)
  result.automation.autocast = true
  result.automation.cast_spell = spell
  result.automation.cast_spell_single = single or spell
  result.automation.cast_spell_aoe = aoe or ""
end

function M.resolve(character)
  local class = character.class_key or ""
  local race = util.lower(character.race):gsub("[%s%-]", "_")
  local level = tonumber(character.level) or 0
  local sublevel = tonumber(character.sublevel) or 0
  local result = {
    automation = {
      autocast = false, autoheal = false, autoskill = false, autokill = true, autotarget = false,
      autoracial = race == "troll", autofrenzy = level ~= 250 and race ~= "high_elf" and frenzy_classes[class] == true,
      cast_spell = "", cast_spell_single = "", cast_spell_aoe = "", skill = "",
      kill_command = "kill", surge = level == 125 and 2 or 1,
    },
    healing = { target = "lowest" },
  }

  if class == "mage" then
    if level == 125 and sublevel > 500 then caster(result, "void seeker", "void seeker", "banshee wail")
    elseif level == 125 then caster(result, "maelstrom", "maelstrom", "meteor swarm")
    elseif level == 51 then caster(result, "disintegrate", "disintegrate", "acid rain") end
  elseif class == "wizard" then
    if level == 125 then caster(result, "maelstrom", "maelstrom", "meteor swarm")
    elseif level == 51 then caster(result, "disintegrate", "disintegrate", "acid rain") end
  elseif class == "sorcerer" then
    if level == 125 then caster(result, "brimstone")
    elseif level == 51 then caster(result, sublevel > 100 and "torment" or "vamp") end
  elseif class == "stormlord" then
    if level == 125 then
      caster(result, "call lightning", "thunderhead", "call lightning")
      result.automation.autokill = false
    elseif level == 51 then caster(result, "disintegrate") end
  elseif class == "psionicist" then
    if level == 125 then caster(result, "fandango"); result.automation.surge = 1
    elseif level == 51 then caster(result, "dancing weapon"); result.automation.surge = 1 end
  elseif class == "mindbender" then
    if level == 125 then caster(result, "fracture"); result.automation.surge = 2
    elseif level == 51 then caster(result, "ultrablast"); result.automation.surge = 1 end
  elseif class == "fury" and level == 51 then
    caster(result, "lash")
  end

  if (class == "cleric" or class == "druid" or class == "priest") and level >= 51 then
    result.automation.autoheal = true
  elseif class == "paladin" and level == 125 then
    result.automation.autoheal = true
    result.healing.target = character.name
  end

  if class == "rogue" then
    if level == 125 then result.automation.kill_command = "ass"
    elseif sublevel > 101 then result.automation.kill_command = "bs"
    elseif level >= 50 then result.automation.kill_command = "murder" end
  elseif class == "assassin" then
    if level == 125 then result.automation.kill_command = "ass"
    elseif level == 51 then result.automation.kill_command = "surp" end
  elseif (class == "bladedancer" or class == "shadowfist") and level == 51 then
    result.automation.kill_command = "surp"
    if sublevel > 101 then result.automation.autoskill = true; result.automation.skill = "vs" end
  elseif class == "black_circle_initiate" then
    if level == 125 then
      result.automation.kill_command = "ass"
      result.automation.autoskill = true
      result.automation.skill = "vs eye"
      result.automation.autotarget = true
    elseif level == 51 then
      result.automation.kill_command = sublevel < 101 and "surp" or "shadowcast fear"
    elseif level < 51 then result.automation.kill_command = "surp" end
  elseif class == "priest" and level > 51 then
    result.automation.kill_command = ""
  end

  if class == "soldier" and level == 125 then
    result.automation.autoskill = true
    result.automation.skill = "focus"
  end
  return result
end

function M.apply(character, config)
  if not character or character.name == "" or character.class_key == "" then return false end
  local raw = character.raw or {}
  if raw.level == nil or raw.sublevel == nil or raw.race == nil then return false end
  local identity = table.concat({ character.name, character.class_key, util.lower(character.race) }, "|")
  if M.initialized == identity then return false end
  config.apply_defaults(M.resolve(character), { force = config._stored_identity ~= identity })
  M.initialized = identity
  return true
end

return M
