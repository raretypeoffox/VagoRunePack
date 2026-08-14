local util = require("vago.core.util")
local junk = require("vago.data.junk")
local allegiance = require("vago.data.allegiance")

local M = { planned = {}, blocked_alleg = {}, manual_snapshot = false, warnings = {} }
M._now = function() return os.time() end

local function canonical(name)
  local value = util.trim(name):lower()
  local direct = value
  value = value:gsub("^%(%s*%d+%s*%)%s*", "")
    :gsub("^%[[^%]]+%]%s*", "")
    :gsub("^%([^%)]*%)%s*", "")
    :gsub("^%d+%s+", "")
    :gsub("^(an? |the )", "")
  return value, direct
end

function M.classify(name)
  local clean, direct = canonical(name)
  -- Allegiance always wins, even if a future junk update accidentally adds the
  -- same display name.
  if allegiance.names[direct] or allegiance.names[clean] or allegiance.keywords[direct] or allegiance.keywords[clean] then
    local classified = allegiance.names[direct] and direct or clean
    return "allegiance", allegiance.keyword(classified)
  end
  local keyword = junk[direct] or junk[clean]
  if keyword then return "junk", keyword end
  return "unknown"
end

local function token(item)
  return item.id and ("id:" .. item.id) or
    ("name:" .. canonical(item.name) .. ":" .. tostring(item.ordinal or 0))
end

local function cleanup_allowed()
  local state = Vago.state
  if not state.session.connected or state.combat.active or (state.recovery and state.recovery.active) then return false end
  if (state.vitals.maxhp > 0 and state.vitals.hp <= 0) then return false end
  local position = util.lower(state.vitals.position)
  return position ~= "dead" and position ~= "sleep" and position ~= "sleeping" and
    position ~= "rest" and position ~= "resting" and position ~= "incapacitated" and
    position ~= "mortally wounded" and position ~= "stunned"
end

local function warn(key, message)
  local now = M._now()
  if (M.warnings[key] or 0) + (tonumber(Vago.config.loot.warning_cooldown) or 60) > now then return end
  M.warnings[key] = now
  rune.echo(rune.style.red("Loot warning:") .. " " .. message)
end

local function forget(item)
  local prefix = token(item)
  for key in pairs(M.planned) do if key:sub(1, #prefix) == prefix then M.planned[key] = nil end end
end

local function queue_item(item, explicit)
  if not Vago.config.loot.enabled then return 0 end
  local kind, keyword = M.classify(item.name)
  if kind == "unknown" then return 0 end
  if kind == "allegiance" and not (explicit or Vago.config.loot.autoalleg) then return 0 end
  if kind == "junk" and not (explicit or Vago.config.loot.autojunk) then return 0 end
  local item_token = token(item)
  if kind == "allegiance" and M.blocked_alleg[item_token] then return 0 end
  local count, queued = math.max(1, tonumber(item.quantity) or 1), 0
  for copy = 1, count do
    local key = item_token .. ":" .. tostring(copy)
    if not M.planned[key] then
      local planned_key = key
      local command
      if kind == "allegiance" then
        command = "put '" .. keyword .. "' " .. util.trim(Vago.config.loot.alleg_bag)
      else
        command = "drop '" .. keyword .. "'"
      end
      if kind ~= "allegiance" or util.trim(Vago.config.loot.alleg_bag) ~= "" then
        local accepted = Vago.actions.submit({
          command = command,
          key = "loot:" .. planned_key,
          priority = (explicit and 30 or 10) + (kind == "allegiance" and 1 or 0),
          no_lag = true,
          pace = tonumber(Vago.config.loot.pace) or 0.1,
          expected_lag = 0,
          allow_suppressed = true,
          guard = cleanup_allowed,
          kind = "loot-" .. kind,
          loot_token = item_token,
          loot_name = item.name,
          on_success = function() M.planned[planned_key] = nil end,
          on_failure = function(_, reason)
            if kind == "allegiance" then
              M.blocked_alleg[item_token] = reason or true
              warn("bag:" .. item_token, "could not put " .. item.name .. " in bag '" ..
                tostring(Vago.config.loot.alleg_bag) .. "'; the item will not be dropped.")
            else
              M.planned[planned_key] = nil
            end
          end,
        })
        if accepted then M.planned[planned_key], queued = true, queued + 1 end
      else
        M.blocked_alleg[item_token] = "missing bag name"
        warn("bag-name", "allegiance bag name is empty; allegiance items are being retained.")
      end
    end
  end
  return queued
end

function M.process(inventory, kind, item)
  local explicit = M.manual_snapshot and kind == "snapshot"
  if explicit then M.manual_snapshot = false end
  if kind == "snapshot" then
    for _, wanted in ipairs({ "allegiance", "junk" }) do
      for _, current in ipairs(inventory.items or {}) do
        if M.classify(current.name) == wanted then queue_item(current, explicit) end
      end
    end
  elseif kind == "added" and item then
    queue_item(item, false)
  elseif kind == "removed" and item then
    forget(item)
    M.blocked_alleg[token(item)] = nil
  end
  return true
end

function M.request()
  M.manual_snapshot = true
  local ok = rune.gmcp.send("Char.Items.Inv")
  if not ok then M.manual_snapshot = false end
  return ok == true
end

function M.bag_failure(reason)
  local action = Vago.actions.inflight
  if not action or action.kind ~= "loot-allegiance" then return false end
  local token_value = action.loot_token
  Vago.actions.cancel(function(queued) return queued.loot_token == token_value end)
  M.blocked_alleg[token_value] = reason or true
  return Vago.actions.fail(reason or "bag unavailable", false)
end

function M.reset()
  M.planned, M.blocked_alleg, M.manual_snapshot, M.warnings = {}, {}, false, {}
end

function M.setup()
  Vago.events.on("inventory.changed", M.process, { name = "loot-inventory", priority = 10 })
  Vago.events.on("session.disconnected", M.reset, { name = "loot-disconnect" })
  Vago.events.on("combat.ended", function() Vago.actions.pump() end, { name = "loot-resume-combat" })
  Vago.events.on("vitals.updated", function() Vago.actions.pump() end, { name = "loot-resume-vitals" })
end

return M
