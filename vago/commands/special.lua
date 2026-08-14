local util = require("vago.core.util")
local selections = require("vago.data.selections")
local M = {}

M._now = function() return os.time() end

function M.is_mday()
  local settings = Vago.config.mday or {}
  local difference = tonumber(settings.timezone_difference) or 0
  return os.date('%d', M._now() - (difference * 3600)) == '06'
end

local function echo(label, value, color) rune.echo((color or rune.style.cyan)(label .. ":") .. " " .. tostring(value)) end
local function active(spec) return Vago.state.affects.by_id[spec.id] or Vago.state.affects.by_id[spec.id .. "_exhaust"] end
local function choose(args, class, specs, path, options)
  options, args = options or {}, util.trim(args)
  if args == "" or util.lower(args) == "show" then
    local current = Vago.config.get(path)
    if type(current) == "table" then current = table.concat(current, ", ") end
    echo(options.label, current ~= "" and current or "not set")
    if util.lower(args) == "show" then
      local available = {}
      for _, spec in ipairs(specs) do if selections.unlocked(spec, Vago.state.character) then available[#available + 1] = spec.spell end end
      echo("Available", #available > 0 and table.concat(available, ", ") or "none")
    end
    return true
  end
  if Vago.state.character.class_key ~= class then echo(options.label, "wrong class", rune.style.red); return false end
  if util.lower(args) == "clear" then
    Vago.config.set(path, options.off and { "off" } or options.list and {} or "")
    echo(options.label, "cleared"); return true
  end
  local picked, reason
  if options.pair then picked, reason = selections.parse_pair(specs, args)
  else local spec; spec, reason = selections.match(specs, args, options.aliases); picked = spec and { spec } end
  if not picked then echo(options.label, reason .. " selection", rune.style.red); return false end
  if #picked > (options.limit and options.limit() or 1) then echo(options.label, "too many selections", rune.style.red); return false end
  if #picked == 2 and picked[1].id == picked[2].id then echo(options.label, "duplicate selection", rune.style.red); return false end
  for _, spec in ipairs(picked) do
    if not selections.unlocked(spec, Vago.state.character) then echo(options.label, "not unlocked: " .. spec.spell, rune.style.red); return false end
    if active(spec) or (options.global_exhaust and Vago.state.affects.by_id[options.global_exhaust]) then
      echo(options.label, "active or exhausted: " .. spec.spell, rune.style.red); return false
    end
  end
  local values = {}; for _, spec in ipairs(picked) do values[#values + 1] = spec.spell end
  Vago.config.set(path, options.list and values or values[1]); echo(options.label, "set to " .. table.concat(values, ", "))
  return true
end
function M.pantheon(args) return choose(args, "cleric", selections.pantheon, "preachup.cleric_spell",
  { label = "Pantheon", aliases = { gc = "glorious conquest" } }) end
function M.kinetic(args) return choose(args, "psionicist", selections.kinetic, "preachup.kinetic_enhancers",
  { label = "Kinetic", pair = true, list = true, limit = function() return Vago.state.character.level == 125 and 2 or 1 end }) end
function M.high_magick(args) return choose(args, "mage", selections.high_magick, "maintenance.high_magick_spell",
  { label = "High Magick" }) end
function M.stratum(args) return choose(args, "stormlord", selections.stratums, "preachup.stratums",
  { label = "Stratum", pair = true, list = true, off = true, global_exhaust = "stratum_exhaust",
    limit = function() return Vago.state.character.level == 125 and Vago.state.character.sublevel >= 25 and 2 or 1 end }) end

local function sequence(commands, key)
  local steps = {}; for _, command in ipairs(commands) do steps[#steps + 1] = { command = command, allow_suppressed = true } end
  return Vago.actions.submit_sequence(steps, { key = key, priority = 130, allow_suppressed = true })
end
local function safe_command(value)
  value = util.trim(value)
  if value == "" then return nil end
  if value:find("[;%c]") or not value:match("^[%w%s'%-+]+$") then return false end
  return value
end
function M.flash(args)
  local optional = safe_command(args)
  if optional == false then echo("Flash", "invalid optional command", rune.style.red); return false end
  local commands = {}; if optional then commands[#commands + 1] = optional end
  for _, command in ipairs({ "quicken 9", "cast flash", "cast flash", "quicken off" }) do commands[#commands + 1] = command end
  return sequence(commands, "special:flash")
end
local directions = { n = "north", s = "south", e = "east", w = "west", u = "up", d = "down",
  north = "north", south = "south", east = "east", west = "west", up = "up", down = "down" }
function M.flash_request(direction)
  direction = directions[util.lower(direction)]
  if not direction or not M.is_mday() then return false end

  local state = Vago.state
  if state.character.level ~= 125 or
      (state.character.class_key ~= 'sorcerer' and state.character.class_key ~= 'wizard') or
      (tonumber(state.character.armor) or 0) > -2000 or
      (tonumber(state.vitals.hp) or 0) < 10000 then return false end

  local self_name = util.lower(state.character.name)
  for _, member in ipairs(state.group.members or {}) do
    if util.lower(member.name) ~= self_name and
        (member.class_key == 'sorcerer' or member.class_key == 'wizard') and
        (tonumber(member.hp) or 0) > (tonumber(state.vitals.hp) or 0) then return false end
  end

  return sequence({ direction, 'quicken 9', 'cast flash', 'cast flash', 'quicken off' }, 'leader:flash')
end

function M.speedwalk(args)
  local steps = {}
  for token in util.lower(args):gmatch("[^,%s]+") do
    local count, direction = token:match("^(%d+)(%a+)$")
    if not direction then count, direction = 1, token end
    count, direction = tonumber(count), directions[direction]
    if not count or count < 1 or not direction or #steps + count > 200 then
      echo("Speedwalk", "invalid route or over 200 moves", rune.style.red); return false
    end
    for _ = 1, count do steps[#steps + 1] = direction end
  end
  if #steps == 0 then echo("Speedwalk", "route required", rune.style.red); return false end
  return sequence(steps, "special:speedwalk")
end
function M.missing()
  return Vago.actions.submit_sequence({ "look" }, { key = "special:missing", priority = 130, allow_suppressed = true,
    on_success = function() Vago.automation.group_ops.report_missing() end })
end
local function veil_maximum()
  local level, sublevel = Vago.state.character.level, Vago.state.character.sublevel
  if level < 51 then return 0 elseif level == 51 then
    if sublevel < 675 then return 0 elseif sublevel < 800 then return 2 else return 3 end
  elseif level == 125 then
    if sublevel < 100 then return 3 elseif sublevel < 300 then return 4 elseif sublevel < 800 then return 5 else return 8 end
  end
  return 8
end
function M.veil_max()
  if Vago.state.character.class_key ~= "bladedancer" then return false end
  if Vago.state.affects.by_id.veil_of_blades_exhaust then echo("Veil", "still exhausted", rune.style.red); return false end
  local maximum, depth = veil_maximum(), tonumber(Vago.state.vitals.trance_depth) or 0
  if maximum == 0 then return false end
  local commands = {}
  if not Vago.state.affects.by_id.veil_of_blades then commands[#commands + 1] = "stance veil of blades" end
  if depth == 0 then commands[#commands + 1] = "bladetrance enter"; depth = 1 end
  for _ = depth + 1, maximum do commands[#commands + 1] = "bladetrance deepen" end
  return #commands == 0 or sequence(commands, "special:veil-max")
end
function M.inspire(report)
  if Vago.state.character.class_key ~= "bladedancer" or Vago.state.character.level < 51 then return false end
  local exhaust = Vago.state.affects.by_id.inspiring_dance_exhaust
  if exhaust then
    if report then return Vago.actions.submit({ command = "gtell Inspire is still exhausted for " .. tostring(exhaust) ..
      " ticks", key = "leader:inspire-exhaust", priority = 130, allow_suppressed = true }) end
    echo("Inspire", "still exhausted for " .. tostring(exhaust) .. " ticks", rune.style.red)
    return false
  end
  if Vago.state.affects.by_id.inspiring_dance then return true end
  local commands = {}
  if Vago.config.preachup.mday ~= false and Vago.state.affects.by_id.bladetrance then commands[#commands + 1] = "bladetrance break" end
  commands[#commands + 1] = "stance inspiring dance"
  return sequence(commands, report and "leader:inspire" or "special:inspire")
end
function M.setup()
  local leader = Vago.commands.leader
  leader.register_pattern('^(%a)/flash$', function(_, _, _, captures)
    return M.flash_request(captures[1])
  end)
  leader.register_pattern('^flash (%a+)$', function(_, _, _, captures)
    return M.flash_request(captures[1])
  end)
  leader.register_pattern('^flash (%a+) pl$', function(_, _, _, captures)
    return M.flash_request(captures[1])
  end)
  local function alias(name, handler) rune.alias.exact(name, handler, { group = "vago", name = "vago-special-" .. name }) end
  alias("panth", M.pantheon); alias("pantheon", M.pantheon); alias("kin", M.kinetic)
  alias("hm", M.high_magick); alias("highmagick", M.high_magick); alias("stratum", M.stratum)
  alias("pri", function() return Vago.actions.submit({ command = "filter +roomindiv", key = "special:roomindiv", allow_suppressed = true }) end)
  alias("mri", function() return Vago.actions.submit({ command = "filter -roomindiv", key = "special:roomindiv", allow_suppressed = true }) end)
  alias("flash", M.flash); alias("missing", M.missing); alias("sw", M.speedwalk); alias("speedwalk", M.speedwalk)
  alias("veil max", M.veil_max); alias("inspire", function() return M.inspire(false) end)
  Vago.commands.leader.register_phrase("inspire", function() return M.inspire(true) end)
end
return M
