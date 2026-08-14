local util = require("vago.core.util")
local M = {}

local function start()
  Vago.automation.combat.text_start("")
end

local function finish()
  -- Artemis treats these lines as authoritative even if Char.Status still has
  -- a stale opponent. Text should win here because it arrives first.
  Vago.automation.combat.text_end(true)
end

function M.setup()
  rune.trigger.regex("^You (attack|murder) (.+)[.!]$", function(matches)
    Vago.automation.combat.text_start(matches[2])
  end, { name = "vago-combat-start", group = "vago" })
  rune.trigger.exact("You are no longer fighting.", finish,
    { name = "vago-combat-end", group = "vago" })

  for index, condition in ipairs({
    "is in excellent condition.",
    "has a few scratches.",
    "has some small wounds and bruises.",
    "has quite a few wounds.",
    "has some big nasty wounds and scratches.",
    "looks pretty hurt.",
    "is in awful condition.",
  }) do
    rune.trigger.contains(condition, start,
      { name = "vago-combat-condition-" .. index, group = "vago" })
  end
  rune.trigger.starts("Screaming a battle-cry, you enter the fray!", start,
    { name = "vago-combat-battle-cry", group = "vago" })
  rune.trigger.starts("You start fighting", start,
    { name = "vago-combat-start-fighting", group = "vago" })
  rune.trigger.starts("Your attack", function(_, ctx)
    local line = ctx and ctx.line and ctx.line:clean() or ""
    if line:find("Your attack flow is enhanced for identical cutting weapons of weight", 1, true) then return end
    start()
  end, { name = "vago-combat-your-attack", group = "vago" })
  rune.trigger.regex("^(.+)'s (.+) strikes?", function(matches)
    local attacker = util.lower(matches[1])
    -- In Artemis this trigger is nested beneath the Solitude condition. It is
    -- not a general follower start: without Solitude we may have no personal
    -- opponent, and an untargeted offensive cast produces "Cast ... on whom?".
    if Vago.state.affects.by_id.solitude and Vago.state.group.by_name[attacker] then start() end
  end, { name = "vago-combat-groupmate-strike", group = "vago" })

  for index, line in ipairs({
    "You have been KILLED!!",
    "You flee",
    "You sleep.",
    "You have been calmed by",
    "You form a magical vortex and step into it...",
    "Cast the spell on whom?",
    "You sense something large flying at you, and realize, with a thud, that it is the ground!",
    "You recall from combat!",
  }) do
    rune.trigger.starts(line, finish,
      { name = "vago-combat-finish-" .. index, group = "vago" })
  end
  rune.trigger.contains(" has fled", finish,
    { name = "vago-combat-finish-fled", group = "vago" })
  rune.trigger.regex("^(\\w+) bellows out a bloodcurdling roar!", finish,
    { name = "vago-combat-finish-roar", group = "vago" })
  rune.trigger.contains(" is DEAD!!", function()
    Vago.automation.spells.on_mob_death()
    Vago.events.emit("mob.died")
    finish()
  end,
    { name = "vago-combat-death", group = "vago" })
  rune.trigger.contains("STOMPERS", function()
    Vago.state.combat.stomper = true
    if Vago.state.combat.active then Vago.automation.combat.decide() end
  end, { name = "vago-stomper-warning", group = "vago" })
  -- AVATAR's direct-hit line is the authoritative aggro signal used by
  -- Artemis. Capture 3 is the struck groupmate; capture 1 identifies AOE
  -- attacks which the rescue policy ignores.
  rune.trigger.regex("^.*'s (.*) (strike|strikes) (\\w+)'?s? ?(\\w+)?", function(matches)
    Vago.automation.rescue.on_attack(matches[1], matches[3])
  end, { name = "vago-autorescue-attack", group = "vago" })
  rune.trigger.regex("^(.+)'s (.+) (strike|strikes) ([%w]+)'?s? ?([%w]+)?", function(matches)
    Vago.automation.rescue.on_attack(matches[2], matches[4], matches[1])
  end, { name = "vago-special-rescue-attack", group = "vago" })
  for index, condition in ipairs({
    "has some big nasty wounds and scratches.", "looks pretty hurt.", "is in awful condition.",
  }) do
    rune.trigger.contains(condition, Vago.automation.rescue.on_condition,
      { name = "vago-special-rescue-condition-" .. index, group = "vago" })
  end
  rune.trigger.regex("^(\\w+) rescues (\\w+)!$", function(matches)
    Vago.automation.rescue.on_rescued(matches[2])
  end, { name = "vago-autorescue-other-success", group = "vago" })
  rune.trigger.regex("^You successfully rescue (\\w+) from .*!$", function(matches)
    Vago.automation.rescue.on_rescued(matches[1])
  end, { name = "vago-autorescue-self-success", group = "vago" })
  rune.trigger.regex("^(.+)'s (\\w+) chakra pulses with energy\\.$", function(matches)
    Vago.automation.physical.record_chakra(matches[1], matches[2])
  end, { name = "vago-chakra-energy", group = "vago" })
  rune.trigger.regex("^(.+)'s (\\w+) chakra pulses with brilliant energy\\.$", function(matches)
    Vago.automation.physical.record_chakra(matches[1], matches[2])
  end, { name = "vago-chakra-brilliant", group = "vago" })
  rune.trigger.regex("^(\\w+) is killing (.+)$", function(matches)
    Vago.automation.autoattack.on_leader_kill(matches[1], matches[2])
  end, { name = "vago-autokill-leader-emote", group = "vago" })
end

return M
