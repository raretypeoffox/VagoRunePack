local util = require("vago.core.util")
local M = { events = nil }

function M.reset()
  M.character = { name = "", class = "", class_key = "", race = "", level = 0, sublevel = 0,
    shadowed = false,
    opponent = "", opponent_hp = 0, opponent_maxhp = 0, opponent_level = 0 }
  M.vitals = { hp = 0, maxhp = 0, mana = 0, maxmana = 0, move = 0, maxmove = 0,
    lag = 0, position = "unknown", inner_qi = 0, outer_qi = 0,
    ammo = 0, max_ammo = 0, exhaustion = 0, dance = "", stance = "", oath = "", class_resource = 0,
    trance_depth = 0,
    monitor = "", monitor_hp = 0, monitor_maxhp = 0, surge = 0, quicken = 0,
    quicken_active = false, augment = 0 }
  M.affects = { raw = {}, by_id = {} }
  M.group = { members = {}, by_name = {}, leader = "", injured = 0, critical = 0 }
  M.room = { id = nil, name = "", area = "", zone = "", players = {}, mob_count = 0,
    thunderhead = false, safe = false, spell_blocked = false }
  -- Inventory is intentionally transient. GMCP snapshots and deltas populate it,
  -- but it is never copied to Rune's durable store or the reload session cache.
  M.inventory = { items = {}, by_id = {}, counts = {}, location = "inv", revision = 0 }
  M.combat = { active = false, opponent = "", source = nil, started_at = nil, stomper = false,
    chakras = {}, chakra_ambiguous = {} }
  M.recovery = { active = false, reason = "", phase = "idle", route = nil,
    started_at = nil, corpse_help_pending = false, warning = "" }
  M.session = { connected = false, gmcp = false, address = nil }
end
M.reset()

function M.bind(events) M.events = events end

function M.update(section, values, event_name)
  assert(type(M[section]) == "table", "unknown state section: " .. tostring(section))
  local changes = {}
  for key, value in pairs(values or {}) do
    if M[section][key] ~= value then
      changes[key] = { old = M[section][key], new = value }
      M[section][key] = value
    end
  end
  if next(changes) and M.events then
    M.events.emit(event_name or (section .. ".changed"), M[section], changes)
    M.events.emit("state.changed", section, M[section], changes)
  end
  return changes
end

function M.set_combat(active, opponent, source)
  active, opponent = active == true, util.trim(opponent)
  if M.combat.active == active and M.combat.opponent == opponent then return false end
  local previous = M.combat.active
  M.combat.active, M.combat.opponent, M.combat.source = active, active and opponent or "", source
  M.combat.started_at = active and (M.combat.started_at or os.time()) or nil
  if not active then M.combat.chakras, M.combat.chakra_ambiguous = {}, {} end
  if M.events then
    M.events.emit("combat.changed", M.combat, previous)
    M.events.emit(active and "combat.started" or "combat.ended", M.combat)
  end
  return true
end

function M.automation_block_reason()
  if not M.session.connected then return "disconnected" end
  if M.recovery and M.recovery.active then return "recovery" end
  if (M.vitals.maxhp > 0 and M.vitals.hp <= 0) or util.lower(M.vitals.position) == "dead" then return "dead" end
  local position = util.lower(M.vitals.position)
  if position == "" or position == "unknown" then return "unknown-position" end
  if position == "sleep" or position == "sleeping" then return "sleeping" end
  if position == "rest" or position == "resting" then return "resting" end
  if position == "incapacitated" or position == "mortally wounded" or position == "stunned" then return position end
  if M.room.safe then return "safe-room" end
  return nil
end

function M.can_automate() return M.automation_block_reason() == nil end
function M.effective_character()
  local character = util.copy(M.character)
  if character.shadowed and tonumber(character.level) == 125 then
    character.level, character.sublevel = 51, 999
  end
  return character
end
function M.self_hp_percent() return util.percent(M.vitals.hp, M.vitals.maxhp) end
function M.mana_percent() return util.percent(M.vitals.mana, M.vitals.maxmana) end

return M
