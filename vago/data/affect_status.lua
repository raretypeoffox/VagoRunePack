local M = {}

M.core = {
  { label = "Move Hidden", id = "move_hidden" }, { label = "Sneak", id = "sneak" },
  { label = "Detects", id = "holy_sight" }, { label = "Invisible", id = "invis" },
  { label = "Sanctuary", id = "sanctuary" }, { label = "Water Breathing", id = "water_breathing" },
  { label = "Fly", id = "fly" }, { label = "Fortitudes", id = "fortitude" },
  { label = "Foci", id = "foci" }, { label = "Awen", id = "awen" },
  { label = "Invincibility", id = "invincibility" }, { label = "Barkskin", id = "barkskin" },
  { label = "Steel Skeleton", id = "steel_skeleton" }, { label = "Iron Skin", id = "iron_skin" },
  { label = "Concentrate", id = "concentrate" },
  { label = "Commune", id = "commune", lord = true },
}

local physical_stances = {
  { label = "Protective", id = "stance_protective", exhaust = "stance_protective_exhaust" },
  { label = "Surefoot", id = "stance_surefoot", exhaust = "stance_surefoot_exhaust" },
  { label = "Relentless", id = "stance_relentless", exhaust = "stance_relentless_exhaust" },
}

M.classes = {
  mage = {
    { label = "Savvy", id = "savvy" }, { label = "Mystical", id = "mystical_barrier" },
    { label = "Attenuation", id = "attenuation", lord = true },
    { label = "Planar Mod.", id = "planar_modulation", lord = true },
    { label = "Arcana Harvest", id = "arcana_harvesting", lord = true },
    { label = "Antimagic", id = "antimagic_feedback", lord = true },
    { label = "Brittle", id = "brittle", lord = true },
    { label = "Sympathetic Res.", id = "sympathetic_resonance", lord = true },
  },
  wizard = {
    { label = "Savvy", id = "savvy", advanced = true },
    { label = "Mystical", id = "mystical_barrier", advanced = true },
    { label = "Acumen", id = "acumen", advanced = true },
    { label = "Ether Link", id = "ether_link", exhaust = "ether_link_exhaust", lord = true },
    { label = "Ether Warp", id = "ether_warp", exhaust = "ether_warp_exhaust", lord = true },
    { label = "Ether Crash", id = "ether_crash", exhaust = "ether_crash_exhaust", lord = true },
  },
  stormlord = {
    { label = "Savvy", id = "savvy" }, { label = "Spring Rain", id = "spring_rain" },
    { label = "Thunderhead", id = "thunderhead" }, { label = "Blizzard", id = "blizzard" },
  },
  sorcerer = {
    { label = "Savvy", id = "savvy" }, { label = "Mystical", id = "mystical_barrier" },
    { label = "Death Shroud", id = "death_shroud" }, { label = "Defiled Flesh", id = "defiled_flesh" },
    { label = "Vile Philosophy", id = "vile_philosophy", lord = true, min_sublevel = 200 },
    { label = "Summon Necrit", id = "summon_necrit" },
    { label = "Brimstone", exhaust = "brimstone_exhaust", exhaust_only = true },
  },
  necromancer = {
    { label = "Mystical", id = "mystical_barrier" },
    { label = "Tombstone", id = "tombstone", exhaust = "tombstone_exhaust" },
    { label = "Bhyss Eye", id = "bhyss_blind_eye", exhaust = "bhyss_blind_eye_exhaust" },
  },
  rogue = { { label = "Alertness", id = "alertness" } },
  assassin = { { label = "Alertness", id = "alertness" } },
  black_circle_initiate = {
    { label = "Alertness", id = "alertness" }, { label = "Nightcloak", id = "nightcloak" },
    { label = "Sense Weakness", id = "sense_weakness", exhaust = "sense_weakness_exhaust" },
    { label = "Quickcast", exhaust = "quickcast_exhaust", exhaust_only = true },
    { label = "Kahbyss Insight", id = "kahbyss_insight", exhaust = "kahbyss_insight_exhaust", lord = true },
  },
  soldier = {
    { label = "Echelon", id = "stance_echelon", exhaust = "stance_echelon_exhaust", advanced = true },
    { label = "Square", id = "stance_square", exhaust = "stance_square_exhaust", advanced = true },
    { label = "Phalanx", id = "stance_phalanx", exhaust = "stance_phalanx_exhaust", advanced = true },
    { label = "Column", id = "stance_column", exhaust = "stance_column_exhaust", advanced = true },
  },
  bladedancer = {
    { label = "Alertness", id = "alertness" },
    { label = "Bladedance", id = "bladedance", exhaust = "bladedance_exhaust", advanced = true },
    { label = "Dervish Dance", id = "dervish_dance", exhaust = "dervish_dance_exhaust", advanced = true },
    { label = "Inspiring Dance", id = "inspiring_dance", exhaust = "inspiring_dance_exhaust", advanced = true },
    { label = "Veil of Blades", id = "veil_of_blades", exhaust = "veil_of_blades_exhaust", lord = true },
    { label = "Unending Dance", id = "unending_dance", exhaust = "unending_dance_exhaust", lord = true },
    { label = "Iron Veil", id = "iron_veil", active_only = true },
  },
  cleric = {
    { label = "Acumen", id = "acumen" }, { label = "Saving Grace", id = "saving_grace" },
    { label = "Artificer Bless.", id = "artificer_blessing" },
    { label = "Discordia", id = "discordia" }, { label = "Grim Harvest", id = "grim_harvest" },
    { label = "Divine Adjutant", id = "divine_adjutant" },
    { label = "Hallowed Nimbus", id = "hallowed_nimbus" },
    { label = "Protective Vigil", id = "protective_vigil" },
    { label = "Sylvan Bened.", id = "sylvan_benediction" },
    { label = "Divine Grace", id = "divine_grace" },
    { label = "Glorious Conq.", id = "glorious_conquest" },
  },
  druid = {
    { label = "Acumen", id = "acumen" }, { label = "Saving Grace", id = "saving_grace" },
    { label = "Sidereal Refl.", id = "sidereal_reflections" },
  },
  vizier = {
    { label = "Acumen", id = "acumen" }, { label = "Saving Grace", id = "saving_grace" },
  },
  priest = {
    { label = "Acumen", id = "acumen" }, { label = "Saving Grace", id = "saving_grace" },
    { label = "Intervention", id = "intervention", exhaust = "intervention_exhaust" },
    { label = "Solitude", id = "solitude", exhaust = "solitude_exhaust" },
  },
  monk = {
    { label = "Bear Stance", id = "bear_stance" }, { label = "Emu Stance", id = "emu_stance" },
    { label = "Tiger Stance", id = "tiger_stance" }, { label = "Dagger Hand", id = "dagger_hand" },
    { label = "Stone Fist", id = "stone_fist" },
    { label = "Blind Devotion", id = "blind_devotion", lord = true },
    { label = "Consummation", id = "consummation", lord = true },
    { label = "Flow Like Water", id = "flow_like_water", exhaust = "flow_like_water_exhaust", lord = true },
  },
  shadowfist = {
    { label = "Emu Stance", id = "emu_stance" }, { label = "Tiger Stance", id = "tiger_stance" },
    { label = "Dagger Hand", id = "dagger_hand" }, { label = "Stone Fist", id = "stone_fist" },
    { label = "Vampire Fang", id = "vampire_fang", exhaust = "vampire_fang_exhaust" },
    { label = "Spectral Fang", id = "spectral_fang", exhaust = "spectral_fang_exhaust" },
    { label = "Burning Fury", id = "burning_fury", exhaust = "burning_fury_exhaust", lord = true },
    { label = "Consummation", id = "consummation", lord = true },
  },
  warrior = physical_stances,
  ripper = {
    physical_stances[1], physical_stances[2], physical_stances[3],
    { label = "Tear", id = "tear", exhaust = "tear_exhaust" },
  },
  bodyguard = {
    physical_stances[1], physical_stances[2], physical_stances[3],
    { label = "Alertness", id = "alertness" }, { label = "Payback", id = "payback", active_only = true },
  },
  paladin = {
    physical_stances[1], physical_stances[2], physical_stances[3],
    { label = "Acumen", id = "acumen" }, { label = "Saving Grace", id = "saving_grace" },
    { label = "Oath", vital = "oath" }, { label = "Prayer", id = "prayer" },
    { label = "Holy Zeal", id = "holy_zeal" },
  },
  berserker = { { label = "Rally", id = "rally" } },
  psionicist = {
    { label = "Savvy", id = "savvy" }, { label = "Kinetic Chain", id = "kinetic_chain" },
    { label = "Illusory Shield", id = "illusory_shield", advanced = true },
    { label = "Fury of Mind", id = "fury_of_the_mind" }, { label = "Minds Eye", id = "minds_eye" },
    { label = "Orbit", id = "orbit" }, { label = "Gravitas", id = "gravitas", lord = true, min_sublevel = 200 },
    { label = "Empathic Reson.", id = "empathic_resonance", active_only = true },
    { label = "Stunning Weapon", id = "stunning_weapon", exhaust = "stunning_weapon_exhaust", active_only = true },
    { label = "Distracting Wpn.", id = "distracting_weapon", exhaust = "distracting_weapon_exhaust", active_only = true },
    { label = "Disabling Wpn.", id = "disabling_weapon", exhaust = "disabling_weapon_exhaust", active_only = true },
    { label = "Restricting Wpn.", id = "restricting_weapon", exhaust = "restricting_weapon_exhaust", active_only = true },
    { label = "Felling Weapon", id = "felling_weapon", exhaust = "felling_weapon_exhaust", active_only = true },
    { label = "Conscious Wpn.", id = "conscious_weapon", exhaust = "conscious_weapon_exhaust", active_only = true },
    { label = "Intelligent Wpn.", id = "intelligent_weapon", exhaust = "intelligent_weapon_exhaust", active_only = true },
  },
  mindbender = {
    { label = "Savvy", id = "savvy" }, { label = "Minds Eye", id = "minds_eye" },
    { label = "Illusory Shield", id = "illusory_shield", advanced = true },
    { label = "Hive Mind", id = "hive_mind" }, { label = "Empathic Reson.", id = "empathic_resonance" },
  },
  fury = { { label = "Wildmind", id = "wildmind" } },
  ranger = {}, archer = {}, fusilier = {},
}

