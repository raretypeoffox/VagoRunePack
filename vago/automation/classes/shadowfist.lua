local base = Vago.loader.require("vago.automation.classes.base")
local physical = Vago.loader.require("vago.automation.physical")
return physical.wrap(base.new("shadowfist", { skill = true, qi = true, manages_stance = true }), "shadowfist")
