local util = require("vago.core.util")
local M = { fly_direction = nil, track_pending_until = 0, pending_frenzy = nil }

M._now = function() return os.time() end

local directions = { n = true, s = true, e = true, w = true, u = true, d = true,
  north = true, south = true, east = true, west = true, up = true, down = true }
local short = { north = "n", south = "s", east = "e", west = "w", up = "u", down = "d" }

local function submit(command, key, priority, opts)
  opts = opts or {}
  return Vago.actions.submit({ command = command, key = key, priority = priority or 130,
    expected_lag = opts.expected_lag or 2, cooldown = opts.cooldown,
    allow_suppressed = opts.allow_suppressed, guard = opts.guard })
end

local function sequence(commands, key, priority)
  local steps = {}
  for _, command in ipairs(commands) do steps[#steps + 1] = { command = command, expected_lag = 1 } end
  return Vago.actions.submit_sequence(steps, { key = key, priority = priority or 130,
    allow_suppressed = true })
end

function M.pick(direction)
  direction = short[util.lower(direction)] or util.lower(direction)
  if not directions[direction] or not ({ rogue = true, assassin = true,
      black_circle_initiate = true })[Vago.state.character.class_key] then return false end
  local options = Vago.config.class.rogue or {}
  local bag, item = util.trim(options.pick_bag), util.trim(options.pick_item)
  if bag == "" or item == "" then return false end
  local commands = { "get " .. item .. " " .. bag, "wear " .. item, "pick " .. direction }
  if Vago.state.character.level == 125 then
    local restore = Vago.state.character.armor < (tonumber(options.pick_ac_threshold) or -1800) and
      options.pick_low_ac_restore or options.pick_other_restore
    for _, keyword in ipairs(restore or {}) do
      if util.trim(keyword) ~= "" then commands[#commands + 1] = "wear " .. util.trim(keyword) end
    end
  end
  commands[#commands + 1] = "put " .. item .. " " .. bag
  return sequence(commands, "leader:pick", 135)
end

function M.send_request(target, plane)
  local state = Vago.state
  local member = state.group.by_name[util.lower(target)]
  plane = util.lower(plane)
  if state.character.level < 125 or state.vitals.mana < 1000 or
      state.character.class_key == "berserker" or util.lower(state.vitals.position) ~= "stand" or
      not member or not plane:match("^[%a%-]+$") then return false end
  local immediate = ({ mage = true, psionicist = true, sorcerer = true, wizard = true })[state.character.class_key]
  local function cast()
    return submit("cast send " .. member.name .. " " .. plane, "leader:send", 135, {
      guard = function(current)
        return current.session.connected and current.character.level >= 125 and current.vitals.mana >= 1000 and
          util.lower(current.vitals.position) == "stand" and current.group.by_name[util.lower(member.name)] ~= nil
      end,
    })
  end
  if immediate then return cast() end
  rune.timer.after(3, cast, { name = "vago-group-send-delay", group = "vago" })
  return true
end

function M.mark_track()
  M.track_pending_until = M._now() + 10
end

local frenzy_excluded = { berserker = true, priest = true, shadowfist = true, sorcerer = true }

function M.frenzy_request(target)
  local state = Vago.state
  local member = state.group.by_name[util.lower(target)]
  if not Vago.config.automation.autofrenzy or not member or
      util.lower(state.group.leader) == util.lower(state.character.name) or
      frenzy_excluded[state.character.class_key] or state.character.alignment < 300 or
      state.character.level < 51 or (state.character.level == 51 and state.character.sublevel < 41) then return false end
  if state.combat.active then M.pending_frenzy = member.name; return true end
  return submit("cast frenzy " .. member.name, "group:frenzy:" .. util.lower(member.name), 100)
end

local anchor_classes = { mage = true, cleric = true, paladin = true, psionicist = true,
  sorcerer = true, priest = true, wizard = true, mindbender = true, druid = true, stormlord = true }

local function join_anchor(caster)
  local state = Vago.state
  if not Vago.config.automation.autocast or state.character.level ~= 125 or
      not anchor_classes[state.character.class_key] or not state.group.by_name[util.lower(caster)] or
      util.lower(caster) == util.lower(state.character.name) or
      util.lower(state.vitals.position) ~= "stand" or not state.can_automate() then return false end
  return submit("cast 'planar anchor' summon", "group:planar-anchor", 120, { cooldown = 30 })
end

local function need_fly(direction)
  direction = short[util.lower(direction)] or util.lower(direction)
  local follow = Vago.config.follow or {}
  if not directions[direction] or not (follow.beckon or follow.portals or follow.planes) then return false end
  if Vago.state.character.class_key == "berserker" then
    return submit("gtell I couldn't follow - flying down!", "follow:fly-unavailable", 130,
      { allow_suppressed = true, expected_lag = 0.25 })
  end
  M.fly_direction = direction
  return submit("cast fly", "follow:cast-fly", 130)
end

local function fly_ready()
  local direction = M.fly_direction
  M.fly_direction = nil
  if direction then return submit(direction, "follow:fly-direction", 130, { allow_suppressed = true }) end
  return false
end

function M.setup()
  local leader = Vago.commands.leader
  leader.register("ls", function(_, words)
    return Vago.automation.class_features.longshot(table.concat(words, " ", 2))
  end)
  leader.register("wall", function(_, words)
    return #words == 2 and Vago.automation.class_features.wall_request(words[2])
  end)
  leader.register_pattern("^comf([1-5]?) ([%w%-]+)$", function(_, _, _, captures)
    return Vago.automation.class_features.comfort_request(captures[1] ~= "" and captures[1] or nil, captures[2])
  end)
  leader.register_phrase("revival check", function() return Vago.automation.class_features.revival_check() end)
  leader.register("pick", function(_, words) return #words == 2 and M.pick(words[2]) end)
  leader.register("send", function(_, words)
    return #words == 3 and M.send_request(words[2], words[3])
  end)
  leader.register_phrase("frenzy", function(speaker) return M.frenzy_request(speaker) end)
  leader.register_phrase("frenzy pl", function(speaker) return M.frenzy_request(speaker) end)
  leader.register_pattern("^([%w%-]+) has lost frenzy$", function(_, _, _, captures)
    return M.frenzy_request(captures[1])
  end)

  rune.trigger.regex("^([A-Za-z]+) begins to summon the Planar Anchor!$", function(matches)
    join_anchor(matches[1])
  end, { name = "vago-group-planar-anchor", group = "vago" })
  rune.trigger.regex("^You need to be flying to go (east|west|north|south|up|down)[.]$", function(matches)
    need_fly(matches[1])
  end, { name = "vago-follow-need-fly", group = "vago" })
  rune.trigger.regex("^You need a boat to go to the (east|west|north|south|up|down)[.]$", function(matches)
    need_fly(matches[1])
  end, { name = "vago-follow-need-boat", group = "vago" })
  rune.trigger.exact("Your feet rise off the ground.", fly_ready,
    { name = "vago-follow-fly-ready", group = "vago" })
  rune.trigger.exact("You failed your fly due to lack of concentration!", function()
    if M.fly_direction then Vago.actions.fail("fly", true) end
  end, { name = "vago-follow-fly-failed", group = "vago" })
  rune.trigger.starts("You can't sense a trail to", function()
    if M._now() <= M.track_pending_until then
      submit("gtell Can't sense a trail from here", "leader:track-failed", 130,
        { allow_suppressed = true, expected_lag = 0.25 })
    end
  end, { name = "vago-track-failed", group = "vago" })
  rune.trigger.regex("^([A-Za-z]+) utters the words, 'air hammer'[.]$", function(matches)
    if not Vago.state.combat.active and Vago.state.group.by_name[util.lower(matches[1])] then
      Vago.automation.support.remove_curse(matches[1])
    end
  end, { name = "vago-air-hammer-remove-curse", group = "vago" })
  Vago.events.on("combat.ended", function()
    local target = M.pending_frenzy
    M.pending_frenzy = nil
    if target then M.frenzy_request(target) end
  end, { name = "group-features-frenzy-after-combat" })
  Vago.events.on("session.disconnected", function()
    M.fly_direction, M.track_pending_until, M.pending_frenzy = nil, 0, nil
    if rune.timer and rune.timer.cancel then rune.timer.cancel("vago-group-send-delay") end
  end, { name = "group-features-disconnect" })
end

return M
