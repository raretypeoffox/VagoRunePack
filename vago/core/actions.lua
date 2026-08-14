local util = require("vago.core.util")
local M = { queue = {}, keyed = {}, cooldowns = {}, sequences = {}, blocks = {}, inflight = nil, serial = 0 }

M._now = function() return os.time() end
M._send = function(command) return rune.send_raw(command) end
M._timer_after = function(seconds, callback, opts)
  if rune and rune.timer and rune.timer.after then return rune.timer.after(seconds, callback, opts) end
end

local function events() return rawget(_G, "Vago") and Vago.events end
local function state() return rawget(_G, "Vago") and Vago.state end

local function emit(name, ...) local bus = events(); if bus then bus.emit(name, ...) end end

local function clear_wake()
  if rune and rune.timer and rune.timer.cancel then pcall(rune.timer.cancel, "vago-action-wake") end
end

local function schedule_lag_wake(lag)
  if not (rune and rune.gmcp and rune.gmcp.send) then return end
  clear_wake()
  M._timer_after(math.max(tonumber(lag) or 0, 0.05), function()
    rune.gmcp.send("Char.Vitals")
  end, { name = "vago-action-wake", group = "vago" })
end

local function remove_key(action)
  if action and action.key and M.keyed[action.key] == action then M.keyed[action.key] = nil end
end

local function sort_queue()
  table.sort(M.queue, function(a, b)
    if a.priority == b.priority then return a.serial < b.serial end
    return a.priority > b.priority
  end)
end

local function eligible(action)
  local now = M._now()
  if action.not_before and action.not_before > now then return false end
  if action.cooldown_key and (M.cooldowns[action.cooldown_key] or 0) > now then return false end
  if action.guard then
    local ok, allowed = pcall(action.guard, state(), action)
    if not ok or not allowed then return false end
  end
  return true
end

