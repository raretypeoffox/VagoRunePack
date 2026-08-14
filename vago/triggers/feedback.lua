local M = {}

function M.setup()
  local function unavailable() Vago.actions.block_current(300, "unavailable") end
  rune.trigger.exact("You no longer feel stealthy.", function()
    Vago.automation.buffs.stealth_lost("sneak")
  end, { name = "vago-buff-sneak-lost", group = "vago" })
  rune.trigger.exact("You no longer move hidden.", function()
    Vago.automation.buffs.stealth_lost("move_hidden")
  end, { name = "vago-buff-move-hidden-lost", group = "vago" })
  rune.trigger.starts("Your spell fizzles", function() Vago.actions.fail("fizzle", true) end,
    { name = "vago-feedback-fizzle", group = "vago" })
  rune.trigger.starts("You do not have enough mana to cast", function() Vago.actions.block_current(10, "mana") end,
    { name = "vago-feedback-mana", group = "vago" })
  rune.trigger.starts("You are not trained in", unavailable,
    { name = "vago-feedback-untrained", group = "vago" })
  rune.trigger.exact("You lack the training to do that.", unavailable,
    { name = "vago-feedback-training", group = "vago" })
  rune.trigger.exact("You can't do that while sleeping.", function() Vago.actions.block_current(5, "sleeping") end,
    { name = "vago-feedback-sleeping", group = "vago" })
  local function bag_failure(reason)
    if Vago.automation and Vago.automation.loot then Vago.automation.loot.bag_failure(reason) end
  end
  rune.trigger.exact("That is not a container.", function() bag_failure("allegiance bag missing") end,
    { name = "vago-feedback-bag-container", group = "vago" })
  rune.trigger.contains("can't hold any more", function() bag_failure("allegiance bag full") end,
    { name = "vago-feedback-bag-full", group = "vago" })
  rune.trigger.contains("is full.", function() bag_failure("allegiance bag full") end,
    { name = "vago-feedback-bag-is-full", group = "vago" })
  rune.trigger.starts("You do not have", function() bag_failure("allegiance bag missing") end,
    { name = "vago-feedback-bag-missing", group = "vago" })
  local function quicken(active)
    Vago.state.update("vitals", { quicken_active = active }, "quicken.changed")
  end
  rune.trigger.starts("You start trying to quicken your spells by", function() quicken(true) end,
    { name = "vago-quicken-on-start", group = "vago" })
  rune.trigger.starts("You will now attempt to quicken your spells", function() quicken(true) end,
    { name = "vago-quicken-on-attempt", group = "vago" })
  rune.trigger.contains("You stop quickening your spells.", function() quicken(false) end,
    { name = "vago-quicken-off", group = "vago" })
  rune.trigger.exact("You failed your planeshift due to lack of concentration!", function()
    Vago.actions.fail("planeshift", true)
  end, { name = "vago-feedback-plane", group = "vago" })
  rune.trigger.exact("You failed your concentrate due to lack of concentration!", function()
    local action = Vago.actions.inflight
    if action and require("vago.core.util").lower(action.command):find("cast concentrate", 1, true) then
      Vago.actions.fail("concentrate", true)
    end
  end, { name = "vago-feedback-concentrate", group = "vago" })
  for index, line in ipairs({
    "You do not have sufficient quickcast power.", "You have no revival available.",
    "You have no fire breath available.", "You do not possess a natural frenzy.",
    "You have no inner fire to call upon.", "That is not a valid racial ability.",
    "Alert what?", "You cannot rally again yet.",
  }) do
    rune.trigger.exact(line, unavailable, { name = "vago-feedback-unavailable-" .. index, group = "vago" })
  end
  rune.trigger.regex("^Okay, you are now monitoring (\\w+)\\.$", function(matches)
    Vago.state.update("vitals", { monitor = require("vago.core.util").name(matches[1]) })
  end, { name = "vago-monitor-target", group = "vago" })
  rune.trigger.regex("^You have not learned HOW to cast (.+) yet!$", function(matches)
    Vago.actions.block_spell("session", matches[1], "not-learned")
  end, { name = "vago-feedback-not-learned", group = "vago" })
  rune.trigger.regex("^(.+) is too powerful for you to cast in shadow form[.]$", function(matches)
    Vago.actions.block_spell("shadow", matches[1], "shadow-form")
  end, { name = "vago-feedback-shadow-power", group = "vago" })
  rune.trigger.exact("This room blocks your mind from spellcasting!", function()
    Vago.state.update("room", { spell_blocked = true }, "room.spell_blocked")
    Vago.actions.cancel(function(action)
      return Vago.actions.is_spell_command(action.command)
    end)
    if Vago.actions.inflight and Vago.actions.is_spell_command(Vago.actions.inflight.command) then
      Vago.actions.fail("room-spell-block", false)
    end
  end, { name = "vago-feedback-no-spell-room", group = "vago" })
  rune.trigger.exact("You become a mere shadow of your former self...", function()
    if Vago.state.character.level == 125 then
      Vago.state.update("character", { shadowed = true }, "character.shadowed")
    end
  end, { name = "vago-shadow-form-enter", group = "vago" })
  rune.trigger.exact("You become your true self again!", function()
    Vago.state.update("character", { shadowed = false }, "character.shadowed")
    Vago.actions.clear_blocks("shadow")
  end, { name = "vago-shadow-form-exit", group = "vago" })
end

return M
