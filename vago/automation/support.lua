local util = require("vago.core.util")
local M = { gurney = {}, salvation = nil, salvation_participants = 0 }

local salvation_excluded = {
  berserker = true, assassin = true, black_circle_initiate = true, shadowfist = true,
}
local soul_classes = {
  cleric = true, paladin = true, monk = true, priest = true, druid = true, vizier = true,
}
local curse_classes = { sorcerer = true, cleric = true, druid = true, vizier = true }
local poison_classes = { cleric = true, priest = true, druid = true, paladin = true, vizier = true }

local function member(name)
  return Vago.state.group.by_name[util.lower(name)] ~= nil
end

local function ready()
  local state = Vago.state
  return state.session.connected and not state.room.safe and not state.recovery.active and
    state.vitals.lag == 0 and util.lower(state.vitals.position) == "stand"
end

local function submit(command, key, priority)
  if not ready() then return false end
  return Vago.actions.submit({
    command = command, key = "support:" .. key, kind = "support",
    priority = priority or 90, expected_lag = 2, cooldown = 5,
  })
end

function M.group_death(name)
  name = util.name(name)
  if not Vago.config.support.auto_gurney or not member(name) or
      util.lower(name) == util.lower(Vago.state.character.name) then return false end
  local class = Vago.state.character.class_key
  if Vago.state.character.level < 125 or class == "sorcerer" or class == "berserker" or
      class == "shadowfist" then return false end
  M.gurney[util.lower(name)] = name
  return true
end

function M.group_shift(name)
  local key = util.lower(name)
  local target = M.gurney[key]
  if not target or not member(target) then return false end
  local accepted = submit("cast gurney " .. target, "gurney:" .. key, 95)
  if accepted then M.gurney[key] = nil; return true end
  rune.timer.after(1, function()
    if M.gurney[key] and member(target) and submit("cast gurney " .. target, "gurney:" .. key, 95) then
      M.gurney[key] = nil
    end
  end, { name = "vago-support-gurney-retry-" .. key, group = "vago" })
  return true
end

function M.salvation_start(target, room)
  if not Vago.config.support.salvation or salvation_excluded[Vago.state.character.class_key] or
      util.lower(room) ~= util.lower(Vago.state.room.name) or not member(target) or not ready() then return false end
  M.salvation, M.salvation_participants = util.name(target), 1
  local delay = math.floor(math.random() * 100) / 100
  rune.timer.after(delay, function()
    if M.salvation and M.salvation_participants < 5 and ready() then
      submit("cast salvation " .. M.salvation, "salvation:" .. util.lower(M.salvation), 90)
    end
    M.salvation = nil
  end, { name = "vago-support-salvation", group = "vago" })
  return true
end

function M.salvation_participant()
  if M.salvation then M.salvation_participants = M.salvation_participants + 1 end
end

function M.soul_cleanse(caster, target)
  if not Vago.config.support.soul_cleanse or not soul_classes[Vago.state.character.class_key] or
      util.lower(caster) == util.lower(Vago.state.character.name) or not member(target) then return false end
  return submit("cast 'soul cleanse' " .. util.name(target), "soul-cleanse:" .. util.lower(target))
end

function M.threnody(caster, corpse, room)
  local class = Vago.state.character.class_key
  if not Vago.config.support.threnody or class == "berserker" or class == "vizier" or
      util.lower(Vago.state.group.leader) == util.lower(Vago.state.character.name) or
      util.lower(room) ~= util.lower(Vago.state.room.name) or not member(caster) or
      Vago.state.vitals.mana <= 150 then return false end
  return submit("cast thren " .. util.name(corpse), "threnody:" .. util.lower(corpse))
end

function M.remove_curse(target)
  if not Vago.config.support.remove_curse or not curse_classes[Vago.state.character.class_key] or
      not member(target) then return false end
  return submit("cast 'remove curse' " .. util.name(target), "remove-curse:" .. util.lower(target), 100)
end

function M.cure_poison(target)
  if not Vago.config.support.poison or not poison_classes[Vago.state.character.class_key] or
      not member(target) then return false end
  return submit("cast 'cure poison' " .. util.name(target), "cure-poison:" .. util.lower(target), 100)
end

function M.trace(action)
  if Vago.config.support.trace_actions and action then
    rune.echo(rune.style.gray("[Vago trace] ") .. action.command)
  end
end

function M.setup()
  Vago.events.on("action.sent", M.trace, { name = "support-action-trace" })
  Vago.events.on("session.disconnected", function()
    M.gurney, M.salvation, M.salvation_participants = {}, nil, 0
  end, { name = "support-disconnect" })
  rune.trigger.regex("^\\[DEATH INFO\\]: (\\w+) killed by .+ in .+ \\(\\d+\\)\\.$", function(matches)
    M.group_death(matches[1])
  end, { name = "vago-support-group-death", group = "vago" })
  rune.trigger.regex("^\\[LORD INFO\\]: (\\w+) has just shifted to .+!$", function(matches)
    M.group_shift(matches[1])
  end, { name = "vago-support-gurney-shift", group = "vago" })
  rune.trigger.regex("^\\[LORD INFO\\]: \\w+ starts a Salvation rite for (\\w+) in (.+)\\.$", function(matches)
    M.salvation_start(matches[1], matches[2])
  end, { name = "vago-support-salvation-start", group = "vago" })
  rune.trigger.contains("utters the words, 'salvation'.", M.salvation_participant,
    { name = "vago-support-salvation-count", group = "vago" })
  rune.trigger.regex("^(\\w+) begins the chant to cleanse (\\w+)'s soul\\.\\.\\.$", function(matches)
    M.soul_cleanse(matches[1], matches[2])
  end, { name = "vago-support-soul-cleanse", group = "vago" })
  rune.trigger.regex("^\\[LORD INFO\\]: (\\w+) initiates a Threnody dirge for corpse of (\\w+) in (.+)\\.$",
    function(matches) M.threnody(matches[1], matches[2], matches[3]) end,
    { name = "vago-support-threnody", group = "vago" })
end

return M