local function clean_command(command)
  return util.lower(command):gsub("'", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
end

local function spell_body(command)
  local cleaned = clean_command(command)
  for _, verb in ipairs({ "cast", "preach", "quickcast", "shadowcast" }) do
    local prefix = verb .. " "
    if cleaned:sub(1, #prefix) == prefix then return cleaned:sub(#prefix + 1) end
  end
end

function M.is_spell_command(command)
  command = clean_command(command)
  return command:match("^cast ") or command:match("^preach ") or
    command:match("^quickcast ") or command:match("^shadowcast ")
end

function M.block_reason(command)
  if not command then return nil end
  local current_state = state()
  if current_state and current_state.room and current_state.room.spell_blocked and M.is_spell_command(command) then
    return "room-spell-block"
  end
  local cleaned = clean_command(command)
  local body = spell_body(command)
  for _, block in pairs(M.blocks) do
    if block.spell and body and (body == block.spell or body:sub(1, #block.spell + 1) == block.spell .. " ") then
      return block.reason
    elseif block.command and cleaned == block.command then return block.reason end
  end
end

function M.reset()
  M.queue, M.keyed, M.cooldowns, M.sequences, M.blocks, M.inflight, M.serial = {}, {}, {}, {}, {}, nil, 0
  clear_wake()
end

function M.submit(spec)
  if type(spec) == "string" then spec = { command = spec } end
  assert(type(spec) == "table" and type(spec.command) == "string", "action command is required")
  assert(not spec.command:find(";", 1, true), "automated actions must be submitted as sequential steps, not semicolon stacks")
  local blocked = M.block_reason(spec.command)
  if blocked then return false, blocked end
  if spec.key and M.keyed[spec.key] then return false, "duplicate" end
  local cooldown_key = spec.cooldown_key or spec.key
  if cooldown_key and (M.cooldowns[cooldown_key] or 0) > M._now() then return false, "cooldown" end
  M.serial = M.serial + 1
  local action = util.copy(spec)
  action.serial, action.priority = M.serial, tonumber(spec.priority) or 50
  action.expected_lag = tonumber(spec.expected_lag) or 1
  action.cooldown_key = cooldown_key
  if action.key then M.keyed[action.key] = action end
  M.queue[#M.queue + 1] = action
  sort_queue()
  emit("action.queued", action)
  M.pump()
  return true, action
end

function M.submit_sequence(steps, spec)
  assert(type(steps) == "table" and #steps > 0, "sequence steps are required")
  spec = util.copy(spec or {})
  local index = 1
  local base_key = spec.key or ("sequence:" .. tostring(M.serial + 1))
  if M.sequences[base_key] then return false, "duplicate" end
  M.sequences[base_key] = true
  local sequence_success, sequence_failure = spec.on_success, spec.on_failure
  spec.on_success, spec.on_failure, spec.steps = nil, nil, nil
  local function submit_next()
    if index > #steps then
      M.sequences[base_key] = nil
      if sequence_success then pcall(sequence_success) end
      emit("action.sequence_completed", base_key)
      return
    end
    local step = steps[index]
    index = index + 1
    local action = util.copy(spec)
    if type(step) == "table" then
      for key, value in pairs(step) do action[key] = value end
    else action.command = step end
    local step_success, step_failure = action.on_success, action.on_failure
    action.expected_lag = action.expected_lag or spec.expected_lag
    action.key = base_key .. ":" .. tostring(index - 1)
    action.sequence = true
    action.sequence_key = base_key
    action.on_success = function(sent)
      if step_success then pcall(step_success, sent) end
      submit_next()
    end
    action.on_failure = function(sent, reason)
      if step_failure then pcall(step_failure, sent, reason) end
      if sequence_failure then pcall(sequence_failure, sent, reason) end
      M.sequences[base_key] = nil
      emit("action.sequence_failed", base_key, reason)
    end
    action.cooldown_key = nil
    local accepted, reason = M.submit(action)
    if not accepted then
      M.sequences[base_key] = nil
      emit("action.sequence_failed", base_key, reason)
    end
  end
  submit_next()
  return M.sequences[base_key] == true
end

function M.cancel(key_or_predicate)
  local predicate = type(key_or_predicate) == "function" and key_or_predicate or function(action)
    return action.key == key_or_predicate or action.cooldown_key == key_or_predicate
  end
  local kept, count = {}, 0
  for _, action in ipairs(M.queue) do
    if predicate(action) then
      remove_key(action)
      if action.sequence_key then M.sequences[action.sequence_key] = nil end
      count = count + 1
    else kept[#kept + 1] = action end
  end
  M.queue = kept
  return count
end

function M.pump()
  if M.inflight then return false, "inflight" end
  local current_state = state()
  if not current_state or not current_state.session.connected then return false, "disconnected" end
  if (tonumber(current_state.vitals.lag) or 0) > 0 then schedule_lag_wake(current_state.vitals.lag); return false, "lag" end
  for index, action in ipairs(M.queue) do
    if eligible(action) then
      if not action.allow_suppressed and not current_state.can_automate() then return false, current_state.automation_block_reason() end
      table.remove(M.queue, index)
      M.inflight = action
      action.sent_at, action.observed_lag = M._now(), false
      if action.cooldown_key and action.cooldown then M.cooldowns[action.cooldown_key] = action.sent_at + action.cooldown end
      local ok, err = M._send(action.command)
      if ok == nil or ok == false then M.fail(err or "send failed", false); return false, err end
      emit("action.sent", action)
      if action.no_lag then
        -- Explicit no-lag commands still own the one in-flight slot, but
        -- release it at a controlled pace without waiting for Char.Vitals lag.
        M._timer_after(math.max(tonumber(action.pace) or 0.1, 0.05), function()
          if M.inflight == action then M.complete("paced") end
        end, { name = "vago-action-paced", group = "vago" })
      else
        M._timer_after(math.max(action.expected_lag, 0.25) + 0.5, function()
          if M.inflight == action then M.complete("timeout") end
        end, { name = "vago-action-timeout", group = "vago" })
      end
      return true, action
    end
  end
  return false, "empty"
end

function M.complete(reason)
  local action = M.inflight
  if not action then return false end
  if action.verify then
    local ok, verified = pcall(action.verify, state(), action)
    if not ok or not verified then return M.fail(ok and "verification failed" or verified, action.retry_on_failure) end
  end
  M.inflight = nil
  remove_key(action)
  emit("action.completed", action, reason)
  if action.on_success then pcall(action.on_success, action) end
  M.pump()
  return true
end

function M.fail(reason, retry)
  local action = M.inflight
  if not action then return false end
  M.inflight = nil
  remove_key(action)
  action.failure = reason
  emit("action.failed", action, reason)
  if retry and (action.retries or 0) < (action.max_retries or 1) then
    if action.cooldown_key then M.cooldowns[action.cooldown_key] = nil end
    action.retries = (action.retries or 0) + 1
    action.key = action.key and (action.key .. ":retry" .. action.retries) or nil
    M.submit(action)
  elseif action.on_failure then pcall(action.on_failure, action, reason) end
  M.pump()
  return true
end

function M.on_lag(lag)
  lag = tonumber(lag) or 0
  if M.inflight and lag > 0 then M.inflight.observed_lag = true end
  if lag == 0 then clear_wake(); if M.inflight and M.inflight.observed_lag then M.complete("lag") else M.pump() end
  else schedule_lag_wake(lag) end
end

function M.block_current(seconds, reason)
  local action = M.inflight
  if action and action.cooldown_key then M.cooldowns[action.cooldown_key] = M._now() + (seconds or 60) end
  return M.fail(reason or "blocked", false)
end

function M.block_current_scope(scope, reason)
  local action = M.inflight
  if not action then return false end
  local command = clean_command(action.command)
  M.blocks[(scope or "session") .. ":" .. command] = {
    command = command, scope = scope or "session", reason = reason or "blocked",
  }
  return M.fail(reason or "blocked", false)
end

function M.block_spell(scope, spell, reason)
  local normalized = clean_command(spell or "")
  if normalized == "" then return M.block_current_scope(scope, reason) end
  M.blocks[(scope or "session") .. ":spell:" .. normalized] = {
    spell = normalized, scope = scope or "session", reason = reason or "blocked",
  }
  return M.fail(reason or "blocked", false)
end

function M.clear_blocks(scope)
  for key, block in pairs(M.blocks) do
    if not scope or block.scope == scope then M.blocks[key] = nil end
  end
end

function M.status() return { queued = #M.queue, inflight = M.inflight, cooldowns = util.copy(M.cooldowns) } end

return M
