local util = require("vago.core.util")
local safe_rooms = require("vago.data.safe_rooms")
local M = {}

local function refresh_safe()
  Vago.state.room.safe = safe_rooms.is_safe(Vago.state.room, Vago.config.safe_rooms)
end

function M.handle_info(data)
  data = type(data) == "table" and data or {}
  Vago.state.combat.stomper = false
  Vago.state.update("room", { id = data.num or data.id, name = util.trim(data.name),
    area = util.trim(data.area or data.area_name), zone = util.trim(data.zone or data.area_name),
    raw_info = data, spell_blocked = false })
  if Vago.actions then Vago.actions.clear_blocks("room") end
  refresh_safe()
  Vago.events.emit("room.changed", Vago.state.room)
end

function M.merge_status(data)
  local values = {}
  if data.room_name then values.name = util.trim(data.room_name) end
  if data.area_name then values.area, values.zone = util.trim(data.area_name), util.trim(data.area_name) end
  Vago.state.update("room", values)
  refresh_safe()
end

function M.handle_players(data)
  local list = data
  if type(data) == "table" and type(data.players) == "table" then list = data.players end
  if type(list) ~= "table" then list = {} end
  local players, mob_count, stomper = {}, 0, false
  for _, raw in ipairs(list) do
    if type(raw) == "table" then
      local player = { name = tostring(raw.name or ""),
        fullname = tostring(raw.fullname or raw.name or ""), raw = raw }
      players[#players + 1] = player
      if tonumber(player.name) and not player.fullname:find("(CHARMED)", 1, true) then mob_count = mob_count + 1 end
      if util.lower(raw.spec) == "spec_stomp_em" then stomper = true end
    end
  end
  Vago.state.room.players, Vago.state.room.mob_count = players, mob_count
  Vago.state.combat.stomper = stomper
  Vago.events.emit("room.players", players)
end

return M