M.dark_races = { drow = true, duergar = true, gargoyle = true, kobold = true,
  ["deep gnome"] = true, demonseed = true, troll = true }

-- Layout Update's generic "only show when active" rows. Values preserve its
-- preferred display labels when these affects reach OTHER ACTIVE.
M.other_active = {
  regeneration = "Regeneration",
  endurance = "Endurance",
  black_glow = "Black Glow",
  racial_heraldry = "Heraldry",
  artificer_blessing_aura = "Artificer Blessing Aura",
  discordia_aura = "Discordia Aura",
  divine_adjutant_aura = "Divine Adjutant Aura",
  grim_harvest_aura = "Grim Harvest Aura",
  hallowed_nimbus_aura = "Hallowed Nimbus Aura",
  protective_vigil_aura = "Protective Vigil Aura",
  sylvan_benediction_aura = "Sylvan Benediction Aura",
  unholy_rampage_aura = "Unholy Rampage Aura",
  malice_aura = "Malice Aura",
  intervention = "Intervention",
  solitude = "Solitude",
  thousand_cuts = "Thousand Cuts",
  hand_of_god = "HOG",
}

M.races = {
  troll = { { label = "Racial Revival", id = "racial_revival", exhaust = "racial_revival_fatigue" } },
  griffon = { { label = "Heraldry", id = "racial_heraldry", exhaust = "racial_heraldry_fatigue" } },
  kzinti = { { label = "Racial Frenzy", id = "racial_frenzy", exhaust = "racial_frenzy_fatigue" } },
  orc = { { label = "Racial Frenzy", id = "racial_frenzy", exhaust = "racial_frenzy_fatigue" } },
  ["half-orc"] = { { label = "Racial Frenzy", id = "racial_frenzy", exhaust = "racial_frenzy_fatigue" } },
  giant = { { label = "Racial Frenzy", id = "racial_frenzy", exhaust = "racial_frenzy_fatigue" } },
  ignatur = { { label = "Fire Aura", id = "racial_fire_aura", exhaust = "racial_fire_aura_fatigue" } },
  gargoyle = { { label = "Galvanize", id = "racial_galvanize", exhaust = "racial_galvanize_fatigue" } },
  golem = { { label = "Galvanize", id = "racial_galvanize", exhaust = "racial_galvanize_fatigue" } },
  firedrake = { { label = "Racial Breath", id = "racial_breath", exhaust = "racial_breath_fatigue" } },
  dragon = { { label = "Racial Breath", id = "racial_breath", exhaust = "racial_breath_fatigue" } },
  ["black dragon"] = { { label = "Racial Breath", id = "racial_breath", exhaust = "racial_breath_fatigue" },
    { label = "Racial Prowl", id = "racial_prowl", exhaust = "racial_prowl_fatigue" } },
  ["white dragon"] = { { label = "Racial Breath", id = "racial_breath", exhaust = "racial_breath_fatigue" },
    { label = "Icemirror", id = "racial_icemirror", exhaust = "racial_icemirror_fatigue" } },
  illithid = { { label = "Mind Flay", id = "racial_mindflay", exhaust = "racial_mindflay_fatigue" } },
  drider = { { label = "Racial Imbue", id = "racial_imbue", exhaust = "racial_imbue_fatigue" } },
}

