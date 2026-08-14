local util = require("vago.core.util")
local selections = require("vago.data.selections")
local M = { last_alignment_warning = 0 }

M._now = function() return os.time() end

local pantheon = {
  { spell = "glorious conquest", id = "glorious_conquest", level = 51, sublevel = 100 },
  { spell = "hallowed nimbus", id = "hallowed_nimbus", level = 51, sublevel = 150 },
  { spell = "artificer blessing", id = "artificer_blessing", level = 51, sublevel = 200 },
  { spell = "unholy rampage", id = "unholy_rampage", level = 51, sublevel = 250 },
  { spell = "sylvan benediction", id = "sylvan_benediction", level = 51, sublevel = 300 },
  { spell = "grim harvest", id = "grim_harvest", level = 51, sublevel = 375 },
  { spell = "discordia", id = "discordia", level = 51, sublevel = 500 },
  { spell = "divine grace", id = "divine_grace", level = 125, sublevel = 1 },
  { spell = "protective vigil", id = "protective_vigil", level = 125, sublevel = 50 },
  { spell = "divine adjutant", id = "divine_adjutant", level = 125, sublevel = 100 },
}
local high_magicks = {
  attenuation = "attenuation", ["planar modulation"] = "planar_modulation",
  ["arcana harvesting"] = "arcana_harvesting", ["antimagic feedback"] = "antimagic_feedback",
  brittle = "brittle", ["sympathetic resonance"] = "sympathetic_resonance",
}
local kinetic = {
  { spell = "stunning weapon", id = "stunning_weapon", level = 51, sublevel = 500 },
  { spell = "distracting weapon", id = "distracting_weapon", level = 125, sublevel = 50 },
  { spell = "disabling weapon", id = "disabling_weapon", level = 125, sublevel = 100 },
  { spell = "restricting weapon", id = "restricting_weapon", level = 125, sublevel = 300 },
  { spell = "felling weapon", id = "felling_weapon", level = 125, sublevel = 400 },
  { spell = "conscious weapon", id = "conscious_weapon", level = 125, sublevel = 500 },
  { spell = "intelligent weapon", id = "intelligent_weapon", level = 125, sublevel = 800 },
}

local function active(state, id) return state.affects.by_id[id] ~= nil end

local function grouped(state)
  return state.group and state.group.leader ~= "" and #(state.group.members or {}) > 1
end

local function group_has_class(state, wanted)
  for _, member in ipairs(state.group.members or {}) do
    if wanted[member.class_key or util.lower(member.class)] then return true end
  end
  return false
end

local function is_group_leader(state)
  return util.lower(state.group.leader) ~= "" and
    util.lower(state.group.leader) == util.lower(state.character.name)
end

local function rescue_listed(config)
  if not config.automation.autorescue then return false end
  for _, enabled in pairs(config.rescue.list or {}) do if enabled then return true end end
  return false
end

local function action(command, affect, options)
  options = options or {}
  return {
    command = command,
    key = "maintenance:" .. (affect or command:gsub("%s+", "_")),
    cooldown = options.cooldown or 30,
    priority = options.priority or 42,
    expected_lag = options.lag or 1,
    allow_suppressed = options.allow_suppressed,
  }
end

local function missing(command, affect, exhaust, options, state)
  if active(state, affect) or (exhaust and active(state, exhaust)) then return nil end
  return action(command, affect, options)
end

local function foci_ready(state)
  local value = state.affects.by_id.foci
  if value == nil then return false end
  local number = tonumber(value)
  return number == nil or number > 1
end

local function normalized_spell(value)
  return util.lower(value):gsub("['\"]", ""):gsub("%s+", " ")
end

local function unlocked(spec, level, sublevel)
  return level > spec.level or (level == spec.level and sublevel >= spec.sublevel)
end

local function any_active(state, specs)
  for _, spec in ipairs(specs) do if active(state, spec.id) then return true end end
  return false
end

