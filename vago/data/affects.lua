local util = require("vago.core.util")
local M = {}

M.lookup = {
  ["Spell: sneak"] = "sneak", ["Spell: shadow form"] = "shadow_form",
  ["Spell: move hidden"] = "move_hidden", ["Spell: invis"] = "invis",
  ["Spell: improved invis"] = "invis", ["Spell: mass invis"] = "invis",
  ["Spell: detect invis"] = "detect_invis", ["Spell: infravision"] = "infravision",
  ["Spell: detect evil"] = "detect_evil", ["Spell: detect hidden"] = "detect_hidden",
  ["Spell: detect magic"] = "detect_magic", ["Spell: water breathing"] = "water_breathing",
  ["Spell: fly"] = "fly", ["Spell: racial fly"] = "fly", ["Spell: sanctuary"] = "sanctuary",
  ["Spell: iron monk"] = "sanctuary", ["Spell: fortitudes"] = "fortitude",
  ["Spell: foci"] = "foci", ["Spell: invincibility"] = "invincibility",
  ["Spell: barkskin"] = "barkskin", ["Spell: steel skeleton"] = "steel_skeleton",
  ["Spell: iron skin"] = "iron_skin", ["Spell: frenzy"] = "frenzy",
  ["Spell: awen"] = "awen", ["Spell: aegis"] = "awen", ["Spell: holy aura"] = "holy_aura",
  ["Spell: concentrate"] = "concentrate", ["Spell: endurance"] = "endurance",
  ["Spell: acumen"] = "acumen", ["Spell: savvy"] = "savvy",
  ["Spell: mystical barrier"] = "mystical_barrier", ["Spell: alertness"] = "alertness",
  ["Spell: intervention"] = "intervention", ["Spell: blind devotion"] = "blind_devotion",
  ["Spell: consummation"] = "consummation", ["Spell: solitude"] = "solitude",
  ["Spell: protection good"] = "protection_good", ["Spell: protection evil"] = "protection_evil",
  ["Exhausted Spell: solitude"] = "solitude_exhaust", ["Exhausted Spell: intervention"] = "intervention_exhaust",
  ["Spell: square"] = "stance_square", ["Spell: echelon"] = "stance_echelon",
  ["Spell: phalanx"] = "stance_phalanx", ["Spell: column"] = "stance_column",
  ["Exhausted Spell: square"] = "stance_square_exhaust", ["Exhausted Spell: echelon"] = "stance_echelon_exhaust",
  ["Exhausted Spell: phalanx"] = "stance_phalanx_exhaust", ["Exhausted Spell: column"] = "stance_column_exhaust",
  ["Spell: attenuation"] = "attenuation", ["Spell: attenuation aura"] = "attenuation_aura",
  ["Spell: planar modulation"] = "planar_modulation", ["Spell: planar modulation aura"] = "planar_modulation_aura",
  ["Spell: arcana harvesting"] = "arcana_harvesting", ["Spell: antimagic feedback"] = "antimagic_feedback",
  ["Spell: brittle"] = "brittle", ["Spell: sympathetic resonance"] = "sympathetic_resonance",
  ["Spell: ether link"] = "ether_link", ["Spell: ether warp"] = "ether_warp",
  ["Exhausted Spell: ether link"] = "ether_link_exhaust", ["Exhausted Spell: ether warp"] = "ether_warp_exhaust",
  ["Spell: spring rain"] = "spring_rain", ["Spell: thunderhead"] = "thunderhead",
  ["Spell: blizzard"] = "blizzard", ["Exhausted Spell: thunderhead"] = "thunderhead_exhaust",
  ["Exhausted Spell: blizzard"] = "blizzard_exhaust", ["Exhausted Spell: call lightning"] = "call_lightning_exhaust",
  ["Exhausted Spell: brimstone"] = "brimstone_exhaust",
  ["Spell: ether crash"] = "ether_crash", ["Exhausted Spell: ether crash"] = "ether_crash_exhaust",
  ["Spell: gale stratum"] = "stratum_gale", ["Spell: sleet stratum"] = "stratum_sleet",
  ["Spell: spring rain stratum"] = "stratum_spring_rain", ["Spell: cloudburst stratum"] = "stratum_cloudburst",
  ["Spell: hail storm stratum"] = "stratum_hail_storm", ["Spell: thunderhead stratum"] = "stratum_thunderhead",
  ["Spell: blizzard stratum"] = "stratum_blizzard", ["Exhausted Spell: stratum"] = "stratum_exhaust",
  ["Spell: nightcloak"] = "nightcloak", ["Spell: sense weakness"] = "sense_weakness",
  ["Spell: kahbyss insight"] = "kahbyss_insight", ["Exhausted Spell: quickcast"] = "quickcast_exhaust",
  ["Exhausted Spell: sense weakness"] = "sense_weakness_exhaust",
  ["Exhausted Spell: kahbyss insight"] = "kahbyss_insight_exhaust",
  ["Spell: bladedance"] = "bladedance", ["Spell: dervish dance"] = "dervish_dance",
  ["Spell: inspiring dance"] = "inspiring_dance", ["Spell: unending dance"] = "unending_dance",
  ["Spell: veil of blades"] = "veil_of_blades", ["Spell: bladetrance"] = "bladetrance",
  ["Exhausted Spell: bladetrance"] = "bladetrance_exhaust",
  ["Exhausted Spell: bladedance"] = "bladedance_exhaust",
  ["Exhausted Spell: dervish dance"] = "dervish_dance_exhaust",
  ["Exhausted Spell: inspiring dance"] = "inspiring_dance_exhaust",
  ["Exhausted Spell: unending dance"] = "unending_dance_exhaust",
  ["Exhausted Spell: veil of blades"] = "veil_of_blades_exhaust",
  ["Spell: iron veil"] = "iron_veil", ["Spell: furious rampage"] = "furious_rampage",
  ["Spell: thousand cuts"] = "thousand_cuts",
  ["Spell: artificer blessing"] = "artificer_blessing", ["Spell: discordia"] = "discordia",
  ["Spell: artificer blessing aura"] = "artificer_blessing_aura",
  ["Spell: discordia aura"] = "discordia_aura",
  ["Spell: divine adjutant"] = "divine_adjutant", ["Spell: divine grace"] = "divine_grace",
  ["Spell: divine adjutant aura"] = "divine_adjutant_aura",
  ["Spell: glorious conquest"] = "glorious_conquest", ["Spell: grim harvest"] = "grim_harvest",
  ["Spell: grim harvest aura"] = "grim_harvest_aura",
  ["Spell: hallowed nimbus"] = "hallowed_nimbus", ["Spell: protective vigil"] = "protective_vigil",
  ["Spell: hallowed nimbus aura"] = "hallowed_nimbus_aura",
  ["Spell: aura protection"] = "protective_vigil_aura",
  ["Spell: sylvan benediction"] = "sylvan_benediction", ["Spell: sidereal reflections"] = "sidereal_reflections",
  ["Spell: sylvan benediction aura"] = "sylvan_benediction_aura",
  ["Spell: unholy rampage"] = "unholy_rampage",
  ["Spell: rampage aura"] = "unholy_rampage_aura", ["Spell: malice aura"] = "malice_aura",
  ["Spell: antimagic feedback aura"] = "antimagic_feedback_aura",
  ["Spell: arcana harvesting aura"] = "arcana_harvesting_aura",
  ["Spell: brittle aura"] = "brittle_aura",
  ["Spell: sympathetic resonance aura"] = "sympathetic_resonance_aura",
  ["Spell: tainted genius"] = "tainted", ["Spell: immolation"] = "immolation",
  ["Spell: astral prison"] = "astral_prison", ["Spell: emotive drain"] = "emotive_drain",
  ["Spell: renown"] = "renown",
  ["Spell: daring fury"] = "daring_fury",
  ["Spell: destructive fury"] = "destructive_fury",
  ["Spell: explosive fury"] = "explosive_fury",
  ["Spell: focused fury"] = "focused_fury",
  ["Spell: maniacal fury"] = "maniacal_fury",
  ["Spell: psychotic fury"] = "psychotic_fury",
  ["Spell: scathing fury"] = "scathing_fury",
  ["Spell: vengeful fury"] = "vengeful_fury",
  ["Spell: saving grace"] = "saving_grace", ["Spell: death shroud"] = "death_shroud",
  ["Spell: vile philosophy"] = "vile_philosophy", ["Spell: summon necrit"] = "summon_necrit",
  ["Spell: unholy bargain"] = "unholy_bargain",
  ["Exhausted Spell: unholy bargain"] = "unholy_bargain_exhaust",
  ["Spell: tombstone"] = "tombstone", ["Exhausted Spell: tombstone"] = "tombstone_exhaust",
  ["Spell: bhyss blind eye"] = "bhyss_blind_eye",
  ["Exhausted Spell: bhyss blind eye"] = "bhyss_blind_eye_exhaust",
  ["Spell: defiled flesh"] = "defiled_flesh", ["Spell: detect haven"] = "detect_haven",
  ["Spell: black glow"] = "black_glow",
  ["Spell: regeneration"] = "regeneration", ["Spell: protective stance"] = "stance_protective",
  ["Spell: surefoot stance"] = "stance_surefoot", ["Spell: relentless stance"] = "stance_relentless",
  ["Exhausted Spell: protective stance"] = "stance_protective_exhaust",
  ["Exhausted Spell: surefoot stance"] = "stance_surefoot_exhaust",
  ["Exhausted Spell: relentless stance"] = "stance_relentless_exhaust",
  ["Spell: rally"] = "rally", ["Spell: tear"] = "tear", ["Exhausted Spell: tear"] = "tear_exhaust",
  ["Spell: fervor"] = "fervor", ["Spell: prayer"] = "prayer", ["Spell: holy zeal"] = "holy_zeal",
  ["Spell: joined boon"] = "joined_boon", ["Spell: heroic boon"] = "heroic_boon",
  ["Spell: shared boon"] = "shared_boon", ["Spell: valorous boon"] = "valorous_boon",
  ["Spell: final boon"] = "final_boon", ["Spell: payback"] = "payback",
  ["Spell: final rites"] = "final_rites", ["Spell: soul stance"] = "stance_soul",
  ["Exhausted Spell: soul stance"] = "stance_soul_exhaust",
  ["Spell: bear stance"] = "bear_stance", ["Spell: emu stance"] = "emu_stance",
  ["Spell: tiger stance"] = "tiger_stance", ["Spell: dagger hand"] = "dagger_hand",
  ["Exhausted Spell: bear stance"] = "bear_stance_exhaust",
  ["Exhausted Spell: emu stance"] = "emu_stance_exhaust",
  ["Exhausted Spell: tiger stance"] = "tiger_stance_exhaust",
  ["Spell: vampire fang"] = "vampire_fang", ["Exhausted Spell: vampire fang"] = "vampire_fang_exhaust",
  ["Spell: spectral fang"] = "spectral_fang", ["Exhausted Spell: spectral fang"] = "spectral_fang_exhaust",
  ["Spell: stone fist"] = "stone_fist", ["Spell: flow like water"] = "flow_like_water",
  ["Spell: burning fury"] = "burning_fury", ["Spell: kinetic chain"] = "kinetic_chain",
  ["Exhausted Spell: flow like water"] = "flow_like_water_exhaust",
  ["Exhausted Spell: burning fury"] = "burning_fury_exhaust",
  ["Exhausted Spell: kinetic chain"] = "kinetic_chain_exhaust",
  ["Spell: stunning weapon"] = "stunning_weapon",
  ["Exhausted Spell: stunning weapon"] = "stunning_weapon_exhaust",
  ["Spell: distracting weapon"] = "distracting_weapon",
  ["Exhausted Spell: distracting weapon"] = "distracting_weapon_exhaust",
  ["Spell: disabling weapon"] = "disabling_weapon",
  ["Exhausted Spell: disabling weapon"] = "disabling_weapon_exhaust",
  ["Spell: restricting weapon"] = "restricting_weapon",
  ["Exhausted Spell: restricting weapon"] = "restricting_weapon_exhaust",
  ["Spell: felling weapon"] = "felling_weapon",
  ["Exhausted Spell: felling weapon"] = "felling_weapon_exhaust",
  ["Spell: conscious weapon"] = "conscious_weapon",
  ["Exhausted Spell: conscious weapon"] = "conscious_weapon_exhaust",
  ["Spell: intelligent weapon"] = "intelligent_weapon",
  ["Exhausted Spell: intelligent weapon"] = "intelligent_weapon_exhaust",
  ["Spell: gravitas"] = "gravitas", ["Spell: fury of the mind"] = "fury_of_the_mind",
  ["Spell: minds eye"] = "minds_eye", ["Spell: orbit"] = "orbit",
  ["Spell: empathic resonance"] = "empathic_resonance", ["Spell: hive mind"] = "hive_mind",
  ["Spell: illusory shield"] = "illusory_shield", ["Spell: wildmind"] = "wildmind",
  ["Spell: racial revival"] = "racial_revival", ["Racial revival fatigue"] = "racial_revival_fatigue",
  ["Spell: racial frenzy"] = "racial_frenzy", ["Racial frenzy fatigue"] = "racial_frenzy_fatigue",
  ["Spell: racial fire aura"] = "racial_fire_aura", ["Racial fireaura fatigue"] = "racial_fire_aura_fatigue",
  ["Spell: racial galvanize"] = "racial_galvanize", ["Racial galvanize fatigue"] = "racial_galvanize_fatigue",
  ["Spell: racial prowl"] = "racial_prowl", ["Racial prowl fatigue"] = "racial_prowl_fatigue",
  ["Spell: racial icemirror"] = "racial_icemirror", ["Racial icemirror fatigue"] = "racial_icemirror_fatigue",
  ["Spell: racial breath"] = "racial_breath", ["Racial breath fatigue"] = "racial_breath_fatigue",
  ["Spell: racial mindflay"] = "racial_mindflay", ["Racial mindflay fatigue"] = "racial_mindflay_fatigue",
  ["Spell: racial imbue"] = "racial_imbue", ["Racial imbue fatigue"] = "racial_imbue_fatigue",
  ["Spell: racial heraldry"] = "racial_heraldry", ["Racial heraldry fatigue"] = "racial_heraldry_fatigue",
  ["Spell: racial gallop"] = "racial_gallop",
  ["Spell: racial pyroclastic flow"] = "racial_pyroclastic_flow",
  ["Spell: racial innervate"] = "racial_innervate",
  ["Spell: mental aptitude"] = "racial_mental_aptitude",
  ["Spell: mind flay"] = "racial_mindflay",
  ["Spell: racial discorporate"] = "racial_discorporate",
  ["Spell: racial devour"] = "racial_devour",
  ["Spell: racial terror"] = "racial_terror",
  ["Spell: racial waterblast"] = "racial_waterblast",
  ["Spell: racial engulf"] = "racial_engulf",
  ["Spell: racial secrete"] = "racial_secrete",
  ["Spell: racial constrict"] = "racial_constrict",
  ["Spell: racial miasma"] = "racial_miasma",
  ["Spell: racial frigid"] = "racial_frigid",
  ["Spell: racial breath full"] = "racial_breath",
  ["Spell: racial pain aura"] = "racial_pain_aura", ["Racial pain aura fatigue"] = "racial_pain_aura_fatigue",
  ["Racial align fatigue"] = "racial_align_fatigue",
  ["Spell: racial alignment to fire"] = "racial_alignment_fire",
  ["Spell: racial alignment to air"] = "racial_alignment_air",
  ["Spell: racial alignment to water"] = "racial_alignment_water",
  ["Spell: racial alignment to earth"] = "racial_alignment_earth",
  ["Racial firering fatigue"] = "racial_firering_fatigue",
  ["Racial evaporate fatigue"] = "racial_evaporate_fatigue",
  ["Racial suffocate fatigue"] = "racial_suffocate_fatigue",
  ["Spell: racial liquify"] = "racial_liquify", ["Racial liquify fatigue"] = "racial_liquify_fatigue",
  ["Racial sweep fatigue"] = "racial_sweep_fatigue", ["Racial airdome fatigue"] = "racial_airdome_fatigue",
  ["Spell: racial lithify"] = "racial_lithify", ["Racial lithify fatigue"] = "racial_lithify_fatigue",
  ["Racial shelter fatigue"] = "racial_shelter_fatigue", ["Racial earthtremor fatigue"] = "racial_earthtremor_fatigue",
  ["Spell: dark embrace"] = "dark_embrace", ["Spell: commune"] = "commune",
  ["Spell: calm"] = "calm", ["Spell: awe"] = "calm", ["Spell: fear"] = "fear",
  ["Spell: poison"] = "poison", ["Spell: curse"] = "curse", ["Spell: virus"] = "virus",
  ["Spell: doom toxin"] = "doom_toxin", ["Spell: flash"] = "flash", ["Spell: weaken"] = "weaken",
  ["Spell: blindness"] = "blindness", ["Spell: scramble"] = "scramble", ["Spell: panic"] = "panic",
  ["Spell: faerie fire"] = "faerie_fire", ["Spell: plague"] = "plague", ["Spell: hand of god"] = "hand_of_god",
}

