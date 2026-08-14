local util = require("vago.core.util")
local affects = require("vago.data.affects")
local catalog = require("vago.data.affect_status")
local M = {}

local bad_ids = {}
for _, entry in ipairs(catalog.debuffs) do bad_ids[entry.id] = true end

local function humanize(value)
  value = tostring(value or ""):gsub("^Spell:%s*", ""):gsub("^Exhausted Spell:%s*", "")
    :gsub("^Racial%s+", ""):gsub("_", " ")
  return value:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest:lower() end)
end

local descriptions = { very_long = "very long", continuous = "inf" }
local function display_value(value)
  if value == nil or value == false or value == "" then return "-" end
  if value == true then return "up" end
  return descriptions[value] or tostring(value):gsub("_", " ")
end

local function applicable(entry, character)
  local level, sublevel = tonumber(character.level) or 0, tonumber(character.sublevel) or 0
  if entry.lord and level ~= 125 then return false end
  if entry.advanced and level ~= 125 and sublevel <= 100 then return false end
  if entry.min_sublevel and sublevel < entry.min_sublevel then return false end
  return true
end

local function resolve(entry, state)
  local active = entry.vital and state.vitals[entry.vital] or (entry.id and state.affects.by_id[entry.id])
  local cooldown = entry.exhaust and state.affects.by_id[entry.exhaust]
  if active ~= nil and active ~= false and active ~= "" then return display_value(active), "active" end
  if cooldown ~= nil and cooldown ~= false then return "cd " .. display_value(cooldown), "cooldown" end
  return "-", "missing"
end

