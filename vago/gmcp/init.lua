local M = {}

function M.setup()
  M.vitals = require("vago.gmcp.vitals")
  M.character = require("vago.gmcp.character")
  M.group = require("vago.gmcp.group")
  M.room = require("vago.gmcp.room")
  M.items = require("vago.gmcp.items")
  rune.gmcp.subscribe("Char")
  rune.gmcp.subscribe("Room")
  rune.gmcp.on("Char.Vitals", M.vitals.handle, { name = "vago-char-vitals", group = "vago" })
  rune.gmcp.on("Char.Status", M.character.handle, { name = "vago-char-status", group = "vago" })
  rune.gmcp.on("Char.Group.List", M.group.handle, { name = "vago-char-group-list", group = "vago" })
  rune.gmcp.on("Room.Info", M.room.handle_info, { name = "vago-room-info", group = "vago" })
  rune.gmcp.on("Room.Players", M.room.handle_players, { name = "vago-room-players", group = "vago" })
  rune.gmcp.on("Char.Items.List", M.items.handle_list, { name = "vago-char-items-list", group = "vago" })
  rune.gmcp.on("Char.Items.Add", M.items.handle_add, { name = "vago-char-items-add", group = "vago" })
  rune.gmcp.on("Char.Items.Remove", M.items.handle_remove, { name = "vago-char-items-remove", group = "vago" })
  M.character.restore()
  return M
end

return M
