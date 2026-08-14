local M = {}

M.known_spells = {
  ["acid blast"] = true, ["acid rain"] = true, ["banshee wail"] = true,
  ["call lightning"] = true, ["inferno"] = true, ["meteor swarm"] = true,
  ["storm of vengeance"] = true,
}

M.excluded_rooms = {
  ["Spire of Knowledge"] = true,
  ["Another room name"] = true,
  ["Yet another room name"] = true,
  ["Ponderous Flowers"] = true,
  ["A menagerie"] = true,
  ["A tiny cell"] = true,
  ["A Battle of Wits"] = true,
}

M.excluded_mobs = {
  "A long, dark figure cracks his knuckles.",
  "A disinterested halfling glares at you.",
  "An elven woman is here, in plain clothes.",
  "A naiad is here, staring fearfully at you.",
  "The mess hall cook licks his lips and ogles you like a piece of meat.",
}

return M
