local util = require("vago.core.util")
local M = { two_south_active = false, two_south_locked_until = 0, output_line = 0, departure = nil }

M._now = function() return os.time() end
local planes = { WaterRealm = "water", EarthRealm = "earth", ["Astral Plane"] = "astral",
  ["Planar Anchor"] = "anchor", ["Kzinti Homeworld"] = "kzinti", Thorngate = "thorn" }
local function cancel_timer(name) if rune.timer and rune.timer.cancel then rune.timer.cancel(name) end end

function M.cancel_two_south()
  M.two_south_active = false
  cancel_timer("vago-two-south-start"); cancel_timer("vago-two-south-retry")
  Vago.actions.cancel(function(action)
    return action.sequence_key == "leader:two-south" or
      (action.key and action.key:find("^leader:two%-south"))
  end)
end

local function two_south_attempt()
  if not M.two_south_active or not Vago.state.session.connected then return M.cancel_two_south() end
  if util.lower(Vago.state.room.name) == "within the nest" then return M.cancel_two_south() end
  local accepted = Vago.actions.submit_sequence({ "south", "south", "look" }, {
    key = "leader:two-south", priority = 135, expected_lag = 1, allow_suppressed = true,
    guard = function() return M.two_south_active and Vago.state.session.connected end,
    on_success = function()
      if M.two_south_active then
        rune.timer.after(2, two_south_attempt, { name = "vago-two-south-retry", group = "vago" })
      end
    end,
  })
  if not accepted and M.two_south_active then
    rune.timer.after(2, two_south_attempt, { name = "vago-two-south-retry", group = "vago" })
  end
end

function M.two_south()
  local now = M._now()
  if M.two_south_active or now < M.two_south_locked_until or
      util.lower(Vago.state.room.name) ~= "outside a vent" then return false end
  M.two_south_active, M.two_south_locked_until = true, now + 10
  local hp = tonumber(Vago.state.vitals.hp) or 0
  local delay = hp < 5000 and math.max(5 - math.floor(hp / 1000), 1) or 0
  if delay > 0 then
    rune.timer.after(delay, two_south_attempt, { name = "vago-two-south-start", group = "vago" })
  else two_south_attempt() end
  return true
end

local function follow_plane(name, destination)
  if not Vago.config.follow.planes or tonumber(Vago.state.character.level) ~= 125 or
      util.lower(name) ~= util.lower(Vago.state.group.leader) then return false end
  local plane = planes[destination] or util.lower(destination):match("^(%w+)$")
  if not plane or plane == "midgaardia" then return false end
  if plane == "thorn" and #(Vago.state.group.members or {}) == 2 then return false end
  if plane ~= "thorn" and not Vago.state.affects.by_id.foci then return false end
  local delay = plane == "thorn" and 0 or
    math.max(8 - math.floor((tonumber(Vago.state.vitals.hp) or 0) / 10000), 1)
  local function submit()
    Vago.actions.submit({
      command = "cast plane " .. plane, key = "follow:plane", priority = 125,
      expected_lag = 3, allow_suppressed = true, max_retries = 1,
      guard = function(state)
        return state.session.connected and Vago.config.follow.planes and
          tonumber(state.character.level) == 125 and (plane == "thorn" or state.affects.by_id.foci)
      end,
    })
  end
  if delay > 0 then rune.timer.after(delay, submit, { name = "vago-follow-plane-delay", group = "vago" })
  else submit() end
  return true
end

function M.setup()
  M.two_south_active, M.output_line, M.departure = false, 0, nil
  cancel_timer("vago-two-south-start"); cancel_timer("vago-two-south-retry"); cancel_timer("vago-follow-plane-delay")
  Vago.commands.leader.register_phrase("2s", M.two_south)
  rune.trigger.regex("^.*$", function() M.output_line = M.output_line + 1 end,
    { name = "vago-travel-line-counter", group = "vago" })
  rune.trigger.regex([=[^(\w+) wavers for a moment,? and with a bright flash of green light,? is gone!$]=], function(matches)
    M.departure = { name = util.name(matches[1]), line = M.output_line }
  end, { name = "vago-follow-plane-departure", group = "vago" })
  rune.trigger.regex([=[^\[LORD INFO\]: (\w+) has just (shifted|returned) to (The |the )?(.+)!$]=], function(matches)
    local name = matches.player or matches[1]
    local destination = matches.plane or matches[4] or matches[3]
    local departure = M.departure
    if not departure or util.lower(departure.name) ~= util.lower(name) or
        M.output_line - departure.line > 2 then return end
    M.departure = nil
    follow_plane(name, destination)
  end, { name = "vago-follow-plane", group = "vago" })
  Vago.events.on("session.disconnected", function()
    M.cancel_two_south(); cancel_timer("vago-follow-plane-delay"); M.departure = nil
  end, { name = "travel-disconnect" })
end

return M