function M.next_wake(state, config)
  if (config.maintenance or {}).wake_when_recovered == false or not state.session.connected or
      state.combat.active or (state.recovery and state.recovery.active) then return nil end
  local position = util.lower(state.vitals.position)
  if position ~= "sleep" and position ~= "sleeping" then return nil end
  local vitals = state.vitals
  if vitals.maxhp <= 0 or vitals.maxmana <= 0 or vitals.maxmove <= 0 or
      vitals.hp < vitals.maxhp or vitals.mana < vitals.maxmana or vitals.move < vitals.maxmove or
      not active(state, "foci") or (state.room.safe and not grouped(state)) then return nil end
  return action("stand", "wake_recovered", { priority = 65, cooldown = 30, allow_suppressed = true })
end

function M.next_frenzy(state, config)
  if state.combat.active or not state.can_automate() or rescue_listed(config) then return nil end
  local character = state.character
  local class, race = character.class_key, util.lower(character.race)
  local level, sublevel = tonumber(character.level) or 0, tonumber(character.sublevel) or 0
  local level_eligible = active(state, "fortitude") and (level > 51 or sublevel > 41)
  local healer_eligible = level >= 21 and (class == "cleric" or class == "druid" or class == "vizier")

  if class == "paladin" then
    local oath = util.lower(state.vitals.oath)
    if oath == "" then oath = util.lower((config.preachup or {}).paladin_oath) end
    local can_fervor = oath ~= "" and oath ~= "creation" and oath ~= "peace"
    if not can_fervor or not level_eligible then return nil end
    if not active(state, "fervor") then
      return action("cast fervor", "fervor", { priority = 47 })
    end
    if oath == "destruction" and config.automation.autofrenzy and race ~= "high elf" and
        not active(state, "frenzy") then
      return action("cast frenzy", "frenzy", { priority = 46 })
    end
    return nil
  end

  if not config.automation.autofrenzy or class == "berserker" or race == "high elf" or
      not (level_eligible or healer_eligible) or active(state, "frenzy") then return nil end
  return action("cast frenzy", "frenzy", { priority = 46 })
end

local function stratum_action(state, config)
  if active(state, "solitude") or state.mana_percent() <= 0.50 then return nil end
  for _, command in ipairs(selections.stratum_commands(config, state)) do
    local words = util.lower(command):gsub("['\"]", "")
    local name = words:match("stratum%s+(.+)$") or words:match("cast%s+(.+)%s+stratum$")
    local id = name and ("stratum_" .. name:gsub("%s+", "_")) or nil
    if not id or not active(state, id) then return action(command, id or words) end
  end
end

local function pantheon_action(state, config, level, sublevel)
  local selected = normalized_spell((config.preachup or {}).cleric_spell)
  if selected == "" or any_active(state, pantheon) then return nil end
  if selected == "gc" then selected = "glorious conquest" end
  for _, spec in ipairs(pantheon) do
    if selected == spec.spell and unlocked(spec, level, sublevel) then
      return action("cast '" .. spec.spell .. "'", spec.id)
    end
  end
end

local function high_magick_action(state, config, level)
  if level ~= 125 then return nil end
  for _, id in pairs(high_magicks) do if active(state, id) then return nil end end
  local selected = normalized_spell((config.maintenance or {}).high_magick_spell)
  local id = high_magicks[selected]
  if id then return action("cast '" .. selected .. "'", id) end
end

local function kinetic_action(state, config, level, sublevel)
  if level < 51 or (level == 51 and sublevel < 500) or state.vitals.mana < 5000 then return nil end
  local count = 0
  for _, spec in ipairs(kinetic) do if active(state, spec.id) then count = count + 1 end end
  if count >= (level == 51 and 1 or 2) then return nil end
  for _, configured in ipairs((config.preachup or {}).kinetic_enhancers or {}) do
    local selected = normalized_spell(type(configured) == "table" and configured.spell or configured)
    for _, spec in ipairs(kinetic) do
      if selected == spec.spell and unlocked(spec, level, sublevel) and
          not active(state, spec.id) and not active(state, spec.id .. "_exhaust") then
        return action("cast '" .. spec.spell .. "'", spec.id, { cooldown = 5 })
      end
    end
  end
end

