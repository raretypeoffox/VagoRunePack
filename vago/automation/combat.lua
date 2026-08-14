local classes = require("vago.data.classes")
local healing = require("vago.automation.healing")
local rescue = require("vago.automation.rescue")
local races = require("vago.automation.races")
local M = { class_policy = nil, class_name = nil }

function M.load_class(class_key)
  local policy_name = classes.policy(class_key)
  M.class_name = policy_name
  if not policy_name then M.class_policy = nil; return nil end
  M.class_policy = Vago.loader.require("vago.automation.classes." .. policy_name)
  Vago.events.emit("automation.class_loaded", policy_name, class_key)
  return M.class_policy
end

function M.next_action()
  if not Vago.state.can_automate() then return nil end
  -- ar mon is a gear-room safety feature in Artemis and must work before the
  -- rescuer has entered combat. Ordinary autorescue never comes through this
  -- path; it is queued by the direct-hit text trigger.
  local action = rescue.next_action(Vago.state, Vago.config)
  if action then return action end
  if not Vago.state.combat.active then return nil end
  -- Match Battle.Init ordering: AutoCast, then AutoHeal, then AutoSkill.
  if M.class_policy and M.class_policy.next_cast then
    action = M.class_policy.next_cast(Vago.state, Vago.config)
    if action then return action end
  end
  action = healing.next_action(Vago.state, Vago.config)
  if action then return action end
  action = races.next_action(Vago.state, Vago.config)
  if action then return action end
  if M.class_policy and M.class_policy.next_skill then
    return M.class_policy.next_skill(Vago.state, Vago.config)
  end
  if M.class_policy and not M.class_policy.next_cast and M.class_policy.next_action then
    return M.class_policy.next_action(Vago.state, Vago.config)
  end
end

function M.decide()
  local action = M.next_action()
  if action and action.steps then return Vago.actions.submit_sequence(action.steps, action) end
  if action then return Vago.actions.submit(action) end
  return false
end

function M.cancel_actions()
  local function combat_action(action)
    return action.key and action.key:find("^combat:") ~= nil
  end
  Vago.actions.cancel(combat_action)
  if Vago.actions.inflight and combat_action(Vago.actions.inflight) then
    Vago.actions.fail("combat-ended", false)
  end
end

function M.text_start(opponent)
  if not Vago.state.combat.active then Vago.state.set_combat(true, opponent or "", "text") end
end

function M.text_end(force)
  if force or Vago.state.combat.source == "text" or Vago.state.character.opponent == "" then
    Vago.state.set_combat(false, "", "text")
  end
end

return M
