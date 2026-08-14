local util = require("vago.core.util")
local M = { pending = {}, batch_scheduled = false, berserker_hits = {}, attackers = {} }

-- Artemis deliberately ignores area attacks: being caught in an area spell
-- does not mean that the groupmate has become the mob's tank.
local area_attacks = {
  ["blast of acid"] = true, ["blast of flame"] = true, ["blast of frost"] = true,
  ["blast of gas"] = true, ["blast of lightning"] = true, ["meteor swarm"] = true,
  ["acid rain"] = true, ["shard storm"] = true, ["cataclysm"] = true,
  ["vampire touch"] = true, ["flash"] = true, ["field of death"] = true,
  ["earthbind"] = true, ["smash"] = true, ["freeze"] = true,
  ["disintegrate"] = true,
}

M._now = function() return os.time() end
M._timer_after = function(seconds, callback, opts)
  return rune.timer.after(seconds, callback, opts)
end

local function class_allowed(state, config)
  return not config.rescue.classes or config.rescue.classes[state.character.class_key] == true
end

local function self_is_safe(state, config)
  return state.vitals.maxhp <= 0 or state.self_hp_percent() >= (config.rescue.min_self_hp or 0.20)
end

local function action_for(member, config, source)
  local key = util.lower(member.name)
  -- Artemis sorts its rescue stack by current raw HP, lowest first. Every
  -- resulting priority remains above ordinary combat and healing actions.
  local priority = 1000 + (1 / (math.max(tonumber(member.hp) or 0, 0) + 1))
  return {
    command = "rescue " .. member.name,
    key = "combat:rescue:" .. key,
    cooldown_key = "rescue:" .. key,
    cooldown = config.rescue.cooldown or 2,
    priority = priority,
    expected_lag = 2,
    target = member.name,
    source = source,
  }
end

local function process_pending()
  M.batch_scheduled = false
  local members = {}
  for key, member in pairs(M.pending) do
    members[#members + 1] = member
    M.pending[key] = nil
  end
  table.sort(members, function(a, b)
    if a.hp == b.hp then return util.lower(a.name) < util.lower(b.name) end
    return a.hp < b.hp
  end)
  for _, member in ipairs(members) do
    Vago.actions.submit(action_for(member, Vago.config, "attack"))
  end
end

local function berserker_ready(member)
  if member.class_key ~= "berserker" then return true end
  local key, now = util.lower(member.name), M._now()
  local tracking = M.berserker_hits[key] or { rounds = 0, last_round = nil }
  -- Multiple mobs can hit in one round. Artemis counts at most one round
  -- every two seconds, and waits for the third round before rescuing a Bzk.
  if tracking.last_round and now - tracking.last_round < 2 then return false end
  tracking.rounds, tracking.last_round = tracking.rounds + 1, now
  M.berserker_hits[key] = tracking
  return tracking.rounds >= 3
end

function M.on_attack(attack, target, state, config)
  local attacker
  if type(state) == "string" then attacker, state, config = state, config, nil end
  state, config = state or Vago.state, config or Vago.config
  attack, target = util.lower(attack), util.lower(target)
  attacker = util.lower(attacker or "")
  if attacker ~= "" and target ~= "" then
    M.attackers[attacker] = { target = target, seen_at = M._now() }
  end
  if area_attacks[attack] or target == "" then return false, "area-or-empty" end
  if not config.automation.autorescue then return false, "disabled" end
  if not class_allowed(state, config) then return false, "class" end
  if not self_is_safe(state, config) then return false, "self-hp" end
  if config.rescue.list[target] ~= true then return false, "not-listed" end
  local member = state.group.by_name[target]
  if not member then return false, "not-grouped" end
  if not berserker_ready(member) then return false, "berserker-rounds" end

  M.pending[target] = member
  if not M.batch_scheduled then
    M.batch_scheduled = true
    M._timer_after(0.5, process_pending, { name = "vago-rescue-batch", group = "vago" })
  end
  return true
end

local function recent_attackers(target)
  local count, selected, now = 0, nil, M._now()
  for attacker, observation in pairs(M.attackers) do
    if now - observation.seen_at > 10 then M.attackers[attacker] = nil
    elseif observation.target == target then count, selected = count + 1, attacker end
  end
  return count, selected
end

local function unique_room_opponent(opponent)
  local count = 0
  for _, player in ipairs(Vago.state.room.players or {}) do
    if tonumber(player.name) and util.lower(player.fullname):find(opponent, 1, true) then count = count + 1 end
  end
  return count == 1
end

function M.on_condition()
  local state, config = Vago.state, Vago.config
  local class = state.character.class_key
  if not config.automation.autorescue or (class ~= "paladin" and class ~= "fury") or
      tonumber(state.character.level) > 51 or not state.can_automate() or state.vitals.lag > 2 then return false end
  local opponent = util.lower(state.character.opponent)
  if opponent == "" or not unique_room_opponent(opponent) then return false end
  local observation = M.attackers[opponent]
  if not observation then return false end
  local target = observation.target
  local count = recent_attackers(target)
  if count ~= 1 or target == util.lower(state.character.name) then return false end
  local self_count = recent_attackers(util.lower(state.character.name))
  if self_count > 0 then return false end
  local member = state.group.by_name[target]
  if not member or member.class_key == "paladin" or member.class_key == "fury" then return false end
  local self_hp = state.self_hp_percent()
  if class == "paladin" then
    if self_hp <= 0.50 or not state.affects.by_id.sanctuary or
        not (state.affects.by_id.joined_boon or state.affects.by_id.shared_boon) or
        not (state.group.injured > 1 or state.group.critical > 0) or member.hp_percent >= 1 then return false end
  else
    if not state.affects.by_id.wildmind or
        (state.affects.by_id.sanctuary and self_hp < 0.50) or
        (not state.affects.by_id.sanctuary and self_hp < 0.75) or
        (member.class_key == "berserker" and member.hp_percent < 0.95) then return false end
  end
  return Vago.actions.submit(action_for(member, config, "special-" .. class))
end

function M.on_rescued(target, state, config)
  state, config = state or Vago.state, config or Vago.config
  local key = util.lower(target)
  M.pending[key] = nil
  if Vago and Vago.actions then
    Vago.actions.cancel(function(action)
      return action.key == "combat:rescue:" .. key
    end)
  end
  if config.rescue.monitor_enabled and key == util.lower(state.vitals.monitor) then
    config.set("rescue.monitor_enabled", false)
    if rune and rune.echo then
      rune.echo(rune.style.cyan("AutoRescue:") .. " monitor rescue " .. rune.style.red("OFF") ..
        " - " .. state.vitals.monitor .. " was rescued")
    end
  end
end

function M.reset_combat()
  M.pending, M.berserker_hits, M.attackers, M.batch_scheduled = {}, {}, {}, false
end

function M.select_monitor_target(state, config)
  if not config.rescue.monitor_enabled or state.vitals.monitor == "" or state.vitals.monitor_maxhp <= 0 then return nil end
  if state.vitals.monitor_hp / state.vitals.monitor_maxhp >= config.rescue.monitor_threshold then return nil end
  return state.group.by_name[util.lower(state.vitals.monitor)]
end

-- Generic combat decisions are only for the explicit ar mon exception.
-- Normal autorescue is driven by attack text through on_attack().
function M.select_target(state, config)
  return M.select_monitor_target(state, config)
end

function M.next_action(state, config)
  if not config.automation.autorescue or not class_allowed(state, config) or not self_is_safe(state, config) then return nil end
  local target = M.select_monitor_target(state, config)
  if not target then return nil end
  return action_for(target, config, "monitor")
end

return M
