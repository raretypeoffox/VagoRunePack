local util = require("vago.core.util")
local aoe_data = require("vago.data.aoe")
local surge = require("vago.automation.surge")
local M = { thunderhead_pending_until = nil }

M._now = function() return os.time() end

local function list_contains(list, value)
  value = util.lower(value)
  for key, item in pairs(list or {}) do
    local candidate = type(key) == "string" and item == true and key or item
    if util.lower(candidate) == value then return true end
  end
  return false
end

local function has_substring(list, value)
  value = util.lower(value)
  for key, item in pairs(list or {}) do
    local candidate = type(key) == "string" and item == true and key or item
    if value:find(util.lower(candidate), 1, true) then return true end
  end
  return false
end

function M.is_aoe(spell, config)
  spell = util.lower(spell)
  if aoe_data.known_spells[spell] then return true end
  return spell ~= "" and spell == util.lower(config.automation.cast_spell_aoe)
end

function M.room_allows_aoe(state, config)
  local configured = config.aoe or {}
  if config.automation.autoaoe == false then return false end
  if aoe_data.excluded_rooms[state.room.name] or list_contains(configured.excluded_rooms, state.room.name) then return false end
  for _, player in ipairs(state.room.players or {}) do
    if tonumber(player.name) and not player.fullname:find("(CHARMED)", 1, true) then
      if has_substring(aoe_data.excluded_mobs, player.fullname) or
          has_substring(configured.excluded_mobs, player.fullname) then return false end
    end
  end
  return true
end

function M.count_mobs(state)
  if state.room.mob_count ~= nil then return math.max(tonumber(state.room.mob_count) or 0, 0) end
  local count = 0
  for _, player in ipairs(state.room.players or {}) do
    if tonumber(player.name) and not player.fullname:find("(CHARMED)", 1, true) then count = count + 1 end
  end
  return count
end

local function sorcerer_default(state)
  if state.character.level == 125 then
    return state.affects.by_id.brimstone_exhaust and "maelstrom" or "brimstone"
  elseif state.character.level == 51 then
    return state.character.sublevel > 100 and "torment" or "vamp"
  end
end

function M.select(state, config)
  local class, current = state.character.class_key, util.lower(config.automation.cast_spell)
  local single, area = util.lower(config.automation.cast_spell_single), util.lower(config.automation.cast_spell_aoe)
  if state.character.shadowed and state.character.level == 125 then
    local effective = state.effective_character()
    local defaults = require("vago.data.profile_defaults").resolve(effective).automation
    current, single, area = util.lower(defaults.cast_spell), util.lower(defaults.cast_spell_single),
      util.lower(defaults.cast_spell_aoe)
  end
  local mobs, allows = M.count_mobs(state), M.room_allows_aoe(state, config)

  if class == "sorcerer" then
    local fallback = sorcerer_default(state) or single or current
    local grouped = #(state.group.members or {}) > 1
    if state.character.level == 125 and mobs >= 3 and grouped and state.room.thunderhead and allows then
      return "call lightning"
    end
    return fallback
  end

  if class == "wizard" and state.affects.by_id.ether_crash == 2 then return single ~= "" and single or current end
  if not allows then return single ~= "" and single or current end
  if mobs >= 3 and area ~= "" then return area end
  if single ~= "" then return single end
  return current
end

function M.spell_lag(spell, state, config)
  local base = M.is_aoe(spell, config) and 6 or 5
  local modifier = tonumber(config.modifiers and config.modifiers.spell_lag) or 1
  local lag = base * modifier
  if state.vitals.quicken_active and (tonumber(state.vitals.quicken) or 0) > 0 then
    lag = lag * (1 - math.min(state.vitals.quicken, 18) / 18)
  end
  return math.max(lag, 0.5)
end

local function minimum_mana(state)
  local level = state.effective_character and state.effective_character().level or state.character.level
  if level == 125 then return 500 end
  if level == 51 then return 200 end
  return 50
end

local function cast_action(spell, state, config, target, allow_surge, lag_override)
  local command = "cast '" .. spell .. "'" .. (target and (" " .. target) or "")
  local lag = lag_override or M.spell_lag(spell, state, config)
  local steps, surge_level = surge.steps(command, spell, lag, state, config, allow_surge)
  return { steps = steps, key = "combat:cast", priority = 60, expected_lag = lag,
    kind = "cast", spell = spell, surge = surge_level }
end

local function first_mob(state)
  for _, player in ipairs(state.room.players or {}) do
    if tonumber(player.name) and not player.fullname:find("(CHARMED)", 1, true) then return player end
  end
end

local function thunderhead_pending()
  return M.thunderhead_pending_until and M._now() < M.thunderhead_pending_until
end

local function stormlord_action(state, config)
  local mana = tonumber(state.vitals.mana) or 0
  local thunderhead = state.room.thunderhead
  if thunderhead then M.thunderhead_pending_until = nil end
  if state.affects.by_id.solitude and state.combat.active and state.character.opponent == "" then
    if thunderhead_pending() or mana < 1000 then return nil end
    local mob = first_mob(state)
    if not mob then return nil end
    M.thunderhead_pending_until = M._now() + 10
    return cast_action("thunderhead", state, config, mob.name, false, 2)
  end
  if not thunderhead then
    if thunderhead_pending() or mana < 1000 then return nil end
    M.thunderhead_pending_until = M._now() + 10
    return cast_action("thunderhead", state, config, nil, false, 2)
  end
  if not M.room_allows_aoe(state, config) then return nil end
  return cast_action("call lightning", state, config, nil, true)
end

function M.next_cast(state, config)
  if not config.automation.autocast then return nil end
  if state.vitals.mana <= minimum_mana(state) then return nil end

  if state.character.class_key == "psionicist" and state.combat.stomper and
      not state.affects.by_id.kinetic_chain then
    if state.character.level == 125 then return cast_action("mindwipe", state, config, nil, true)
    elseif state.character.level == 51 and state.character.sublevel >= 101 then
      return cast_action("rupture", state, config, nil, true)
    end
  end

  if state.character.class_key == "stormlord" and state.character.level == 125 and
      util.lower(config.automation.cast_spell) == "call lightning" then
    return stormlord_action(state, config)
  end

  local spell = M.select(state, config)
  if not spell or spell == "" then return nil end
  if M.is_aoe(spell, config) and not M.room_allows_aoe(state, config) then return nil end
  if spell == "call lightning" and state.character.class_key ~= "stormlord" and
      not state.room.thunderhead then return nil end
  return cast_action(spell, state, config, nil, true)
end

function M.on_mob_death(state)
  state = state or Vago.state
  state.room.mob_count = math.max((tonumber(state.room.mob_count) or 1) - 1, 0)
end

function M.reset_combat()
  M.thunderhead_pending_until = nil
end

return M