function M.next_class_buff(state, config)
  if not config.automation.autobuff or state.combat.active or not state.can_automate() or
      not grouped(state) or not foci_ready(state) then return nil end

  local class = state.character.class_key
  local level, sublevel = tonumber(state.character.level) or 0, tonumber(state.character.sublevel) or 0
  local vitals = state.vitals

  if class == "sorcerer" then
    if level >= 51 then
      local candidate = missing("cast 'death shroud'", "death_shroud", nil, nil, state)
      if candidate then return candidate end
    end
    if level == 125 and sublevel >= 200 then
      local candidate = missing("cast 'vile philosophy'", "vile_philosophy", nil, nil, state)
      if candidate then return candidate end
    end
    if vitals.maxmana > 5000 then
      local candidate = missing("cast mystical", "mystical_barrier", nil, nil, state)
      if candidate then return candidate end
    end
    local minimum_moves = group_has_class(state, { paladin = true, pal = true }) and 20000 or 2000
    if level == 125 and not active(state, "unholy_bargain_exhaust") and vitals.hp >= vitals.maxhp and
        vitals.move > minimum_moves and vitals.mana < vitals.maxmana - 1000 and not is_group_leader(state) then
      return action("cast 'unholy bargain'", "unholy_bargain", { cooldown = 30 })
    end
  elseif class == "wizard" then
    if level == 125 then
      local candidate = missing("cast 'ether link'", "ether_link", "ether_link_exhaust", nil, state)
      if candidate then return candidate end
      candidate = missing("cast 'ether warp'", "ether_warp", "ether_warp_exhaust", nil, state)
      if candidate then return candidate end
    end
    if vitals.maxmana > 5000 then return missing("cast mystical", "mystical_barrier", nil, nil, state) end
  elseif class == "mage" then
    if vitals.maxmana > 5000 then
      local candidate = missing("cast mystical", "mystical_barrier", nil, nil, state)
      if candidate then return candidate end
    end
    return high_magick_action(state, config, level)
  elseif class == "necromancer" then
    if vitals.maxmana > 5000 then
      local candidate = missing("cast mystical", "mystical_barrier", nil, nil, state)
      if candidate then return candidate end
    end
    if ((level >= 40 and level <= 51) or level == 125) and vitals.mana >= 500 then
      return missing("cast 'tombstone'", "tombstone", "tombstone_exhaust", nil, state)
    end
  elseif class == "stormlord" then
    return stratum_action(state, config)
  elseif class == "black_circle_initiate" then
    if level == 125 then
      local candidate = missing("cast 'kahbyss insight'", "kahbyss_insight", "kahbyss_insight_exhaust", nil, state)
      if candidate then return candidate end
      return missing("cast 'sense weakness'", "sense_weakness", "sense_weakness_exhaust", nil, state)
    elseif level == 51 and sublevel > 250 then
      return missing("cast 'sense weakness'", "sense_weakness", "sense_weakness_exhaust", nil, state)
    end
  elseif class == "bodyguard" and vitals.move > 1000 then
    return missing("alertness", "alertness", nil, nil, state)
  elseif class == "monk" and level == 125 then
    local candidate = missing("cast 'stone fist'", "stone_fist", nil, nil, state)
    if candidate then return candidate end
    if sublevel >= 200 and vitals.inner_qi >= 5 then
      return missing("cast 'flow like water'", "flow_like_water", "flow_like_water_exhaust", nil, state)
    end
  elseif class == "shadowfist" then
    if level == 51 and sublevel > 100 then
      return missing("cast 'dagger hand'", "dagger_hand", nil, nil, state)
    elseif level == 125 then
      local candidate = missing("cast 'stone fist'", "stone_fist", nil, nil, state)
      if candidate then return candidate end
      if sublevel >= 200 and vitals.inner_qi >= 5 then
        return missing("cast 'burning fury'", "burning_fury", "burning_fury_exhaust", nil, state)
      end
    end
  elseif class == "psionicist" then
    if level == 125 then
      if vitals.mana > 1000 then
        local candidate = missing("cast 'illusory shield'", "illusory_shield", nil, nil, state)
        if candidate then return candidate end
      end
      if vitals.mana > 10000 then
        local candidate = missing("cast 'kinetic chain'", "kinetic_chain", "kinetic_chain_exhaust", nil, state)
        if candidate then return candidate end
      end
      if sublevel > 200 and vitals.mana > 1000 then
        local candidate = missing("cast gravitas", "gravitas", nil, nil, state)
        if candidate then return candidate end
      end
    end
    return kinetic_action(state, config, level, sublevel)
  elseif class == "mindbender" and level == 125 and vitals.mana > 1000 then
    local candidate = missing("cast 'illusory shield'", "illusory_shield", nil, nil, state)
    if candidate then return candidate end
    return missing("cast 'hive mind'", "hive_mind", nil, nil, state)
  elseif class == "fury" and level >= 51 and vitals.mana > 250 then
    return missing("cast wildmind", "wildmind", nil, nil, state)
  elseif class == "druid" and level == 125 then
    return missing("cast 'sidereal reflections'", "sidereal_reflections", nil, nil, state)
  elseif class == "cleric" then
    return pantheon_action(state, config, level, sublevel)
  elseif class == "priest" then
    if (level == 125 or (level == 51 and sublevel > 250)) and vitals.maxhp < 10000 and
        not active(state, "intervention") and not active(state, "intervention_exhaust") then
      return missing("cast intervention", "intervention", "intervention_exhaust", nil, state)
    end
  elseif class == "paladin" then
    local oath = util.lower(state.vitals.oath)
    if oath == "" then oath = util.lower((config.preachup or {}).paladin_oath) end
    if oath ~= "" and config.automation.autorescue then
      if level == 51 and sublevel >= 250 and not active(state, "joined_boon") and not active(state, "heroic_boon") then
        return action("cast 'joined boon'", "joined_boon")
      elseif level == 125 and not active(state, "shared_boon") and not active(state, "valorous_boon") and
          not active(state, "final_boon") then
        return action("cast 'shared boon'", "shared_boon")
      end
    end
    local prayer = util.trim((config.preachup or {}).prayer)
    if prayer ~= "" and not active(state, "prayer") then
      return action("cast prayer '" .. prayer .. "'", "prayer")
    end
    if oath == "war" and (level == 125 or sublevel > 101) and not active(state, "holy_zeal") then
      return action("cast 'holy zeal'", "holy_zeal")
    end
  end
