local util = require("vago.core.util")
local M = {}

function M.allowed(player, config)
  if type(player) ~= "table" or tonumber(player.name) == nil then return false end
  local fullname = util.lower(player.fullname)
  if fullname:find("(charmed)", 1, true) then return false end
  for _, text in ipairs(config.targeting.exclusions or {}) do
    if fullname:find(util.lower(text), 1, true) then return false end
  end
  return true
end

function M.select_target(players, config)
  for _, player in ipairs(players or {}) do if M.allowed(player, config) then return player end end
end

function M.process(players)
  if not Vago.config.automation.autotarget or Vago.state.combat.active or not Vago.state.can_automate() or
    Vago.state.self_hp_percent() < Vago.config.targeting.min_hp then return false end
  local target = M.select_target(players or Vago.state.room.players, Vago.config)
  if not target then return false end
  local function submit()
    if Vago.config.automation.autotarget and not Vago.state.combat.active then
      Vago.actions.submit({ command = Vago.config.automation.kill_command .. " " .. target.name,
        key = "target:" .. target.name, cooldown = 2, priority = 35, expected_lag = 1 })
    end
  end
  if rune and rune.timer and rune.timer.after then
    rune.timer.after(Vago.config.targeting.delay, submit, { name = "vago-autotarget", group = "vago" })
  else submit() end
  return true
end

return M
