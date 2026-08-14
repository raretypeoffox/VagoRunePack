local M = {}

M.dances = {
  Inspire = { command = "inspiring dance", id = "inspiring_dance", exhaust = "inspiring_dance_exhaust" },
  Veil = { command = "veil of blades", id = "veil_of_blades", exhaust = "veil_of_blades_exhaust" },
  Unend = { command = "unending dance", id = "unending_dance", exhaust = "unending_dance_exhaust" },
  Dervish = { command = "dervish dance", id = "dervish_dance", exhaust = "dervish_dance_exhaust" },
  Bladedance = { command = "bladedance", id = "bladedance", exhaust = "bladedance_exhaust" },
}

M.aliases = {
  inspire = "Inspire", inspiring = "Inspire", ["inspiring dance"] = "Inspire",
  veil = "Veil", ["veil of blades"] = "Veil",
  unend = "Unend", unending = "Unend", ["unending dance"] = "Unend",
  dervish = "Dervish", ["dervish dance"] = "Dervish",
  blade = "Bladedance", bladedance = "Bladedance",
}

M.patterns = {
  default = {
    { next = "Inspire", trance = false, from = { "Veil", "Unend" }, threshold = { 1, 3 } },
    { next = "Veil", trance = true, from = { "Inspire", "Bladedance", "Dervish" }, threshold = 1 },
    restart = { "Inspire", "Veil", "Unend", "Bladedance", "Dervish" },
  },
  melee = {
    { next = "Bladedance", trance = false, from = { "Dervish", "Inspire", "Veil", "Unend" }, threshold = { 4, 4, 4, 5 } },
    { next = "Dervish", trance = false, from = { "Bladedance" }, threshold = 4 },
    restart = { "Bladedance", "Dervish", "Veil", "Unend", "Inspire" },
  },
  tank = {
    { next = "Veil", trance = true, from = { "Dervish", "Inspire", "Bladedance", "Unend" }, threshold = { 1, 1, 1, 3 } },
    { next = "Unend", trance = false, from = { "Veil" }, threshold = 1 },
    restart = { "Veil", "Unend", "Inspire", "Bladedance", "Dervish" },
  },
  inspire = {
    { next = "Inspire", trance = false, from = { "Veil", "Bladedance", "Dervish", "Unend" }, threshold = { 4, 4, 4, 5 } },
    { next = "Veil", trance = true, from = { "Inspire" }, threshold = 1 },
    restart = { "Inspire", "Veil", "Unend", "Bladedance", "Dervish" },
  },
  fast_inspire = {
    { next = "Inspire", trance = false, from = { "Veil", "Unend" }, threshold = { 7, 5 } },
    { next = "Veil", trance = true, from = { "Bladedance", "Dervish" }, threshold = 7 },
    { next = "Dervish", trance = false, from = { "Inspire" }, threshold = 7 },
    restart = { "Inspire", "Veil", "Dervish", "Bladedance", "Unend" },
  },
  prac = {
    { next = "Unend", trance = false, from = { "Bladedance", "Veil" }, threshold = { 7, 5 } },
    { next = "Bladedance", trance = false, from = { "Inspire", "Dervish" }, threshold = 7 },
    { next = "Dervish", trance = false, from = { "Unend" }, threshold = 7 },
    restart = { "Inspire", "Veil", "Dervish", "Bladedance", "Unend" },
  },
  unend_inspire = {
    { next = "Unend", trance = true, from = { "Inspire", "Veil" }, threshold = { 1, 1 } },
    { next = "Inspire", trance = false, from = { "Unend", "Veil", "Bladedance", "Dervish" }, threshold = { 5, 1, 5, 5 } },
    restart = { "Unend", "Inspire", "Veil", "Dervish", "Bladedance" },
  },
  hero = {
    { next = "Bladedance", trance = false, from = { "Bladedance", "Dervish" }, threshold = 2 },
    restart = { "Bladedance", "Dervish" },
  },
}

function M.pattern_names(include_hero)
  local names = {}
  for name in pairs(M.patterns) do if include_hero or name ~= "hero" then names[#names + 1] = name end end
  table.sort(names)
  return names
end

return M