local function section(name, specs, state, used)
  local rows = {}
  for _, entry in ipairs(specs or {}) do
    if applicable(entry, state.character) then
      local value, condition = resolve(entry, state)
      if not ((entry.active_only or entry.exhaust_only) and condition == "missing") then
        rows[#rows + 1] = { label = entry.label, value = value, condition = condition, id = entry.id }
      end
      if entry.id then used[entry.id] = true end
      if entry.exhaust then used[entry.exhaust] = true end
    end
  end
  return #rows > 0 and { name = name, rows = rows } or nil
end

local pain_elemental_specs = {
  none = {
    { label = "Pain Aura", id = "racial_pain_aura", exhaust = "racial_pain_aura_fatigue" },
  },
  fire = {
    { label = "Fire Aura", id = "racial_fire_aura", exhaust = "racial_fire_aura_fatigue" },
    { label = "Firering", exhaust = "racial_firering_fatigue" },
  },
  air = {
    { label = "Evaporate", exhaust = "racial_evaporate_fatigue" },
    { label = "Suffocate", exhaust = "racial_suffocate_fatigue" },
  },
  water = {
    { label = "Liquify", id = "racial_liquify", exhaust = "racial_liquify_fatigue" },
    { label = "Sweep", exhaust = "racial_sweep_fatigue" },
    { label = "Airdome", exhaust = "racial_airdome_fatigue" },
  },
  earth = {
    { label = "Lithify", id = "racial_lithify", exhaust = "racial_lithify_fatigue" },
    { label = "Shelter", exhaust = "racial_shelter_fatigue" },
    { label = "Earthtremor", exhaust = "racial_earthtremor_fatigue" },
  },
}

local function pain_elemental_racials(state)
  local alignment
  for _, element in ipairs({ "fire", "air", "water", "earth" }) do
    if state.affects.by_id["racial_alignment_" .. element] then alignment = element; break end
  end
  local specs = { {
    label = "Alignment" .. (alignment and " - " .. humanize(alignment) or " - Off"),
    id = alignment and ("racial_alignment_" .. alignment) or nil,
    exhaust = "racial_align_fatigue",
  } }
  for _, entry in ipairs(pain_elemental_specs[alignment or "none"]) do specs[#specs + 1] = entry end
  return specs
end

function M.build(state)
  state = state or Vago.state
  local used, sections = {}, {}
  local core = {}
  local race, class = util.lower(state.character.race), state.character.class_key
  for _, entry in ipairs(catalog.core) do
    core[#core + 1] = entry
    if entry.id == "sanctuary" then
      if class == "paladin" then core[#core + 1] = { label = "Fervor", id = "fervor" }
      elseif race ~= "high elf" and race ~= "high-elf" then core[#core + 1] = { label = "Frenzy", id = "frenzy" } end
    end
  end

  sections[#sections + 1] = section("CORE", core, state, used)
  local class_section = section("CLASS - " .. humanize(class), catalog.classes[class], state, used)
  if class_section then sections[#sections + 1] = class_section end

  local race_specs = {}
  if catalog.dark_races[race] then race_specs[#race_specs + 1] = { label = "Dark Embrace", id = "dark_embrace" } end
  if race == "pain elemental" then
    for _, entry in ipairs(pain_elemental_racials(state)) do race_specs[#race_specs + 1] = entry end
  end
  for _, entry in ipairs(catalog.races[race] or {}) do race_specs[#race_specs + 1] = entry end
  local race_section = section("RACE - " .. humanize(race), race_specs, state, used)
  if race_section then sections[#sections + 1] = race_section end

  local warnings = {}
  for _, entry in ipairs(catalog.debuffs) do
    used[entry.id] = true
    local value = state.affects.by_id[entry.id]
    if value ~= nil and value ~= false then
      warnings[#warnings + 1] = { label = entry.label, value = display_value(value), condition = "warning", id = entry.id }
    end
  end
  if #warnings > 0 then sections[#sections + 1] = { name = "ACTIVE WARNINGS", rows = warnings } end

  local other = {}
  for id, value in pairs(state.affects.by_id or {}) do
    local label = catalog.other_active[id]
    if value ~= nil and value ~= false and catalog.layout_ids[id] and affects.catalog_ids[id] and
        not used[id] and not bad_ids[id] and
        not id:match("_exhaust$") and not id:match("_fatigue$") then
      other[#other + 1] = { label = label or humanize(id), value = display_value(value), condition = "active", id = id }
      used[id] = true
    end
  end
  table.sort(other, function(left, right) return left.label < right.label end)
  if #other > 0 then sections[#sections + 1] = { name = "OTHER ACTIVE", rows = other } end
  return sections
end

local function fit(text, maximum)
  text = tostring(text)
  if #text <= maximum then return text end
  return maximum > 3 and (text:sub(1, maximum - 3) .. "...") or text:sub(1, maximum)
end

function M.cell(row, width)
  width = math.max(tonumber(width) or 34, 20)
  local value = fit(row.value, 10)
  local label = fit(row.label, width - #value - 4)
  local dots = math.max(2, width - #label - #value - 2)
  return fit(label .. " " .. string.rep(".", dots) .. " " .. value, width)
end

function M.render(state, options)
  state, options = state or Vago.state, options or {}
  local config = (Vago.config.ui or {})
  local columns = math.max(1, math.min(tonumber(options.columns or config.affect_columns) or 2, 3))
  local width = math.max(tonumber(options.width or config.affect_width) or 34, 20)
  local style, lines = rune.style, {}
  local identity = (state.character.class ~= "" and state.character.class or humanize(state.character.class_key)) ..
    " / " .. (state.character.race ~= "" and state.character.race or "Unknown race")
  lines[#lines + 1] = style.bold(style.cyan("AFFECTS - " .. identity))
  lines[#lines + 1] = style.gray("green=active  yellow=cooldown  red=missing/harmful")
  for _, group in ipairs(M.build(state)) do
    lines[#lines + 1] = style.bold(style.cyan(group.name))
    local cells = {}
    for _, row in ipairs(group.rows) do
      local cell = M.cell(row, width)
      if row.condition == "active" then cell = style.green(cell)
      elseif row.condition == "cooldown" then cell = style.yellow(cell)
      else cell = style.red(cell) end
      cells[#cells + 1] = cell
    end
    for index = 1, #cells, columns do
      local row = {}
      for column = 0, columns - 1 do if cells[index + column] then row[#row + 1] = cells[index + column] end end
      lines[#lines + 1] = "  " .. table.concat(row, "  ")
    end
  end
  return lines
end

function M.show(state, options)
  for _, line in ipairs(M.render(state, options)) do rune.echo(line) end
end

return M
