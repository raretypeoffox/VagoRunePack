local util = require("vago.core.util")
local M = {}

function M.setup()
  local function death() Vago.automation.recovery.start("death") end
  rune.trigger.starts("You have been KILLED!!", death,
    { name = "vago-recovery-death", group = "vago" })
  rune.trigger.starts("Black imps appear and kill you!", death,
    { name = "vago-recovery-imp-death", group = "vago" })

  rune.trigger.starts("The protective aura fades from around your body.", function()
    Vago.automation.survival.sanctuary_lost("text")
  end, { name = "vago-survival-sanctuary", group = "vago" })
  rune.trigger.starts("Your Iron Monk style fades.", function()
    Vago.automation.survival.sanctuary_lost("text")
  end, { name = "vago-survival-iron-monk", group = "vago" })

  local debuffs = {
    blindness = { "You have been blinded!", "You can't see a thing!" },
    poison = { "You feel very sick.", "Poison courses through your veins." },
    curse = { "You feel a curse settle over you.", "You feel unclean." },
  }
  for id, lines in pairs(debuffs) do
    for index, line in ipairs(lines) do
      local affect = id
      rune.trigger.exact(line, function()
        Vago.state.affects.by_id[affect] = true
        Vago.automation.survival.recover_debuff(affect, "text")
      end, { name = "vago-survival-" .. affect .. "-" .. tostring(index), group = "vago" })
    end
  end
  for index, line in ipairs({ "You slowly float to the ground.", "You stop flying." }) do
    rune.trigger.exact(line, function()
      Vago.state.affects.by_id.fly = nil
      Vago.automation.survival.flight_lost("text")
    end, { name = "vago-survival-flight-" .. tostring(index), group = "vago" })
  end
  for index, line in ipairs({
      "You are forced to sleep!", "You collapse into a deep sleep.",
      "You are knocked to the ground!", "You are forced to rest.",
    }) do
    rune.trigger.exact(line, Vago.automation.survival.forced_posture,
      { name = "vago-survival-posture-" .. tostring(index), group = "vago" })
  end
  for index, line in ipairs({ "You must stand up first.", "You need to stand up first." }) do
    rune.trigger.exact(line, Vago.automation.survival.stand_first,
      { name = "vago-survival-stand-first-" .. tostring(index), group = "vago" })
  end

  rune.trigger.regex("^You get .+ from corpse of (\\w+)\\.$", function(matches)
    if util.lower(matches[1]) == util.lower(Vago.state.character.name) then
      Vago.automation.recovery.corpse_looted()
    end
  end, { name = "vago-recovery-corpse-looted", group = "vago" })
end

return M
