local M = {}

function M.setup()
  M.combat = require("vago.automation.combat")
  M.autoattack = require("vago.automation.autoattack")
  M.spells = require("vago.automation.spells")
  M.surge = require("vago.automation.surge")
  M.buffs = require("vago.automation.buffs")
  M.maintenance = require("vago.automation.maintenance")
  M.healing = require("vago.automation.healing")
  M.rescue = require("vago.automation.rescue")
  M.targeting = require("vago.automation.targeting")
  M.races = require("vago.automation.races")
  M.preachup = require("vago.automation.preachup")
  M.loot = require("vago.automation.loot")
  M.survival = require("vago.automation.survival")
  M.recovery = require("vago.automation.recovery")
  M.group_ops = require("vago.automation.group_ops")
  M.bladedancer = require("vago.automation.bladedancer")
  M.fletch = require("vago.automation.fletch")
  M.support = require("vago.automation.support")
  M.physical = require("vago.automation.physical")
  M.travel = require("vago.automation.travel")
  M.class_features = require("vago.automation.class_features")
  M.group_features = require("vago.automation.group_features")
  M.profile_defaults = require("vago.data.profile_defaults")
  M.game_loop = require("vago.automation.game_loop")

  Vago.events.on("character.changed", function(character)
    M.profile_defaults.apply(character, Vago.config)
  end, { name = "automation-profile-defaults", priority = 5 })
  Vago.events.on("character.class", function(class_key) M.combat.load_class(class_key) end,
    { name = "automation-class", priority = 10 })
  Vago.events.on("combat.started", M.combat.decide, { name = "automation-combat-start" })
  Vago.events.on("vitals.updated", function()
    if Vago.state.combat.active then M.combat.decide() else M.maintenance.process() end
  end, { name = "automation-vitals" })
  Vago.events.on("group.changed", M.combat.decide, { name = "automation-group" })
  Vago.events.on("affects.changed", function()
    if Vago.state.combat.active then M.combat.decide()
    else M.maintenance.process(); M.buffs.process() end
  end, { name = "automation-affects" })
  Vago.events.on("combat.ended", function()
    M.combat.cancel_actions()
    M.rescue.reset_combat()
    M.spells.reset_combat()
    Vago.state.combat.stomper = false
    M.physical.reset_chakras()
    M.maintenance.process()
    M.buffs.process()
  end, { name = "automation-post-combat" })
  Vago.events.on("room.players", function(players)
    M.physical.probe_chakras(players)
    M.targeting.process(players)
    if Vago.state.combat.active then M.combat.decide() end
  end, { name = "automation-room-players" })
  Vago.events.on("room.thunderhead", function()
    if Vago.state.combat.active then M.combat.decide() end
  end, { name = "automation-room-thunderhead" })
  Vago.events.on("action.completed", function(action)
    if action and action.sequence then return end
    if Vago.state.combat.active then M.combat.decide()
    else M.maintenance.process(); M.buffs.process() end
  end, { name = "automation-next-action" })
  Vago.events.on("action.sequence_completed", function()
    if Vago.state.combat.active then M.combat.decide()
    else M.maintenance.process(); M.buffs.process() end
  end, { name = "automation-next-sequence" })

  M.profile_defaults.apply(Vago.state.character, Vago.config)
  if Vago.state.character.class_key ~= "" then M.combat.load_class(Vago.state.character.class_key) end
  M.game_loop.setup()
  M.loot.setup()
  M.survival.setup()
  M.recovery.setup()
  M.bladedancer.setup()
  M.fletch.setup()
  M.support.setup()
  M.class_features.setup()
  M.group_features.setup()
  return M
end

return M
