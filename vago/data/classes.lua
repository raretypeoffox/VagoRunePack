local util = require("vago.core.util")
local M = {}

local aliases = {
  mag = "mage", mage = "mage", sor = "sorcerer", sorcerer = "sorcerer", wzd = "wizard", wizard = "wizard",
  cle = "cleric", cleric = "cleric", pri = "priest", priest = "priest", dru = "druid", druid = "druid",
  war = "warrior", warrior = "warrior", bod = "bodyguard", bodyguard = "bodyguard", pal = "paladin", paladin = "paladin",
  ran = "ranger", ranger = "ranger", rog = "rogue", rogue = "rogue", asn = "assassin", assassin = "assassin",
  psi = "psionicist", psionicist = "psionicist", mnd = "mindbender", mindbender = "mindbender",
  mon = "monk", monk = "monk", shf = "shadowfist", shadowfist = "shadowfist", arc = "archer", archer = "archer",
  bci = "black_circle_initiate", nec = "necromancer", necromancer = "necromancer",
  sld = "soldier", soldier = "soldier", stm = "stormlord", stormlord = "stormlord",
  ber = "berserker", berserker = "berserker", fus = "fusilier", fusilier = "fusilier",
  fur = "fury", fury = "fury", bld = "bladedancer", bladedancer = "bladedancer",
  bzk = "berserker", rip = "ripper", ripper = "ripper", viz = "vizier", vizier = "vizier",
}

local policies = {}
for _, name in ipairs({
    "mage", "sorcerer", "wizard", "psionicist", "mindbender", "stormlord", "necromancer", "fury",
    "cleric", "priest", "druid", "paladin", "vizier",
    "warrior", "bodyguard", "ripper", "ranger", "soldier", "berserker", "monk", "shadowfist",
    "bladedancer", "rogue", "assassin", "black_circle_initiate", "archer", "fusilier",
  }) do policies[name] = name end

function M.normalize(value)
  local key = util.lower(value):gsub("[%s%-]", "_")
  return aliases[key] or key
end

function M.policy(value) return policies[M.normalize(value)] end
return M