end

local function alignment_warning(state, config)
  local settings = config.maintenance or {}
  if settings.alignment_warning == false or not grouped(state) or is_group_leader(state) or
      (tonumber(state.character.level) or 0) < 51 then return end
  local evil_classes = { sorcerer = true, shadowfist = true }
  local evil_races = { demonseed = true, illithid = true, tokoloshe = true, tanarukk = true }
  if evil_classes[state.character.class_key] or evil_races[util.lower(state.character.race)] then return end
  local threshold = tonumber(settings.alignment_threshold) or 750
  if (tonumber(state.character.alignment) or 0) >= threshold then return end
  local now = M._now()
  if now - M.last_alignment_warning < (tonumber(settings.warning_cooldown) or 600) then return end
  M.last_alignment_warning = now
  if rune and rune.echo then
    rune.echo(rune.style.red("Alignment warning:") .. " " .. tostring(state.character.alignment) ..
      " (automatic absolve is intentionally disabled)")
  end
end

function M.next_action(state, config)
  return M.next_wake(state, config) or M.next_frenzy(state, config) or M.next_class_buff(state, config)
end

function M.process()
  alignment_warning(Vago.state, Vago.config)
  local wake = M.next_wake(Vago.state, Vago.config)
  if wake then
    local accepted = Vago.actions.submit(wake)
    if accepted then return true end
  end
  local frenzy = M.next_frenzy(Vago.state, Vago.config)
  if frenzy then
    local accepted = Vago.actions.submit(frenzy)
    if accepted then return true end
  end
  local class_buff = M.next_class_buff(Vago.state, Vago.config)
  if not class_buff then return false end
  return Vago.actions.submit(class_buff)
end

return M
