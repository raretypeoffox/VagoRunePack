local util = require("vago.core.util")
local M = { registry = {}, phrases = {}, patterns = {} }

local directions = { n = true, s = true, e = true, w = true, u = true, d = true,
  north = true, south = true, east = true, west = true, up = true, down = true }
local planes = { air = true, earth = true, fire = true, water = true, astral = true,
  thorn = true, thorngate = true, anchor = true, kzinti = true }

local function safe_submit(command, key, opts)
  opts = opts or {}
  return Vago.actions.submit({ command = command, key = key, priority = opts.priority or 130,
    expected_lag = opts.expected_lag or 1, allow_suppressed = true,
    retry_on_failure = opts.retry_on_failure, max_retries = opts.max_retries })
end

local function safe_sequence(commands, key, priority)
  local steps = {}
  for _, command in ipairs(commands) do
    assert(not command:find(";", 1, true), "leader command sequences cannot contain semicolons")
    steps[#steps + 1] = { command = command,
      expected_lag = util.lower(command):match("^cast ") and 2 or 1, allow_suppressed = true }
  end
  return Vago.actions.submit_sequence(steps, {
    key = key, priority = priority or 130, allow_suppressed = true,
  })
end

local function is_class(...)
  local class = Vago.state.character.class_key
  for index = 1, select("#", ...) do if class == select(index, ...) then return true end end
  return false
end

local function is_lord() return Vago.state.character.level == 125 end
local function is_hero() return Vago.state.character.level == 51 end
local function position(...)
  local current = util.lower(Vago.state.vitals.position)
  for index = 1, select("#", ...) do if current == select(index, ...) then return true end end
  return false
end

local function priest_preach(spell)
  if not (is_class("priest") and is_lord()) then return false end
  return safe_submit("preach " .. spell, "leader:preach:" .. spell, { expected_lag = 2 })
end

