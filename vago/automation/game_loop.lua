local buffs = require("vago.automation.buffs")
local maintenance = require("vago.automation.maintenance")
local races = require("vago.automation.races")
local M = {}

function M.request_group()
  if not Vago.state.session.connected or not Vago.state.session.gmcp then return false end
  local ok = rune.gmcp.send("Char.Group.List")
  if not ok then Vago.state.update("session", { gmcp = false }) end
  return ok == true
end

function M.tick()
  -- AVATAR does not reliably push membership/HP changes. Artemis requests this
  -- snapshot every five seconds; reuse the one allowed housekeeping timer.
  M.request_group()
  Vago.actions.pump()
  if Vago.state.combat.active then
    Vago.automation.combat.decide()
  else
    if Vago.automation.class_features then Vago.automation.class_features.process() end
    maintenance.process()
    buffs.process()
    races.process()
  end
end

function M.setup()
  rune.timer.every(5, M.tick, { name = "vago-housekeeping", group = "vago" })
end

return M
