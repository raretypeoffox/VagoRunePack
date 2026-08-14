local util = require("vago.core.util")
local M = {}

local function race_key(value) return util.lower(value):gsub("[%s%-]", "_") end
local function settings(config, key)
  local value = type(config.race) == "table" and config.race[key] or nil
  return type(value) == "table" and value or {}
end
local function ready(state, affect, exhaust)
  return not state.affects.by_id[affect] and not state.affects.by_id[exhaust]
end
local function action(command, key, priority)
  return { command = command, key = "racial:" .. key, kind = "racial",
    cooldown = 30, priority = priority or 70, expected_lag = 1 }
end

function M.next_action(state, config)
  if not config.automation.autoracial or not state.can_automate() then return nil end
  local key = race_key(state.character.race)
  if settings(config, key).enabled == false then return nil end
  local level, opponent = state.character.level, tonumber(state.character.opponent_level) or 0
  local leader = util.lower(state.group.leader) == util.lower(state.character.name)

  if key == "troll" then
    local hp = tonumber(settings(config, key).hp) or tonumber(config.race.troll_hp) or 0.50
    if state.combat.active and state.self_hp_percent() < hp and state.vitals.hp > 100 and
        state.affects.by_id.foci and ready(state, "racial_revival", "racial_revival_fatigue") then
      return action("racial revival", "revival", 95)
    end
  elseif key == "firedrake" then
    if state.combat.active and not leader and ready(state, "racial_breath", "racial_breath_fatigue") and
        ((level == 125 and opponent > 160) or (level == 51 and opponent > 65)) then
      return action("racial breath", "breath")
    end
  elseif key == "dragon" then
    if state.combat.active and not leader and level == 125 and opponent > 180 and
        ready(state, "racial_breath", "racial_breath_fatigue") then
      return action("racial breath full", "breath")
    end
  elseif key == "kzinti" or key == "half_orc" or key == "orc" then
    local physical = (tonumber(state.character.damroll) or 0) > (level == 125 and 200 or 100)
    if key ~= "kzinti" then physical = physical or
      (tonumber(state.character.hitroll) or 0) > (level == 125 and 200 or 100) end
    if state.combat.active and (level == 125 or level == 51) and physical and
        ready(state, "racial_frenzy", "racial_frenzy_fatigue") then
      return action("racial frenzy", "frenzy")
    end
  elseif key == "ignatur" then
    if state.combat.active and level == 51 and ready(state, "racial_fire_aura", "racial_fire_aura_fatigue") then
      return action("racial fireaura", "fire-aura")
    end
  elseif key == "illithid" then
    local difference = level == 125 and 25 or 10
    if state.combat.active and opponent > level + difference and
        ready(state, "racial_mindflay", "racial_mindflay_fatigue") then
      return action("racial mindflay", "mindflay")
    end
  elseif key == "drider" then
    if state.combat.active and ready(state, "racial_imbue", "racial_imbue_fatigue") then
      return action("racial imbue", "imbue")
    end
  elseif key == "giant" then
    if not state.combat.active and ready(state, "racial_frenzy", "racial_frenzy_fatigue") then
      return action("racial frenzy", "frenzy", 45)
    end
  elseif key == "gargoyle" then
    if not state.combat.active and ready(state, "racial_galvanize", "racial_galvanize_fatigue") then
      return action("racial galvanize", "galvanize", 45)
    end
  end
end

function M.process()
  local next_action = M.next_action(Vago.state, Vago.config)
  if not next_action then return false end
  return Vago.actions.submit(next_action)
end

return M
