local util = require("vago.core.util")
local M = {}

M.defaults = {
  mday = { timezone_difference = 0 },
  debug = false, server = "avatar.outland.org:3000",
  ui = { status = true, chat = false, affect_columns = 2, affect_width = 34 },
  session = { auto_connect = false, auto_login = true, reconnect = true },
  automation = { autocast = true, autoheal = false, autoskill = true, autobuff = true,
    autokill = true, autoaoe = true, autotarget = false, autorescue = false, autoracial = false, cast_spell = "magic missile",
    cast_spell_single = "magic missile", cast_spell_aoe = "", skill = "bash", kill_command = "kill",
    surge = 2, autosurge = true, autofrenzy = false, autostance = false, stance = "", min_mana = 0.15 },
  healing = { spell = "auto", target = "lowest", threshold = 0.85, critical = 0.40,
    min_mana = 0.10, jitter = 0.05, exclusions = {},
    classes = { cleric = true, priest = true, druid = true, paladin = true } },
  modifiers = { spell_lag = 1, skill_lag = 1, arcane_cost = 1, divine_cost = 1, psionic_cost = 1 },
  aoe = { excluded_rooms = {}, excluded_mobs = {} },
  rescue = { cooldown = 2, min_self_hp = 0.20, list = {}, echo = true,
    monitor_enabled = false, monitor_threshold = 0.25, small_hp = 2000,
    classes = { warrior = true, bodyguard = true, paladin = true, ranger = true, soldier = true } },
  targeting = { delay = 1, min_hp = 0.50, exclusions = {} },
  loot = { enabled = true, autojunk = true, autoalleg = true, alleg_bag = "alleg",
    pace = 0.1, warning_cooldown = 60 },
  fletch = { min_mana = 500 },
  recovery = { enabled = true, mday = true, routes = {}, heal_bots = {}, sleep_after = true,
    corpse_help_seconds = 600, corpse_helpers = { "Kano", "Alrin" },
    sanctuary_excluded_rooms = { ["a strange formation"] = true, ["the tears of kra"] = true } },
  support = { auto_gurney = false, salvation = false, soul_cleanse = false,
    threnody = false, remove_curse = false, poison = false,
    ordering = false, trace_actions = false },
  maintenance = { wake_when_recovered = true, alignment_warning = true, alignment_threshold = 750,
    warning_cooldown = 600, high_magick_spell = "" },
  buffs = {},
  preachup = {
    mday = true,
    druid_bots = { "Viridi", "Flutterfly", "Yorrick", "Idle", "Katya" },
    psi_bots = { "Neodox", "Xykith", "Raisteel", "Corimax", "Glitch", "Steeler" },
    priest_bots = { "Martyr", "Gobo", "Eiri", "Arby", "Textual", "Logic" },
    prayer = "", intervention_target = "", paladin_oath = "", cleric_spell = "",
    kinetic_enhancers = {}, stratums = {}, stratum_commands = {}, custom = {},
  },
  leader = { enabled = true, track = false }, follow = { portals = true, planes = true, beckon = true },
  safe_rooms = { areas = {}, rooms = {} },
  class = { bladedancer = { pattern = "", min_opponent_hp = 0.30,
    break_trance_mana = 2000, trance_mana_percent = 0.50,
    deepen_once_mana = 5000, deepen_twice_mana = 10000 },
    monk = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
    shadowfist = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
    rogue = { pick_bag = "loot", pick_item = "door", pick_ac_threshold = -1800,
      pick_low_ac_restore = { "lode", "dawiz" }, pick_other_restore = { "hand" } } },
  race = {},
}

local reserved = { defaults = true, load = true, set = true, save = true, get = true, snapshot = true,
  apply_defaults = true, _stored = true, _stored_identity = true, _profile_overrides = true }

function M.load(profile)
  profile = profile or {}
  local stored = rune and rune.store and rune.store.get and rune.store.get("vago.preferences") or {}
  if type(stored) ~= "table" then stored = {} end
  stored = util.copy(stored)
  local stored_identity = stored.__character_identity
  stored.__character_identity = nil
  local configured = util.merge(util.merge(M.defaults, stored), profile.overrides or {})
  -- Migrate the original Rune placeholder. Before level-aware healing existed,
  -- "divinity" was hard-coded and could not be selected through an alias.
  if stored.healing and stored.healing.spell == "divinity" and
      not (profile.overrides and profile.overrides.healing and profile.overrides.healing.spell) then
    configured.healing.spell = "auto"
  end
  configured.profile = { character = profile.character or "", password = profile.password, package_root = profile.package_root }
  for key in pairs(M) do if not reserved[key] then M[key] = nil end end
  for key, value in pairs(configured) do M[key] = value end
  M._stored = util.copy(stored)
  M._stored_identity = stored_identity
  M._profile_overrides = util.copy(profile.overrides or {})
  return M
end

function M.snapshot()
  local result = {}
  for key, value in pairs(M) do
    if type(value) ~= "function" and key ~= "defaults" and key ~= "profile" and key:sub(1, 1) ~= "_" then
      result[key] = util.copy(value)
    end
  end
  return result
end

-- Apply detected class/race defaults without persisting them. Explicit
-- profile.lua values always win. Stored alias preferences win only when they
-- were saved for this same character; another character's combat defaults and
-- manual settings must not leak into the new login.
function M.apply_defaults(values, opts)
  opts = opts or {}
  local function apply(target, detected, base, stored, overrides)
    for key, value in pairs(detected or {}) do
      if type(value) == "table" then
        if type(target[key]) ~= "table" then target[key] = {} end
        apply(target[key], value, type(base) == "table" and base[key] or nil,
          type(stored) == "table" and stored[key] or nil,
          type(overrides) == "table" and overrides[key] or nil)
      else
        local base_value = type(base) == "table" and base[key] or nil
        local stored_value = type(stored) == "table" and stored[key] or nil
        local override_value = type(overrides) == "table" and overrides[key] or nil
        if override_value == nil and (opts.force or stored_value == nil or stored_value == base_value) then
          target[key] = value
        end
      end
    end
  end
  apply(M, values, M.defaults, M._stored, M._profile_overrides)
  return M
end

function M.save()
  if rune and rune.store and rune.store.set then
    local values = M.snapshot()
    local character = rawget(_G, "Vago") and Vago.state and Vago.state.character
    local identity
    if character and character.name ~= "" and character.class_key ~= "" then
      identity = table.concat({ character.name, character.class_key, util.lower(character.race) }, "|")
      values.__character_identity = identity
    end
    local ok, err = rune.store.set("vago.preferences", values)
    if ok then
      local stored_values = util.copy(values)
      stored_values.__character_identity = nil
      M._stored, M._stored_identity = stored_values, identity
    end
    return ok, err
  end
  return true
end

function M.get(path)
  local current = M
  for part in tostring(path):gmatch("[^.]+") do if type(current) ~= "table" then return nil end; current = current[part] end
  return current
end

function M.set(path, value, persist)
  local parts = {}
  for part in tostring(path):gmatch("[^.]+") do parts[#parts + 1] = part end
  assert(#parts > 0, "configuration path is required")
  local current = M
  for index = 1, #parts - 1 do
    local key = parts[index]
    if type(current[key]) ~= "table" then current[key] = {} end
    current = current[key]
  end
  current[parts[#parts]] = value
  if persist ~= false then M.save() end
  return value
end

return M