M.debuffs = {
  { label = "Blindness", id = "blindness" }, { label = "Poison", id = "poison" },
  { label = "Curse", id = "curse" }, { label = "Virus", id = "virus" },
  { label = "Doom Toxin", id = "doom_toxin" }, { label = "Flash", id = "flash" },
  { label = "Weaken", id = "weaken" }, { label = "Scramble", id = "scramble" },
  { label = "Panic", id = "panic" }, { label = "Faerie Fire", id = "faerie_fire" },
  { label = "Plague", id = "plague" },
}

-- Every affect permitted to fall through to OTHER ACTIVE must originate in
-- Layout Update. Normal class/race/core rows consume these IDs first.
M.layout_ids = {}
local function allow(specs)
  for _, entry in ipairs(specs or {}) do if entry.id then M.layout_ids[entry.id] = true end end
end
allow(M.core)
for _, specs in pairs(M.classes) do allow(specs) end
for _, specs in pairs(M.races) do allow(specs) end
allow(M.debuffs)
for id in pairs(M.other_active) do M.layout_ids[id] = true end
for _, id in ipairs({
  "frenzy", "fervor", "dark_embrace", "attenuation_aura", "planar_modulation_aura",
  "stratum_gale", "stratum_sleet", "stratum_spring_rain",
  "stratum_cloudburst", "stratum_hail_storm", "stratum_thunderhead", "stratum_blizzard",
  "joined_boon", "shared_boon", "heroic_boon", "valorous_boon", "final_boon",
  "unholy_rampage",
  "antimagic_feedback_aura", "arcana_harvesting_aura", "brittle_aura", "sympathetic_resonance_aura",
  "tainted", "immolation", "astral_prison", "emotive_drain", "renown",
  "daring_fury", "destructive_fury", "explosive_fury", "focused_fury",
  "maniacal_fury", "psychotic_fury", "scathing_fury", "vengeful_fury",
  "racial_gallop", "racial_pyroclastic_flow", "racial_innervate", "racial_mental_aptitude",
  "racial_discorporate", "racial_devour", "racial_terror", "racial_waterblast", "racial_engulf",
  "racial_secrete", "racial_constrict", "racial_miasma", "racial_frigid",
  "racial_mindflay", "racial_breath",
  "racial_alignment_fire", "racial_alignment_air", "racial_alignment_water", "racial_alignment_earth",
  "racial_pain_aura", "racial_fire_aura", "racial_liquify", "racial_lithify",
}) do M.layout_ids[id] = true end

return M
