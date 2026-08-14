local util = require("vago.core.util")
local M = {}

local tank_classes = {
  paladin = true, bladedancer = true, warrior = true, ripper = true,
  bodyguard = true, monk = true, shadowfist = true, ranger = true,
}

local function echo(text, color)
  color = color or rune.style.white
  rune.echo(rune.style.cyan("AutoRescue:") .. " " .. color(text))
end

local function save() Vago.config.save() end

local function display_name(name)
  local member = Vago.state.group.by_name[util.lower(name)]
  return member and member.name or util.name(name)
end

local function active_names()
  local names = {}
  for name, enabled in pairs(Vago.config.rescue.list or {}) do
    if enabled then names[#names + 1] = display_name(name) end
  end
  table.sort(names, function(a, b) return util.lower(a) < util.lower(b) end)
  return names
end

local function announce(text)
  if Vago.config.rescue.echo or not Vago.state.session.connected then echo(text); return end
  Vago.actions.submit({ command = "gtell AutoRescue: " .. text, key = "autorescue:announce",
    priority = 120, expected_lag = 0.25, allow_suppressed = true })
end

local function usable(member)
  return member.name ~= "" and util.lower(member.name) ~= "someone" and
    util.lower(member.name) ~= util.lower(Vago.state.character.name) and
    not tostring(member.level or ""):find("Mob", 1, true)
end

local function replace_list(predicate)
  local list, excluded = {}, {}
  for _, member in ipairs(Vago.state.group.members) do
    if usable(member) then
      if predicate(member) then list[util.lower(member.name)] = true
      else excluded[#excluded + 1] = member.name end
    end
  end
  Vago.config.rescue.list = list
  save()
  return active_names(), excluded
end

function M.populate_all()
  return replace_list(function(member) return member.class_key ~= "paladin" end)
end

function M.populate_small(maxhp)
  maxhp = tonumber(maxhp) or Vago.config.rescue.small_hp or 2000
  Vago.config.rescue.small_hp = maxhp
  return replace_list(function(member) return member.class_key ~= "paladin" and member.maxhp < maxhp end)
end

function M.populate_auto()
  local level = tonumber(Vago.state.character.level) or 0
  return replace_list(function(member)
    if level == 125 and tank_classes[member.class_key] then return false end
    local member_level = tonumber(tostring(member.level or ""):match("%d+")) or 0
    if level == 51 then
      if member.class_key == "paladin" and member_level >= 250 then return false end
      if tank_classes[member.class_key] and member.class_key ~= "paladin" and member.maxhp > 2500 then return false end
    end
    if member.class_key ~= "berserker" and member.maxhp > 50000 then return false end
    return true
  end)
end

function M.show()
  local names = active_names()
  if #names == 0 then echo("Rescue list is empty", rune.style.gray); return names end
  announce("Rescue list: " .. table.concat(names, " | "))
  return names
end

function M.status()
  local enabled = Vago.config.automation.autorescue
  echo("Status " .. (enabled and rune.style.green("ON") or rune.style.red("OFF")) ..
    rune.style.white(" | targets " .. #active_names() .. " | rescue when attacked"))
  if Vago.config.rescue.monitor_enabled then
    echo("Monitor " .. rune.style.green("ON") .. " | " ..
      rune.style.yellow(Vago.state.vitals.monitor ~= "" and Vago.state.vitals.monitor or "not set") ..
      " below " .. math.floor((Vago.config.rescue.monitor_threshold or 0.25) * 100) .. "%")
  end
end

function M.help()
  local yellow, gray = rune.style.yellow, rune.style.gray
  rune.echo(rune.style.bold(rune.style.cyan("AutoRescue — ar <command> [argument]")))
  local commands = {
    { "ar on|off", "Rescue listed groupmates as soon as they are attacked." },
    { "ar add <name>", "Add one player to the rescue list." },
    { "ar remove <name>", "Remove one player from the rescue list." },
    { "ar all", "Add all groupmates except yourself, mobs, and Paladins." },
    { "ar auto", "Add vulnerable groupmates; exclude tanks, Paladins, and mutants." },
    { "ar small [maxhp]", "Add non-Paladins below max HP (default 2000)." },
    { "ar mon", "Toggle one-time monitor rescue (for gear rooms)." },
    { "ar mon <1-99>", "Set monitor rescue HP (currently " ..
        math.floor((Vago.config.rescue.monitor_threshold or 0.25) * 100) .. "%)." },
    { "ar echo", "Toggle local messages versus group-tell announcements." },
    { "ar show", "Show or announce the current rescue list." },
    { "ar clear", "Clear the rescue list." },
  }
  for _, item in ipairs(commands) do rune.echo("  " .. yellow(item[1]) .. "  " .. gray(item[2])) end
end

local function add(name)
  name = util.trim(name)
  if name == "" then echo("Specify a player to add", rune.style.red); return false end
  if util.lower(name) == "someone" or util.lower(name) == util.lower(Vago.state.character.name) then
    echo("Cannot add " .. display_name(name), rune.style.red); return false
  end
  local key = util.lower(name)
  if Vago.config.rescue.list[key] then echo(display_name(name) .. " is already on the list", rune.style.yellow); return false end
  Vago.config.rescue.list[key] = true; save(); announce(display_name(name) .. " added"); return true
end

local function remove(name)
  name = util.trim(name)
  if name == "" then echo("Specify a player to remove", rune.style.red); return false end
  local key = util.lower(name)
  if not Vago.config.rescue.list[key] then echo(display_name(name) .. " is not on the list", rune.style.yellow); return false end
  Vago.config.rescue.list[key] = nil; save(); announce(display_name(name) .. " removed"); return true
end

function M.handle(args)
  args = util.trim(args)
  local command, argument = args:match("^(%S+)%s*(.*)$")
  command = util.lower(command)
  if command == "on" or command == "off" then
    Vago.config.set("automation.autorescue", command == "on")
    announce("Autorescue " .. command:upper())
  elseif command == "add" then add(argument)
  elseif command == "remove" then remove(argument)
  elseif command == "all" then
    local names, excluded = M.populate_all()
    announce(#names .. " groupmates added" .. (#excluded > 0 and ("; excluded " .. table.concat(excluded, ", ")) or ""))
  elseif command == "auto" then
    local names, excluded = M.populate_auto()
    announce(#names .. " vulnerable groupmates added" .. (#excluded > 0 and ("; excluded " .. table.concat(excluded, ", ")) or ""))
  elseif command == "small" then
    local hp = argument == "" and (Vago.config.rescue.small_hp or 2000) or tonumber(argument)
    if not hp or hp <= 0 then echo("Small max HP must be greater than zero", rune.style.red); M.status(); return end
    local names, excluded = M.populate_small(hp)
    announce(#names .. " groupmates below " .. hp .. " max HP added" ..
      (#excluded > 0 and ("; excluded " .. table.concat(excluded, ", ")) or ""))
  elseif command == "echo" then
    Vago.config.set("rescue.echo", not Vago.config.rescue.echo)
    echo("Echo mode " .. (Vago.config.rescue.echo and rune.style.green("ON — local output") or
      rune.style.yellow("OFF — group tells")))
  elseif command == "mon" then
    if argument ~= "" then
      local percent = tonumber(argument)
      if not percent or percent <= 0 or percent >= 100 then
        echo("Monitor HP percentage must be between 1 and 99", rune.style.red); M.status(); return
      end
      Vago.config.set("rescue.monitor_threshold", percent / 100)
      echo("Monitor rescue threshold set to " .. rune.style.yellow(tostring(percent) .. "%"))
    elseif Vago.state.vitals.monitor == "" then
      echo("No monitor target is set; use AVATAR's monitor command first", rune.style.red)
    else
      Vago.config.set("rescue.monitor_enabled", not Vago.config.rescue.monitor_enabled)
      echo("Monitor rescue " .. (Vago.config.rescue.monitor_enabled and rune.style.green("ON") or rune.style.red("OFF")) ..
        " for " .. rune.style.yellow(Vago.state.vitals.monitor))
    end
  elseif command == "show" then M.show()
  elseif command == "clear" then
    Vago.config.rescue.list = {}; save(); announce("Rescue list cleared")
  else
    M.help()
  end
  M.status()
end

function M.setup()
  rune.alias.exact("autorescue", M.handle, { group = "vago", name = "vago-autorescue" })
  rune.alias.exact("ar", M.handle, { group = "vago", name = "vago-ar" })
end

return M
