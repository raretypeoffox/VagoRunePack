local util = require("vago.core.util")

local M = { active = false, command = "", paused = "", cycles = 0 }

local classes = { archer = true, assassin = true, fusilier = true }

local function position()
  return util.lower(Vago.state.vitals.position)
end

local function alive_and_connected()
  local state = Vago.state
  return state.session.connected and not state.recovery.active and
    state.vitals.hp > 0 and position() ~= "dead"
end

local function cancel_queued()
  Vago.actions.cancel(function(action) return action.kind == "fletch" end)
end

local function submit(spec)
  spec.kind, spec.priority = "fletch", spec.priority or 25
  spec.allow_suppressed = true
  spec.guard = function()
    return M.active and alive_and_connected() and not Vago.state.combat.active
  end
  return Vago.actions.submit(spec)
end

local function mana_ready()
  local state, config = Vago.state, Vago.config.fletch
  if state.character.level ~= 125 then return true end
  return state.vitals.mana >= (tonumber(config.min_mana) or 500)
end

local function mana_full()
  local vitals = Vago.state.vitals
  return vitals.maxmana > 0 and vitals.mana >= vitals.maxmana
end

local function queue_next()
  if not M.active or not alive_and_connected() then return false end
  if Vago.state.combat.active then M.paused = "combat"; return true end

  if not mana_ready() then
    M.paused = "mana"
    if position() ~= "sleep" and position() ~= "sleeping" then
      submit({ command = "sleep", key = "fletch:sleep", phase = "sleep", expected_lag = 1 })
    end
    return true
  end

  if position() == "sleep" or position() == "sleeping" or
      position() == "rest" or position() == "resting" then
    M.paused = "posture"
    submit({ command = "stand", key = "fletch:stand", phase = "stand", expected_lag = 1 })
    return true
  end

  M.paused = ""
  return submit({
    command = M.command, key = "fletch:craft", phase = "craft", expected_lag = 3,
    on_success = function()
      if not M.active then return end
      submit({
        command = "score", key = "fletch:score", phase = "score", expected_lag = 1,
        on_success = queue_next,
      })
    end,
  })
end

function M.start(arguments)
  arguments = util.trim(arguments)
  local lowered = util.lower(arguments)
  if lowered == "off" or lowered == "stop" then return M.stop("manual") end
  if not classes[Vago.state.character.class_key] then return false, "not-fletcher" end
  if not alive_and_connected() then return false, "unavailable" end

  local words = util.split_words(arguments)
  if #words < 1 or #words > 3 then return false, "usage" end
  for _, word in ipairs(words) do
    if not word:match("^[%w'%-]+$") then return false, "invalid-argument" end
  end

  cancel_queued()
  M.active, M.command, M.paused, M.cycles = true, "fletch " .. table.concat(words, " "), "", 0
  local accepted, reason = queue_next()
  if not accepted then M.active = false; return false, reason end
  return true
end

function M.stop(reason)
  M.active, M.paused = false, reason or "manual"
  cancel_queued()
  return true, M.paused
end

function M.result()
  if not M.active then return false end
  M.cycles = M.cycles + 1
  local current = Vago.actions.inflight
  if current and current.kind == "fletch" and current.phase == "craft" then
    return Vago.actions.complete("fletch-result")
  end
  return true
end

function M.fatal(reason)
  if not M.active then return false end
  M.stop(reason or "fletch-error")
  rune.echo(rune.style.red("AutoFletch stopped:") .. " " .. tostring(reason or "fletch error"))
  return true
end

function M.status()
  if not M.active then return "off" .. (M.paused ~= "" and (" (" .. M.paused .. ")") or "") end
  local suffix = M.paused ~= "" and ("; paused for " .. M.paused) or ""
  return "on; " .. M.command .. "; cycles " .. tostring(M.cycles) .. suffix
end

function M.setup()
  Vago.events.on("combat.started", function()
    if M.active then M.paused = "combat"; cancel_queued() end
  end, { name = "fletch-combat-pause" })
  Vago.events.on("combat.ended", function()
    if M.active and M.paused == "combat" then queue_next() end
  end, { name = "fletch-combat-resume" })
  Vago.events.on("vitals.updated", function()
    if not M.active or Vago.state.combat.active then return end
    if M.paused == "mana" and mana_full() then queue_next()
    elseif M.paused == "posture" and position() == "stand" then queue_next() end
  end, { name = "fletch-vitals-resume" })
  Vago.events.on("session.disconnected", function() M.stop("disconnected") end,
    { name = "fletch-disconnect" })

  rune.trigger.regex("^Your efforts produced (\\d+) (.*) (sling stone|arrow|bolt|dart)", M.result,
    { name = "vago-fletch-success", group = "vago" })
  rune.trigger.regex("^You make (\\d+) (.*) (sling stones|arrows|bolts|darts), loaded with (\\w+)\\.$", M.result,
    { name = "vago-fletch-loaded-success", group = "vago" })
  rune.trigger.exact("You fail to produce anything worth shooting.", M.result,
    { name = "vago-fletch-failure", group = "vago" })
  rune.trigger.contains("You are not carrying a fletch.", function() M.fatal("no fletch toolkit") end,
    { name = "vago-fletch-no-tool", group = "vago" })
  rune.trigger.contains("You lack the proper tools.", function() M.fatal("toolkit is not equipped") end,
    { name = "vago-fletch-tool-not-equipped", group = "vago" })
  rune.trigger.contains("You discard your empty toolkit.", function() M.fatal("empty toolkit") end,
    { name = "vago-fletch-empty-tool", group = "vago" })
  rune.trigger.contains("You will need a higher level toolkit", function() M.fatal("toolkit level is too low") end,
    { name = "vago-fletch-tool-level", group = "vago" })
  rune.trigger.regex("^You do not know how to make .+ (arrows|bolts|sling stones|darts)\\.$",
    function() M.fatal("unknown ammunition recipe") end,
    { name = "vago-fletch-unknown-recipe", group = "vago" })
end

return M
