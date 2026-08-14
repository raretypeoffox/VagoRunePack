local base = Vago.loader.require("vago.automation.classes.base")
local dance = Vago.loader.require("vago.automation.bladedancer")
local policy = base.new("bladedancer", { skill = true })
local fallback = policy.next_skill
function policy.next_skill(state, config)
  return dance.next_action(state, config) or fallback(state, config)
end
return policy
