local base = Vago.loader.require("vago.automation.classes.base")
local physical = Vago.loader.require("vago.automation.physical")
return physical.wrap(base.new("paladin", { cast = true, skill = true, manages_stance = true }), "paladin")