local function enter_portal(portal)
  local commands = {}
  if position("sleep", "sleeping") then commands[#commands + 1] = "stand" end
  commands[#commands + 1] = "enter " .. portal
  if #commands > 1 then return safe_sequence(commands, "leader:portal") end
  local plain = portal:gsub("|%a+|", "")
  local slow = plain:sub(1, 2) == "ne" or plain:sub(1, 2) == "mi"
  return safe_submit(commands[1], "leader:portal", { expected_lag = slow and 15 or 1 })
end

function M.register(name, handler) M.registry[util.lower(name)] = handler end
function M.register_phrase(name, handler) M.phrases[util.lower(name)] = handler end
function M.register_pattern(name, handler) M.patterns[#M.patterns + 1] = { name = name, handler = handler } end

function M.dispatch(speaker, text)
  if not Vago.config.leader.enabled or util.lower(speaker) ~= util.lower(Vago.state.group.leader) then
    return false, "unauthorized"
  end
  text = util.trim(text)
  local lowered = util.lower(text)
  local words = util.split_words(text)
  local command = util.lower(words[1])
  local handler = M.phrases[lowered] or M.registry[command]
  if not handler then
    for _, route in ipairs(M.patterns) do
      local captures = { lowered:match(route.name) }
      if #captures > 0 then handler = function() return route.handler(speaker, words, text, captures) end; break end
    end
  end
  if not handler then return false, "unknown command" end
  local ok, result = pcall(handler, speaker, words, text)
  if not ok then rune.echo(rune.style.red("Leader command error:") .. " " .. tostring(result)); return false, result end
  if result == false then return false, "command unavailable" end
  Vago.events.emit("leader.command", speaker, lowered, text)
  return true
end

local function setup_simple_commands()
  for command in pairs(directions) do
    local direction = command
    M.register(direction, function() return safe_submit(direction, "leader:move") end)
  end
  for _, command in ipairs({ "rest", "stand" }) do
    local posture = command
    M.register(posture, function() return safe_submit(posture, "leader:position") end)
  end
  M.register("wake", function()
    if position("sleep", "sleeping") then return safe_submit("stand", "leader:position") end
    return true
  end)
  M.register("sleep", function()
    local commands = {}
    if Vago.state.room.safe and (Vago.state.affects.by_id.sneak or Vago.state.affects.by_id.move_hidden) then
      commands[#commands + 1] = "visible"
    end
    commands[#commands + 1] = "config -savespell"
    commands[#commands + 1] = "sleep"
    return safe_sequence(commands, "leader:sleep")
  end)
  local raw = {
    ["recall set"] = "recall set", recall = "recall", sanctum = "sanctum", look = "look",
    quaff = "quaff", drink = "drink", sneak = "sneak", movehidden = "movehidden",
    inno = "inno", ["tell pilgrim reward"] = "tell pilgrim reward", kneel = "kneel",
    die = "die", save = "save", ["deposit all"] = "deposit all", ["smith all"] = "smith all",
    ["wear all"] = "wear all",
  }
  for phrase, command in pairs(raw) do
    local route, raw_command = phrase, command
    M.register_phrase(route, function() return safe_submit(raw_command, "leader:" .. route) end)
  end
  M.register_phrase("deposit", function() return safe_submit("deposit all", "leader:deposit") end)
  M.register_phrase("smith", function() return safe_submit("smith all", "leader:smith") end)
  M.register_phrase("savespell off", function() return safe_submit("config -savespell", "leader:savespell") end)
  M.register_phrase("spellsave off", function() return safe_submit("config -savespell", "leader:savespell") end)
  M.register_phrase("mss", function() return safe_submit("config -savespell", "leader:savespell") end)
  M.register_phrase("tick off", function() return safe_submit("config -savespell", "leader:savespell") end)
  M.register_phrase("savespell on", function() return safe_submit("config +savespell", "leader:savespell") end)
  M.register_phrase("spellsave on", function() return safe_submit("config +savespell", "leader:savespell") end)
  M.register_phrase("pss", function() return safe_submit("config +savespell", "leader:savespell") end)
end

local function setup_portal_and_travel()
  M.register("follow", function(speaker) return safe_submit("follow " .. speaker, "leader:follow") end)
  M.register_phrase("portal", function() return enter_portal("portal") end)
  for _, verb in ipairs({ "en", "ent", "ente", "enter" }) do
    M.register(verb, function(_, words)
      if #words ~= 2 then return false end
      local portal = util.lower(words[2])
      if not portal:match("^[%w|/]+$") then return false end
      portal = portal:gsub("^/(%a+)/", "|%1|")
      return enter_portal(portal)
    end)
  end
  M.register("plane", function(_, words)
    local plane = util.lower(words[2]); if not planes[plane] or #words ~= 2 then return false end
    if plane == "thorngate" then plane = "thorn" end
    return safe_submit("cast plane " .. plane, "leader:plane", { expected_lag = 2 })
  end)
  M.register_phrase("home", function()
    if Vago.config.follow.planes == false or Vago.state.room.safe then return false end
    local commands = {}
    if position("sleep", "sleeping", "rest", "resting") then commands[#commands + 1] = "stand" end
    commands[#commands + 1] = "cast homeshift"
    return safe_sequence(commands, "leader:home")
  end)
  M.register_phrase("sanc d w", function()
    return safe_sequence({ "sanctum", "down", "west", "config -savespell", "sleep" }, "leader:sanc-d-w")
  end)
  M.register_phrase("sanc dw", function()
    return safe_sequence({ "sanctum", "down", "west", "config -savespell", "sleep" }, "leader:sanc-d-w")
  end)
  M.register_phrase("ok sanctum", function()
    return safe_sequence({ "sanctum", "down", "west", "config -savespell", "sleep" }, "leader:sanc-d-w")
  end)
  M.register_phrase("2s", function()
    if util.lower(Vago.state.room.name) ~= "outside a vent" then return false end
    return safe_sequence({ "south", "south", "look" }, "leader:two-south")
  end)
end

local function setup_spell_commands()
  M.register_phrase("preach", function() return Vago.automation.preachup.run() end)
  M.register_phrase("preachup", function() return Vago.automation.preachup.run() end)
  M.register_phrase("absolve", function() return priest_preach("absolve") end)
  M.register_phrase("preach absolve", function() return priest_preach("absolve") end)
  M.register_phrase("clarify", function() return priest_preach("clarify") end)
  M.register_phrase("preach clarify", function() return priest_preach("clarify") end)
  M.register_phrase("preach fly", function()
    if not (is_class("priest") and is_lord() and Vago.state.character.sublevel >= 25) then return false end
    if Vago.state.combat.active then
      Vago.events.off("combat.ended", "leader-preach-fly")
      Vago.events.on("combat.ended", function() priest_preach("fly") end,
        { name = "leader-preach-fly", once = true })
      return true
    end
    return priest_preach("fly")
  end)
  M.register_phrase("preach inno", function() return priest_preach("inno") end)
  M.register_phrase("blind", function() return priest_preach("panacea") end)
  M.register_phrase("cb", function() return priest_preach("panacea") end)
  M.register_phrase("panacea", function() return priest_preach("panacea") end)
  M.register_phrase("preach panacea", function() return priest_preach("panacea") end)
  local function preach_sanc()
    if not (is_class("priest") and is_lord() and Vago.state.character.sublevel >= 25) then return false end
    if Vago.state.combat.active and not Vago.state.affects.by_id.solitude then
      return safe_sequence({ "quicken 9", "cast inno", "quicken off", "preach sanc" }, "leader:preach:sanc")
    end
    return priest_preach("sanc")
  end
  M.register_phrase("preach sanc", preach_sanc)
  M.register_phrase("preach sanctuary", preach_sanc)
  M.register_phrase("rc", function(speaker) return Vago.automation.support.remove_curse(speaker) end)
  M.register_pattern("^cure poison (%w+)$", function(_, _, _, captures)
    return Vago.automation.support.cure_poison(captures[1])
  end)
  M.register_phrase("mass fly", function()
    if not (is_class("mage", "wizard") and (is_lord() or
        (is_hero() and Vago.state.character.sublevel >= 500))) then return false end
    return safe_submit("cast 'mass fly'", "leader:mass-fly", { expected_lag = 2 })
  end)
  for _, phrase in ipairs({ "planar summon", "anchor summon", "summon anchor" }) do
    M.register_phrase(phrase, function()
      if not is_class("psionicist", "mindbender") then return false end
      return safe_submit("cast planar summon", "leader:planar-summon", { expected_lag = 2 })
    end)
  end
  M.register_phrase("create shrine", function()
    if not (is_lord() and is_class("cleric", "priest", "monk", "druid", "vizier")) then return false end
    local commands, asleep = {}, position("sleep", "sleeping")
    if asleep then commands[#commands + 1] = "stand" end
    commands[#commands + 1] = "cast 'create shrine'"
    commands[#commands + 1] = "sleep"
    return safe_sequence(commands, "leader:create-shrine")
  end)
  M.register_phrase("shrine", function()
    if not (is_lord() and is_class("cleric", "priest", "monk", "druid", "vizier")) then return false end
    local commands = {}
    if position("sleep", "sleeping") then commands[#commands + 1] = "stand" end
    commands[#commands + 1] = "cast 'create shrine'"
    commands[#commands + 1] = "sleep"
    return safe_sequence(commands, "leader:create-shrine")
  end)
  M.register_phrase("ablut", function() return safe_submit("cast ablut", "leader:ablut",
    { expected_lag = 2, retry_on_failure = true, max_retries = 1 }) end)
  M.register_phrase("woe", function()
    if Vago.state.character.level ~= 250 then return false end
    return safe_submit("cast 'word of escape'", "leader:woe", { expected_lag = 2 })
  end)
end

local function setup_combat_and_skill_commands()
  local function surge_request(_, words)
    if util.lower(words[1]) == "s" and #words == 1 then
      return safe_submit("south", "leader:move")
    end
    local value = util.lower(words[2])
    if value == "check" and #words == 2 then
      local level = tonumber(Vago.config.automation.surge) or 1
      local text = Vago.config.automation.autocast and
        ("AutoCast on, surge " .. (level == 1 and "off" or tostring(level))) or "AutoCast off"
      return safe_submit("gtell " .. text, "leader:surge-check")
    end
    if Vago.config.automation.autosurge == false then return false end
    if value == "up" or value == "down" then
      local delta = value == "up" and 1 or -1
      value = tostring(math.max(1, math.min(5, (tonumber(Vago.config.automation.surge) or 1) + delta)))
    end
    local requested = tonumber(value)
    if requested and Vago.automation and Vago.automation.surge then
      value = tostring(math.min(requested, Vago.automation.surge.maximum(Vago.state)))
    end
    return Vago.commands.aliases.set_surge(value or "")
  end
  M.register("surge", surge_request)
  M.register("s", surge_request)
  M.register("autocast", function(_, words) Vago.commands.aliases.handle_autocast(table.concat(words, " ", 2)); return true end)
  M.register("autoheal", function(_, words) Vago.commands.aliases.handle_autoheal(table.concat(words, " ", 2)); return true end)
  M.register("autoskill", function(_, words) Vago.commands.aliases.handle_autoskill(table.concat(words, " ", 2)); return true end)
  M.register("target", function(_, words)
    local target = words[2]
    if not target or #words ~= 2 or tonumber(target) == nil then return false end
    for _, player in ipairs(Vago.state.room.players) do
      if player.name == target then
        return safe_submit(Vago.config.automation.kill_command .. " " .. target, "leader:target")
      end
    end
    return false
  end)
  M.register("bd", function(_, words)
    local direction = util.lower(words[2])
    if #words ~= 2 or not directions[direction] then return false end
    local blocked = is_class("sorcerer", "soldier", "priest", "assassin", "wizard", "druid", "vizier") and
      Vago.state.character.level < 250
    if blocked then return false end
    return safe_submit("bashdoor " .. direction, "leader:bashdoor")
  end)
  M.register_phrase("bld sleep", function()
    if not is_class("bladedancer") then return false end
    local commands = {}
    if Vago.state.room.safe and (Vago.state.affects.by_id.sneak or Vago.state.affects.by_id.move_hidden) then
      commands[#commands + 1] = "visible"
    end
    commands[#commands + 1] = "config -savespell"
    commands[#commands + 1] = "sleep"
    return safe_sequence(commands, "leader:bld-sleep")
  end)
  M.register("poison", function(_, words)
    if not (is_class("sorcerer") and is_lord()) then return false end
    if Vago.state.vitals.mana < 1000 then return false end
    local target = util.trim(table.concat(words, " ", 2))
    if target ~= "" and not target:match("^[%w%s'%-]+$") then return false end
    local command
    if target == "" or util.lower(target) == "it" then command = "cast poison"
    else command = "cast poison " .. target end
    return safe_sequence({ "quicken 9", command, "quicken off" }, "leader:poison")
  end)
  M.register("track", function(_, words)
    if not Vago.config.leader.track or #words ~= 2 or not words[2]:match("^[%a%-]+$") then return false end
    local accepted = safe_submit("track " .. words[2], "leader:track")
    if accepted and Vago.automation and Vago.automation.group_features then
      Vago.automation.group_features.mark_track()
    end
    return accepted
  end)
  M.register("missing", function(_, _, text)
    if util.lower(text):find(util.lower(Vago.state.character.name), 1, true) then
      rune.echo(rune.style.red("Missing:") .. " the group leader says you are missing!")
    end
    return true
  end)
  M.register_phrase("spellcheck", function()
    local affects = Vago.state.affects.by_id
    local function value(id) return tostring(affects[id] or false) end
    local command = "emote has Sanc: |BW|" .. value("sanctuary") ..
      "|N|, Frenzy: |BW|" .. value("frenzy") ..
      "|N|, Awen: |BW|" .. value("awen") ..
      "|N|, Fort: |BW|" .. value("fortitude") ..
      "|N|, Foci: |BW|" .. value("foci") .. "|N|."
    return safe_submit(command, "leader:spellcheck")
  end)
end

local function setup_inventory_commands()
  M.register_phrase("dropjunk", function() return Vago.automation.loot.request() end)
  M.register_phrase("dj", function() return Vago.automation.loot.request() end)
  M.register("fletch", function(_, words)
    if #words < 2 or #words > 4 then return false end
    return Vago.automation.fletch.start(table.concat(words, " ", 2))
  end)
  M.register_phrase("fletch stop", function() return Vago.automation.fletch.stop("leader") end)
  for _, verb in ipairs({ "get", "drop", "give" }) do
    local item_verb = verb
    M.register(item_verb, function(_, words)
      if #words < 2 or #words > 4 then return false end
      for index = 2, #words do
        if not words[index]:match("^[%w'%-]+$") then return false end
      end
      return safe_submit(table.concat(words, " "), "leader:item:" .. item_verb)
    end)
  end
  M.register("skin", function(_, words)
    if not is_class("archer", "soldier", "fusilier") then return false end
    if #words == 2 and util.lower(words[2]) == "cor" then
      return safe_submit("skin cor", "leader:skin-cor")
    elseif #words == 3 and tonumber(words[2]) and util.lower(words[3]) == "cor" then
      return safe_submit("skin " .. words[2] .. " cor", "leader:skin-cor")
    end
    return false
  end)
  M.register_phrase("repinv", function()
    local raw = Vago.state.vitals.raw or {}
    local maximum_items = tonumber(raw.maxitems or raw.max_items)
    if not maximum_items and raw.string then maximum_items = tonumber(tostring(raw.string):sub(-3)) end
    local items = tonumber(raw.items)
    local maximum_weight = tonumber(raw.maxwgt or raw.maxweight)
    local weight = tonumber(raw.wgt or raw.weight)
    local reports = {}
    if maximum_weight and weight and maximum_weight - weight < 100 then
      reports[#reports + 1] = "gtell Only " .. tostring(maximum_weight - weight) .. " lbs left!"
    end
    if maximum_items and items and maximum_items - items < 10 then
      reports[#reports + 1] = "gtell Only " .. tostring(maximum_items - items) .. " items left!"
    end
    if #reports == 0 then return true end
    return safe_sequence(reports, "leader:repinv")
  end)
end

local function setup_group_operations()
  M.register_phrase("check missing", function() return Vago.automation.group_ops.report_missing() end)
  M.register_phrase("missing followers", function() return Vago.automation.group_ops.report_missing() end)
  local function dance_check()
    if Vago.state.character.class_key ~= "bladedancer" then return false end
    local status = Vago.automation.bladedancer.status()
    return safe_submit("gtell Dance: " .. status.current .. " | Trance: " .. status.trance ..
      " | Pattern: " .. status.pattern, "leader:dance-check")
  end
  M.register_phrase("dance check", dance_check)
  M.register_phrase("stance check", dance_check)
end

function M.setup()
  M.registry, M.phrases, M.patterns = {}, {}, {}
  setup_simple_commands()
  setup_portal_and_travel()
  setup_spell_commands()
  setup_combat_and_skill_commands()
  setup_inventory_commands()
  setup_group_operations()

  rune.trigger.regex("^\\*?(\\w+)\\*? tells the group '(.+)'$", function(matches)
    M.dispatch(matches[1], matches[2])
  end, { name = "vago-leader-gtell", group = "vago" })
  rune.trigger.regex("^You tell the group '(.+)'$", function(matches)
    M.dispatch(Vago.state.character.name, matches[1])
  end, { name = "vago-leader-self-gtell", group = "vago" })
end

return M
