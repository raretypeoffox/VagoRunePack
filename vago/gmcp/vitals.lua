local util = require("vago.core.util")
local M = {}

local function normalize_necromancer(payload)
  if type(payload) ~= "table" then return nil end
  local result = { abomination_weight = util.number(payload.abom_weight, 0),
    max_abomination_weight = util.number(payload.max_abom_weight, 0), abominations = {} }
  for _, item in ipairs(payload.abominations or {}) do
    result.abominations[#result.abominations + 1] = { serial = tostring(item.serial_number or ""),
      type = item.type, name = item.name, ttl = util.number(item.ttl, 0), level = util.number(item.level, 0),
      hp = util.number(item.hp, 0), maxhp = util.number(item.hp_max, 0) }
  end
  return result
end

function M.normalize(data)
  data = type(data) == "table" and data or {}
  return {
    hp = util.number(data.hp, 0), maxhp = util.number(data.maxhp, 0),
    mana = util.number(data.mp or data.mana, 0), maxmana = util.number(data.maxmp or data.maxmana, 0),
    move = util.number(data.mv or data.move, 0), maxmove = util.number(data.maxmv or data.maxmove, 0),
    lag = math.max(util.number(data.lag, 0), 0), position = util.lower(data.position or "unknown"),
    inner_qi = util.number(data.innerqi, 0), outer_qi = util.number(data.outerqi, 0),
    ammo = util.number(data.ammo or data.ammunition, 0),
    max_ammo = util.number(data.maxammo or data.max_ammunition, 0),
    exhaustion = util.number(data.exhaustion, 0),
    dance = util.lower(data.dance or ""), stance = util.lower(data.stance or ""),
    trance_depth = util.number(data.trance_depth),
    oath = util.lower(data.oath or ""), class_resource = util.number(data.class_resource or data.resource, 0),
    surge = util.number(data.surge, 0), quicken = util.number(data.quicken, 0), augment = util.number(data.augment, 0),
    items = util.number(data.items, 0), weight = util.number(data.wgt, 0), maxweight = util.number(data.maxwgt, 0),
    monitor_hp = util.number(data.monhp, 0), monitor_maxhp = util.number(data.maxmonhp, 0),
    necromancer = normalize_necromancer(data.necromancer), raw = data,
  }
end

function M.handle(data)
  local normalized = M.normalize(data)
  Vago.state.update("vitals", normalized)
  Vago.actions.on_lag(normalized.lag)
  Vago.events.emit("vitals.updated", Vago.state.vitals)
end

return M
