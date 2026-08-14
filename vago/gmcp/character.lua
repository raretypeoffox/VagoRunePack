local util = require("vago.core.util")
local classes = require("vago.data.classes")
local affects = require("vago.data.affects")
local M = {}

local cache_fields = {
  name = "text", class = "text", class_key = "text", race = "text",
  level = "number", sublevel = "number", alignment = "number",
  hitroll = "number", damroll = "number", armor = "number",
}

local function cache_key(field) return "vago.character." .. field end

function M.cache(character)
  if not (rune and rune.session and character and character.name ~= "" and character.class_key ~= "" and
      character.race ~= "" and (tonumber(character.level) or 0) > 0) then return false end
  for field in pairs(cache_fields) do
    local value = character[field]
    if value ~= nil then rune.session.set(cache_key(field), tostring(value)) end
  end
  return true
end

function M.restore()
  if not (rune and rune.session and rune.session.get) then return false end
  local values = {}
  for field, kind in pairs(cache_fields) do
    local value = rune.session.get(cache_key(field))
    if value ~= nil then values[field] = kind == "number" and (tonumber(value) or 0) or value end
  end
  if not values.name or values.name == "" or not values.class_key or values.class_key == "" then return false end
  values.raw = { race = values.race, level = tostring(values.level or 0),
    sublevel = tostring(values.sublevel or 0), restored = true }
  Vago.state.update("character", values, "character.restored")
  Vago.events.emit("character.restored", Vago.state.character)
  return true
end

function M.clear_cache()
  if not (rune and rune.session and rune.session.delete) then return end
  for field in pairs(cache_fields) do rune.session.delete(cache_key(field)) end
end

local function first(data, ...)
  for index = 1, select("#", ...) do
    local key = select(index, ...)
    if data[key] ~= nil then return data[key], true end
  end
  return nil, false
end

local function text_field(data, previous, normalizer, ...)
  local value, present = first(data, ...)
  if not present then return previous or "" end
  value = normalizer(value)
  -- AVATAR can briefly send an empty Char.Status while reconnecting. Once a
  -- stable identity value is known, an empty update must not erase it.
  if value == "" and previous and previous ~= "" then return previous end
  return value
end

local function number_field(data, previous, ...)
  local value, present = first(data, ...)
  if not present then return previous or 0 end
  return util.number(value, previous or 0)
end

function M.normalize(data, previous)
  data = type(data) == "table" and data or {}
  previous = type(previous) == "table" and previous or {}
  local class = text_field(data, previous.class, util.trim, "class", "class_name")
  local opponent, opponent_present = first(data, "opponent_name", "opponent")
  if opponent_present then
    opponent = util.trim(opponent)
    if util.lower(opponent) == "none" or opponent == "0" then opponent = "" end
  else
    opponent = previous.opponent or ""
  end
  return {
    name = text_field(data, previous.name, util.name, "character_name", "name"),
    race = text_field(data, previous.race, util.trim, "race"),
    class = class, class_key = classes.normalize(class),
    level = number_field(data, previous.level, "level"),
    sublevel = number_field(data, previous.sublevel, "sublevel"),
    alignment = number_field(data, previous.alignment, "alignment"),
    hitroll = number_field(data, previous.hitroll, "hitroll"),
    damroll = number_field(data, previous.damroll, "damroll"),
    armor = number_field(data, previous.armor, "ac"),
    opponent = opponent,
    opponent_hp = number_field(data, previous.opponent_hp, "opponent_health"),
    opponent_maxhp = number_field(data, previous.opponent_maxhp, "opponent_health_max"),
    opponent_level = number_field(data, previous.opponent_level, "opponent_level"),
    raw = util.merge(previous.raw or {}, data),
  }, data.affects ~= nil and affects.normalize(data.affects) or nil
end

function M.handle(data)
  if type(data) ~= "table" then return end
  local character, normalized_affects = M.normalize(data, Vago.state.character)
  local old_class = Vago.state.character.class_key
  Vago.state.update("character", character)
  M.cache(character)
  if normalized_affects then
    Vago.state.affects = normalized_affects
    Vago.events.emit("affects.changed", normalized_affects)
  end
  Vago.state.set_combat(character.opponent ~= "", character.opponent, "gmcp")
  if old_class ~= character.class_key then Vago.events.emit("character.class", character.class_key, old_class) end
  if data and (data.room_name or data.area_name) then
    Vago.gmcp.room.merge_status(data)
  end
end

return M
