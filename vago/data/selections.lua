local util = require("vago.core.util")
local M = {}

M.pantheon = {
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
M.kinetic = {
  { spell = "stunning weapon", id = "stunning_weapon", level = 51, sublevel = 500 },
  { spell = "distracting weapon", id = "distracting_weapon", level = 125, sublevel = 50 },
  { spell = "disabling weapon", id = "disabling_weapon", level = 125, sublevel = 100 },
  { spell = "restricting weapon", id = "restricting_weapon", level = 125, sublevel = 300 },
  { spell = "felling weapon", id = "felling_weapon", level = 125, sublevel = 400 },
  { spell = "conscious weapon", id = "conscious_weapon", level = 125, sublevel = 500 },
  { spell = "intelligent weapon", id = "intelligent_weapon", level = 125, sublevel = 800 },
}
M.high_magick = {
  { spell = "attenuation", id = "attenuation", level = 125, sublevel = 1 },
  { spell = "planar modulation", id = "planar_modulation", level = 125, sublevel = 1 },
  { spell = "arcana harvesting", id = "arcana_harvesting", level = 125, sublevel = 1 },
  { spell = "antimagic feedback", id = "antimagic_feedback", level = 125, sublevel = 1 },
  { spell = "brittle", id = "brittle", level = 125, sublevel = 1 },
  { spell = "sympathetic resonance", id = "sympathetic_resonance", level = 125, sublevel = 1 },
}
M.stratums = {
  { spell = "gale", id = "stratum_gale", level = 51, sublevel = 675 },
  { spell = "sleet", id = "stratum_sleet", level = 51, sublevel = 675 },
  { spell = "spring rain", id = "stratum_spring_rain", level = 51, sublevel = 675 },
  { spell = "cloudburst", id = "stratum_cloudburst", level = 51, sublevel = 675 },
  { spell = "hail storm", id = "stratum_hail_storm", level = 51, sublevel = 675 },
  { spell = "thunderhead", id = "stratum_thunderhead", level = 125, sublevel = 1 },
  { spell = "blizzard", id = "stratum_blizzard", level = 125, sublevel = 1 },
}

local function normalized(value)
  return util.lower(value):gsub("'", ""):gsub('"', ""):gsub("%s+", "")
end
function M.unlocked(spec, character)
  local level, sublevel = tonumber(character.level) or 0, tonumber(character.sublevel) or 0
  return level > spec.level or (level == spec.level and sublevel >= spec.sublevel)
end
function M.match(specs, input, aliases)
  local wanted = normalized(input)
  if aliases and aliases[wanted] then wanted = normalized(aliases[wanted]) end
  if wanted == "" then return nil, "missing" end
  local matches = {}
  for _, spec in ipairs(specs) do
    local name = normalized(spec.spell)
    if name == wanted then return spec end
    if name:find(wanted, 1, true) then matches[#matches + 1] = spec end
  end
  if #matches == 1 then return matches[1] end
  return nil, #matches > 1 and "ambiguous" or "unknown"
end
function M.parse_pair(specs, input)
  local one, one_reason = M.match(specs, input)
  if one then return { one } end
  local words, candidates = util.split_words(input), {}
  for split = 1, #words - 1 do
    local first = M.match(specs, table.concat(words, " ", 1, split))
    local second = M.match(specs, table.concat(words, " ", split + 1))
    if first and second then candidates[#candidates + 1] = { first, second } end
  end
  if #candidates == 1 then return candidates[1] end
  return nil, (#candidates > 1 or one_reason == "ambiguous") and "ambiguous" or "unknown"
end
function M.stratum_names(config, state)
  local configured = (config.preachup or {}).stratums or {}
  if #configured > 0 then
    if util.lower(configured[1]) == "off" then return {} end
    return configured
  end
  local names = {}
  for _, command in ipairs((config.preachup or {}).stratum_commands or {}) do
    local cleaned = util.lower(command):gsub("'", ""):gsub('"', "")
    local name = cleaned:match("stratum%s+(.+)$") or cleaned:match("cast%s+(.+)%s+stratum$")
    if name then names[#names + 1] = util.trim(name) end
  end
  if #names == 0 and tonumber(state.character.level) == 125 then return { "gale" } end
  return names
end
function M.stratum_commands(config, state)
  local commands = {}
  if state.affects.by_id.stratum_exhaust then return commands end
  local limit = tonumber(state.character.level) == 125 and tonumber(state.character.sublevel) >= 25 and 2 or 1
  local active = 0
  for _, spec in ipairs(M.stratums) do if state.affects.by_id[spec.id] then active = active + 1 end end
  for _, name in ipairs(M.stratum_names(config, state)) do
    if active + #commands >= limit then break end
    local spec = M.match(M.stratums, name)
    if spec and M.unlocked(spec, state.character) and not state.affects.by_id[spec.id] then
      commands[#commands + 1] = "cast stratum " .. spec.spell
    end
  end
  return commands
end
return M
