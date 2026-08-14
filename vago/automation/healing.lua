local util = require("vago.core.util")
local M = { threshold_cache = {}, last_low_mana_warning = 0 }

M._now = function() return os.time() end
M._random = function() return math.random() end

local function excluded(config, name)
  for excluded_name, value in pairs(config.healing.exclusions or {}) do
    if value and util.lower(excluded_name) == util.lower(name) then return true end
  end
  return false
end

local function valid(member, config)
  if not member or member.maxhp <= 0 or member.class_key == "necromancer" or excluded(config, member.name) then return false end
  local position = util.lower(member.position)
  return position ~= "sleep" and position ~= "sleeping" and position ~= "rest" and
    position ~= "resting" and position ~= "dead"
end

function M.threshold(state, config)
  local level = tonumber(state.character and state.character.level) or 0
  if level ~= 51 and level ~= 125 then return tonumber(config.healing.threshold) or 0.85 end
  local key = table.concat({ state.character.name or "", tostring(level), tostring(config.healing.jitter or 0.05) }, "|")
  if not M.threshold_cache[key] then
    local base = level == 125 and 0.875 or 0.725
    M.threshold_cache[key] = math.floor((base + M._random() * (config.healing.jitter or 0.05)) * 1000 + 0.5) / 1000
  end
  return M.threshold_cache[key]
end

function M.select_target(state, config, threshold)
  threshold = threshold or config.healing.threshold or 0.85
  if config.healing.target and config.healing.target ~= "lowest" then
    local member = state.group.by_name[util.lower(config.healing.target)]
    if valid(member, config) and member.hp_percent < threshold then return member end
    return nil
  end
  local best
  for _, member in ipairs(state.group.members) do
    if valid(member, config) and member.hp_percent < threshold and
      (not best or member.hp_percent < best.hp_percent) then best = member end
  end
  return best
end

local function cost(config, kind)
  return tonumber(config.modifiers and config.modifiers[kind .. "_cost"]) or 1
end

function M.minimum_mana(state, config)
  if state.character.level == 125 then
    return 2500 * cost(config, "divine") + 500 * cost(config, "arcane")
  end
  return 300
end

local function spell_lag(config, base)
  return (base or 5) * (tonumber(config.modifiers and config.modifiers.spell_lag) or 1)
end

local function plan(steps, priority, lag, target)
  return { steps = steps, key = "combat:heal", priority = priority, expected_lag = lag,
    kind = "heal", target = target }
end

local function one(command, lag, priority, target)
  return plan({ { command = command, expected_lag = lag, retry_on_failure = true, max_retries = 1 } },
    priority, lag, target)
end

local function augmented(level, command, lag, priority, target)
  return plan({
    { command = "augment " .. level, expected_lag = 0.25 },
    { command = command, expected_lag = lag, retry_on_failure = true, max_retries = 1,
      on_failure = function()
        Vago.actions.submit({ command = "augment off", key = "combat:augment-cleanup",
          priority = 119, expected_lag = 0.25, allow_suppressed = true })
      end },
    { command = "augment off", expected_lag = 0.25, allow_suppressed = true },
  }, priority, lag, target)
end

local function warn_low_mana(mana, required)
  if M._now() - M.last_low_mana_warning < 300 then return end
  M.last_low_mana_warning = M._now()
  if rune and rune.echo then
    rune.echo(rune.style.red("AutoHeal:") .. " low mana (" .. math.floor(mana) ..
      "); reserving " .. math.floor(required) .. " mana")
  end
end

function M.next_action(state, config)
  if not config.automation.autoheal then return nil end
  if config.healing.classes and not config.healing.classes[state.character.class_key] then return nil end

  local threshold = M.threshold(state, config)
  local target = M.select_target(state, config, threshold)
  local shadowed = state.character.shadowed or state.room.zone == "{ LORD } Ctibor  Netherworld"
  local mana, required = tonumber(state.vitals.mana) or 0, M.minimum_mana(state, config)
  local lag = spell_lag(config, 5)

  -- Priests switch to group heals before choosing an individual target.
  if state.character.class_key == "priest" and mana > required then
    if state.character.level == 125 and not shadowed and state.group.injured > 2 then
      if state.group.critical > 2 then
        return augmented(2, "preach comfort", lag, 118, "group")
      end
      return one("preach comfort", spell_lag(config, 7), 112, "group")
    elseif (state.character.level == 51 or shadowed) and state.group.critical > 2 then
      return one("preach divinity", spell_lag(config, 7), 118, "group")
    end
  end

  if not target then return nil end
  if mana <= required then warn_low_mana(mana, required); return nil end

  local configured = util.lower(config.healing.spell)
  if configured ~= "" and configured ~= "auto" then
    return one("cast '" .. configured .. "' " .. target.name, lag,
      target.hp_percent < config.healing.critical and 110 or 90, target.name)
  end

  if state.character.level == 125 and not shadowed then
    local command = "cast comfort " .. target.name
    if target.hp_percent < threshold * 0.5 and mana > required * 2 then
      return augmented(3, command, lag, 120, target.name)
    elseif target.hp_percent < threshold * 0.75 and mana > required * 2 then
      return augmented(2, command, lag, 115, target.name)
    end
    return one(command, lag, target.hp_percent < config.healing.critical and 110 or 90, target.name)
  elseif state.character.level == 51 or shadowed then
    return one("cast divinity " .. target.name, lag,
      target.hp_percent < config.healing.critical and 110 or 90, target.name)
  end
  return one("cast 'cure light' " .. target.name, lag,
    target.hp_percent < config.healing.critical and 110 or 90, target.name)
end

return M
