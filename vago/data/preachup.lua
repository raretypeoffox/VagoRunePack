local M = {}

M.dark_races = {
  drow = true, duergar = true, gargoyle = true, kobold = true,
  ["deep gnome"] = true, demonseed = true, troll = true,
}

-- Personal MDAY actions from Artemis. They are individual steps here so Rune
-- can lag-gate them instead of sending a semicolon-separated command stack.
M.custom = {
  xanur = {
    "cast 'minds eye'", "cast steel olodagh", "cast steel glugruk",
    "cast steel azalad", "cast steel zallah",
  },
  neuralisk = {
    "cast steel zhonya", "cast steel xykoi", "cast steel jayla",
    "cast steel forgeflare", "cast steel markath", "cast steel zeno",
  },
  kindroth = {
    "cast barkskin olodagh", "cast barkskin glugruk",
    "cast barkskin azalad", "cast barkskin zallah",
  },
  ilthuryn = {
    "cast barkskin zhonya", "cast barkskin xykoi",
    "cast barkskin jayla", "cast barkskin forgeflare",
  },
  vagouth = {
    "cast barkskin zapwick", "cast barkskin zapwizz",
    "cast barkskin zapwow", "cast barkskin aeryn",
  },
  aphroros = {
    "cast barkskin zeno", "cast barkskin markath",
    "cast barkskin zephyra", "cast barkskin ayas",
  },
  forgeflare = { "stance veil", "bt enter", "bt deepen", "bt deepen" },
  qhax = { "cast prayer soothe" },
}

M.cleric_spells = {
  halgod = "artificer blessing",
  hezzur = "glorious conquest",
}

return M
