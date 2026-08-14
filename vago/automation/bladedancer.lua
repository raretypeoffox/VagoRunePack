local util = require("vago.core.util")
local data = require("vago.data.bladedancer")
local M = { next_dance = nil, next_threshold = nil }

local function options(config)
  local class = type(config.class) == "table" and config.class or {}
  return type(class.bladedancer) == "table" and class.bladedancer or class
end

local function active(state, key)
  local dance = data.dances[key]
  return dance and state.affects.by_id[dance.id]
end

local function exhausted(state, key)
  local dance = data.dances[key]
  return dance and state.affects.by_id[dance.exhaust]
end

local function dancing(state)
  for key in pairs(data.dances) do if active(state, key) then return true end end
  return false
end

local function threshold(stage, index)
  return type(stage.threshold) == "table" and stage.threshold[index] or stage.threshold
end

local function stage_ready(stage, state)
  if exhausted(state, stage.next) then return false end
  for index, key in ipairs(stage.from) do
    local timer = tonumber(active(state, key))
    if timer and timer <= (tonumber(threshold(stage, index)) or 0) then return true end
  end
  return false
end

local function trance_active(state)
  return state.affects.by_id.bladetrance ~= nil and state.affects.by_id.bladetrance ~= false
end

local function dance_action(key, trance, state, opts)
  local dance = data.dances[key]
  if not dance or exhausted(state, key) then return nil end
  local steps = { "stance " .. dance.command }
  if trance then
    local mana_percent = util.percent(state.vitals.mana, state.vitals.maxmana)
    if mana_percent > (tonumber(opts.trance_mana_percent) or 0.50) then
      local depth = tonumber(state.vitals.trance_depth) or 0
      local target = state.vitals.mana > (tonumber(opts.deepen_twice_mana) or 10000) and 3 or
        (state.vitals.mana > (tonumber(opts.deepen_once_mana) or 5000) and 2 or 1)
      if not trance_active(state) then steps[#steps + 1] = "bladetrance enter"; depth = 1 end
      for _ = depth + 1, target do steps[#steps + 1] = "bladetrance deepen" end
    end
  elseif trance_active(state) then
    steps[#steps + 1] = "bladetrance break"
  end
  local spec = { key = "combat:bladedancer:dance", kind = "combat", priority = 72,
    expected_lag = 1, cooldown = 5 }
  if #steps == 1 then spec.command = steps[1] else spec.steps = steps end
  return spec
end

local function selected_pattern(state, config)
  local selected = util.lower(options(config).pattern)
  if selected == "" then selected = state.character.level == 125 and "default" or "hero" end
  if data.patterns[selected] then return data.patterns[selected], selected end
  local fallback = state.character.level == 125 and "default" or "hero"
  return data.patterns[fallback], fallback
end

function M.next_action(state, config)
  if state.character.class_key ~= "bladedancer" or not state.combat.active or
      not config.automation.autostance or state.character.level < 51 or state.vitals.lag > 0 then return nil end
  local opponent = util.percent(state.character.opponent_hp, state.character.opponent_maxhp)
  if state.character.opponent_maxhp > 0 and opponent < (tonumber(options(config).min_opponent_hp) or 0.30) then return nil end

  if M.next_dance then
    local threshold_value = tonumber(M.next_threshold) or 1
    local ready = not dancing(state)
    if not ready then
      for key in pairs(data.dances) do
        local timer = tonumber(active(state, key)); if timer and timer <= threshold_value then ready = true; break end
      end
    end
    if ready and not exhausted(state, M.next_dance) then
      local key = M.next_dance
      local action = dance_action(key, false, state, options(config))
      if action then action.on_success = function() M.next_dance, M.next_threshold = nil, nil end end
      return action
    end
    return nil
  end

  if state.character.level == 125 and trance_active(state) and
      state.vitals.mana < (tonumber(options(config).break_trance_mana) or 2000) then
    return { command = "bladetrance break", key = "combat:bladedancer:trance-break",
      kind = "combat", priority = 74, expected_lag = 1, cooldown = 10 }
  end

  if trance_active(state) and (tonumber(state.vitals.trance_depth) or 0) == 0 then
    return { command = "bladetrance", key = "combat:bladedancer:trance-check",
      kind = "combat", priority = 73, expected_lag = 1, cooldown = 30 }
  end

  local pattern = selected_pattern(state, config)
  for _, stage in ipairs(pattern) do
    if stage_ready(stage, state) then return dance_action(stage.next, stage.trance, state, options(config)) end
  end
  if not dancing(state) then
    for _, key in ipairs(pattern.restart) do
      if not exhausted(state, key) then return dance_action(key, false, state, options(config)) end
    end
  end
  return nil
end

function M.set_pattern(value)
  value = util.lower(value)
  if value == "" then return true, options(Vago.config).pattern or "" end
  if not data.patterns[value] then return false, "unknown-pattern" end
  Vago.config.set("class.bladedancer.pattern", value)
  if Vago.state.combat.active then Vago.automation.combat.decide() end
  return true, value
end

function M.set_next(value, timer)
  if Vago.state.character.class_key ~= "bladedancer" then return false, "not-bladedancer" end
  local key = data.aliases[util.lower(value)]
  timer = timer == nil and 1 or tonumber(timer)
  if not key then return false, "unknown-dance" end
  if not timer or timer < 0 or timer > 20 then return false, "invalid-timer" end
  M.next_dance, M.next_threshold = key, timer
  if Vago.state.combat.active then Vago.automation.combat.decide() end
  return true, data.dances[key].command
end

function M.status(state, config)
  state, config = state or Vago.state, config or Vago.config
  local pattern, pattern_name = selected_pattern(state, config)
  local current = "none"
  for key, dance in pairs(data.dances) do
    if active(state, key) then current = dance.command .. " (" .. tostring(active(state, key)) .. ")"; break end
  end
  local trance = trance_active(state) and ("depth " .. tostring(state.vitals.trance_depth or 0)) or "off"
  return { pattern = pattern_name, current = current, trance = trance, next = M.next_dance and data.dances[M.next_dance].command or "none",
    restart = pattern.restart }
end

function M.setup()
  local function depth(value)
    Vago.state.update("vitals", { trance_depth = math.max(tonumber(value) or 0, 0) }, "vitals.updated")
  end
  rune.trigger.starts("You sink into a bladetrance.", function() depth(1) end,
    { name = "vago-bld-trance-enter", group = "vago" })
  rune.trigger.starts("You sink deeper into a bladetrance.", function() depth((Vago.state.vitals.trance_depth or 0) + 1) end,
    { name = "vago-bld-trance-deepen", group = "vago" })
  rune.trigger.starts("The depth of your bladetrance lessens.", function() depth((Vago.state.vitals.trance_depth or 0) - 1) end,
    { name = "vago-bld-trance-lighten", group = "vago" })
  rune.trigger.starts("Thrown out of your bladetrance you are faced with a vacant reality.", function() depth(0) end,
    { name = "vago-bld-trance-break", group = "vago" })
  rune.trigger.regex("^Bladetrance depth: ([0-9]+)$", function(matches) depth(matches[1]) end,
    { name = "vago-bld-trance-depth", group = "vago" })
  Vago.events.on("affects.changed", function()
    if not Vago.state.affects.by_id.bladetrance and Vago.state.vitals.trance_depth ~= 0 then depth(0) end
  end, { name = "bld-trance-affect-reset" })
  Vago.events.on("session.disconnected", function() M.next_dance, M.next_threshold = nil, nil; depth(0) end,
    { name = "bld-disconnect" })
end

return M
