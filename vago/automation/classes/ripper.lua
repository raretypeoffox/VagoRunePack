local base = Vago.loader.require("vago.automation.classes.base")
local physical = Vago.loader.require("vago.automation.physical")
return physical.wrap(base.new("ripper", { skill = true, manages_stance = true }), "ripper")
