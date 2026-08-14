local M = {}

M.areas = {
  ["{ ALL  } AVATAR  Sanctum"] = true, ["{ LORD } Dev     Rietta's Wonders"] = true,
  ["{ LORD } Crom    Thorngate"] = true, ["{ LORD } Vorak   Lord Mud School"] = true,
  ["{ LORD } Odin    Labyrinth of Bo'vul"] = true, ["{ LORD } Crom    The House of Bandu"] = true,
  ["{ ALL  } AVATAR  Locker Rental Agency"] = true, ["{LEGEND} Nol.Pul Azure Legend Strands"] = true,
  ["{LEGEND} Nol.Pul Gold Legend Strands"] = true, ["{LEGEND} Nol.Pul Silver Legend Strands"] = true,
}
M.rooms = { ["The Flying Citadel of Zin"] = true }

function M.is_safe(room, config)
  room, config = room or {}, config or {}
  if M.areas[room.zone] or M.areas[room.area] or M.rooms[room.name] then return true end
  for _, area in ipairs(config.areas or {}) do if room.zone == area or room.area == area then return true end end
  for _, name in ipairs(config.rooms or {}) do if room.name == name then return true end end
  return false
end

return M
