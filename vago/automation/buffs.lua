local M = {}

function M.stealth_lost(kind)
  kind = tostring(kind or ""):lower():gsub("%s+", "_")
  local command = kind == "move_hidden" and "move hidden" or kind == "sneak" and "sneak" or nil
  if not command or not Vago.config.automation.autobuff or
      not Vago.state.affects.by_id.fortitude or not Vago.state.can_automate() then return false end
  return Vago.actions.submit({
    command = command, key = "buff:stealth:" .. kind, cooldown_key = "buff:stealth:" .. kind,
    cooldown = 60, priority = 48, expected_lag = 1,
    guard = function(state)
      return Vago.config.automation.autobuff and state.can_automate() and
        state.affects.by_id.fortitude and not state.affects.by_id[kind]
    end,
  })
end

local function ordered(config)
  local result = {}
  for _, buff in ipairs(config.buffs or {}) do result[#result + 1] = buff end
  table.sort(result, function(a, b)
    local ap = a.affect == "sanctuary" and 1000 or (a.priority or 50)
    local bp = b.affect == "sanctuary" and 1000 or (b.priority or 50)
    return ap > bp
  end)
  return result
end

function M.next_buff(state, config)
  if not config.automation.autobuff or state.combat.active or not state.can_automate() then return nil end
  for _, buff in ipairs(ordered(config)) do
    if buff.enabled ~= false and buff.command and (not buff.affect or not state.affects.by_id[buff.affect]) and
      (not buff.exhaust or not state.affects.by_id[buff.exhaust]) then return buff end
  end
end

function M.process()
  local buff = M.next_buff(Vago.state, Vago.config)
  if not buff then return false end
  return Vago.actions.submit({ command = buff.command, key = "buff:" .. (buff.affect or buff.command),
    cooldown = buff.cooldown or 5, priority = buff.affect == "sanctuary" and 85 or (buff.priority or 40), expected_lag = buff.lag or 1 })
end

return M
