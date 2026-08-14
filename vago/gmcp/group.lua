local util = require("vago.core.util")
local classes = require("vago.data.classes")
local M = {}

local function can_heal(member, exclusions)
  local position = util.lower(member.position)
  if position == "sleep" or position == "rest" or position == "sleeping" or position == "resting" then return false end
  if member.class_key == "necromancer" then return false end
  return not exclusions[util.lower(member.name)]
end

function M.normalize(data, config)
  local list = data
  if type(data) == "table" and type(data.group) == "table" then list = data.group end
  if type(data) == "table" and type(data.list) == "table" then list = data.list end
  if type(list) ~= "table" then list = {} end
  local exclusions = {}
  for name, excluded in pairs((config.healing and config.healing.exclusions) or {}) do if excluded then exclusions[util.lower(name)] = true end end
  local result = { members = {}, by_name = {}, leader = "", injured = 0, critical = 0 }
  for _, raw in ipairs(list) do
    if type(raw) == "table" then
      local member = { name = util.name(raw.name), class = util.trim(raw.class), class_key = classes.normalize(raw.class),
        race = util.trim(raw.race), position = util.lower(raw.position), hp = util.number(raw.hp, 0),
        maxhp = util.number(raw.maxhp, 0), mana = util.number(raw.mp, 0), maxmana = util.number(raw.maxmp, 0),
        leader = util.boolean(raw.leader, false), level = raw.level, raw = raw }
      member.hp_percent = util.percent(member.hp, member.maxhp)
      result.members[#result.members + 1] = member
      result.by_name[util.lower(member.name)] = member
      if member.leader then result.leader = member.name end
      if can_heal(member, exclusions) and member.maxhp > 0 then
        if member.hp_percent < (config.healing.threshold or 0.85) then result.injured = result.injured + 1 end
        if member.hp_percent < (config.healing.critical or 0.40) then result.critical = result.critical + 1 end
      end
    end
  end
  return result
end

function M.handle(data)
  Vago.state.group = M.normalize(data, Vago.config)
  Vago.events.emit("group.changed", Vago.state.group)
end

return M