M.catalog_ids = {}
for _, id in pairs(M.lookup) do M.catalog_ids[id] = true end

local descriptions = { ["seems to be wavering"] = "wavering", ["for a tiny amount of time"] = "tiny",
  ["for a small amount of time"] = "small", ["for a while"] = "while", ["for a long time"] = "long",
  ["for a very long time"] = "very_long", ["for seemingly forever"] = "forever" }
local ranks = { wavering = 1, tiny = 2, small = 3, ["while"] = 4, long = 5, very_long = 6, forever = 7, continuous = 8 }

function M.duration(value)
  if value == nil then return nil end
  if type(value) == "number" then return value end
  local text = util.lower(value)
  if text == "continuous" or text == "continous" then return "continuous" end
  if descriptions[text] then return descriptions[text] end
  if text:find("for an unknown time", 1, true) then return 1 end
  local hours = text:match("for%s+([%d,]+)%s+hours?") or text:match("([%d,]+)%s+hours?")
  return hours and tonumber((hours:gsub(",", ""))) or nil
end

function M.minimum(values)
  local lowest_number, lowest_label, lowest_rank
  for index = 1, values.n or #values do
    local value = values[index]
    if value == nil then return nil end
    local number = tonumber(value)
    if number and (not lowest_number or number < lowest_number) then lowest_number = number
    elseif not number and ranks[value] and (not lowest_rank or ranks[value] < lowest_rank) then
      lowest_label, lowest_rank = value, ranks[value]
    end
  end
  return lowest_number or lowest_label or "continuous"
end

function M.normalize(payload)
  local result = { raw = {}, by_id = {} }
  if type(payload) ~= "table" then return result end
  for name, value in pairs(payload) do
    result.raw[name] = value
    local id = M.lookup[name]
    if id then
      if id == "ether_crash" then
        result.by_id[id] = tonumber(util.lower(value):match("by%s*(%d+)")) or M.duration(value) or true
      else
        result.by_id[id] = M.duration(value) or true
      end
    end
  end
  local sight = { result.by_id.detect_invis, result.by_id.infravision, result.by_id.detect_evil,
    result.by_id.detect_hidden, result.by_id.detect_magic, n = 5 }
  result.by_id.holy_sight = M.minimum(sight)
  if result.by_id.shadow_form then result.by_id.sneak = result.by_id.shadow_form end
  return result
end

return M
