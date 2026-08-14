local util = require("vago.core.util")
local M = {}

local planes = { WaterRealm = "water", EarthRealm = "earth", ["Astral Plane"] = "astral",
  ["Planar Anchor"] = "anchor", ["Kzinti Homeworld"] = "kzinti", Thorngate = "thorn" }

function M.setup()
  rune.trigger.regex("^(\\w+) beckons for you to follow", function(matches)
    local speaker = util.name(matches[1])
    if not Vago.config.follow.beckon or util.lower(speaker) ~= util.lower(Vago.state.group.leader) then return end
    local steps = {}
    local position = util.lower(Vago.state.vitals.position)
    if position == "sleep" or position == "sleeping" or position == "rest" or position == "resting" then
      steps[#steps + 1] = "stand"
    end
    steps[#steps + 1] = "follow " .. speaker
    Vago.actions.submit_sequence(steps, {
      key = "follow:beckon", priority = 125, expected_lag = 1, allow_suppressed = true,
    })
  end, { name = "vago-follow-beckon", group = "vago" })
  rune.trigger.regex("^(\\w+) fails to follow[.!]?$", function(matches)
    local name = util.name(matches[1])
    rune.echo(rune.style.red("Missing follower:") .. " " .. name .. " failed to follow")
    if util.lower(name) == util.lower(Vago.state.character.name) then
      Vago.actions.submit({ command = "gtell I failed to follow!", key = "follow:failure-report",
        priority = 125, expected_lag = 0.25, allow_suppressed = true, cooldown = 5 })
    end
  end, { name = "vago-follow-failure", group = "vago" })
  rune.trigger.regex("^(\\w+) enters a portal\\.$", function(matches)
    if Vago.config.follow.portals and util.lower(matches[1]) == util.lower(Vago.state.group.leader) then
      Vago.actions.submit({ command = "enter portal", key = "follow:portal", priority = 125,
        expected_lag = 1, allow_suppressed = true })
    end
  end, { name = "vago-follow-portal", group = "vago" })
  rune.trigger.regex("^\\[LORD INFO\\]: (\\w+) has just (shifted|returned) to (The |the )?(.+)!$", function(matches)
    if not Vago.config.follow.planes or util.lower(matches[1]) ~= util.lower(Vago.state.group.leader) then return end
    local plane = planes[matches[4]] or util.lower(matches[4]):match("^(%w+)$")
    if not plane or plane == "midgaardia" then return end
    Vago.actions.submit({ command = "cast plane " .. plane, key = "follow:plane", priority = 125,
      expected_lag = 3, allow_suppressed = true, max_retries = 1 })
  end, { name = "vago-follow-plane", group = "vago" })
end

return M
