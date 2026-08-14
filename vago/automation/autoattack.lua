local util = require("vago.core.util")
local M = {}

local function safe_target(value)
  local target = util.trim(value):gsub("%.$", "")
  if target == "" or target:find("[;\r\n]") then return nil end
  return target
end

function M.resolve_killstyle(state, config)
  local style = util.lower(config.automation.kill_command)
  if style == "" then return nil end
  if style == "pounce" and state.self_hp_percent() < 0.50 then return "kill" end
  if style == "shadowcast" then
    if state.character.class_key == "black_circle_initiate" and
      (state.character.level == 125 or state.character.sublevel > 101) then
      return "shadowcast fear"
    end
    return "surp"
  end
  return style
end

function M.on_leader_kill(attacker, victim, state, config)
  state, config = state or Vago.state, config or Vago.config
  if not config.automation.autokill then return false, "disabled" end
  if config.automation.autotarget then return false, "autotarget" end
  if state.combat.active then return false, "combat" end
  if not state.can_automate() then return false, state.automation_block_reason() end

  local leader = util.lower(state.group.leader)
  if leader == "" or util.lower(attacker) ~= leader then return false, "not-leader" end
  if util.lower(state.character.name) == leader then return false, "is-leader" end

  local target, style = safe_target(victim), M.resolve_killstyle(state, config)
  if not target then return false, "invalid-target" end
  if not style then return false, "no-killstyle" end
  return Vago.actions.submit({
    command = style .. " " .. target,
    key = "autokill:" .. util.lower(target),
    cooldown = 2,
    priority = 80,
    expected_lag = 1,
    target = target,
  })
end

return M
