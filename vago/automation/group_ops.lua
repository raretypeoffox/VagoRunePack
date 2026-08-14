local util = require("vago.core.util")
local M = {}

function M.missing_followers()
  local present = { [util.lower(Vago.state.character.name)] = true }
  for _, player in ipairs(Vago.state.room.players or {}) do
    local raw = util.trim(player.name)
    if raw ~= "" and not tonumber(raw) then present[util.lower(raw)] = true end
    local first = util.trim(player.fullname):match("^([%a][%w'%-]*)")
    if first then present[util.lower(first)] = true end
  end
  local missing = {}
  for _, member in ipairs(Vago.state.group.members or {}) do
    if member.name ~= "" and not present[util.lower(member.name)] then missing[#missing + 1] = member.name end
  end
  table.sort(missing, function(a, b) return util.lower(a) < util.lower(b) end)
  return missing
end

function M.report_missing()
  local missing = M.missing_followers()
  local message = #missing == 0 and "Missing followers: none" or
    ("Missing followers: " .. table.concat(missing, ", "))
  return Vago.actions.submit({
    command = "gtell " .. message, key = "group:missing-report",
    priority = 130, expected_lag = 0.25, allow_suppressed = true,
  })
end

return M
