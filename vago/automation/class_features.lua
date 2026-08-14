local util = require("vago.core.util")
local M = { priest_pending = {}, soul_active = false, longshot_pending_until = 0 }

M._now = function() return os.time() end

local function active_class(...)
  local class = Vago.state.character.class_key
  for index = 1, select("#", ...) do if class == select(index, ...) then return true end end
  return false
end

local function submit(command, key, priority, opts)
  opts = opts or {}
  return Vago.actions.submit({ command = command, key = key, priority = priority or 80,
    expected_lag = opts.expected_lag or 2, cooldown = opts.cooldown,
    allow_suppressed = opts.allow_suppressed, guard = opts.guard })
end

local function sequence(commands, key, priority)
  local steps = {}
  for _, command in ipairs(commands) do
    steps[#steps + 1] = { command = command, expected_lag = 2 }
  end
  return Vago.actions.submit_sequence(steps, { key = key, priority = priority or 80 })
end

local function vizier_pool()
  local state = Vago.state
  if not active_class("vizier") or not Vago.config.automation.autocast or
      not state.can_automate() or state.vitals.mana <= 150 then return false end
  local level, mana, maximum = state.character.level, state.vitals.mana, state.vitals.maxmana
  local injured, critical = state.group.injured, state.group.critical
  local spell, augment
  if level == 51 and state.character.sublevel >= 100 then
    spell = "sanguen pool"
    if mana > maximum and mana > 700 and critical > 1 then augment = 3
    elseif mana > maximum * 0.85 and mana > 500 and critical > 0 then augment = 2 end
  elseif level >= 125 then
    spell = "vitae pool"
    if mana > maximum and mana > 700 and (critical > 1 or injured > 3) then augment = 4
    elseif mana > maximum and mana > 700 and (critical > 0 or injured > 2) then augment = 3
    elseif mana > maximum * 0.85 and mana > 500 and (critical > 0 or injured > 2) then augment = 2 end
  end
  if not spell then return false end
  if augment then return sequence({ "augment " .. augment, "cast '" .. spell .. "'", "augment off" },
    "class:vizier:pool", 115) end
  return submit("cast '" .. spell .. "'", "class:vizier:pool", 110)
end

local soul_thresholds = {
  ["has some big nasty wounds and scratches."] = { cast = 0.80, abort = 0.20 },
  ["looks pretty hurt."] = { cast = 0.70, abort = 0.10 },
  ["is in awful condition."] = { cast = 0.60, abort = 0.05 },
}

local function vizier_condition(condition)
  local state = Vago.state
  if not active_class("vizier") or not Vago.config.automation.autocast or not state.can_automate() then return false end
  local thresholds = soul_thresholds[condition]
  local hp = state.self_hp_percent()
  if M.soul_active and thresholds and hp < thresholds.abort then
    M.soul_active = false
    return submit("stance neutral", "class:vizier:soul-abort", 125)
  end
  if thresholds and not M.soul_active and not state.affects.by_id.stance_soul_exhaust and
      hp > thresholds.cast and (state.group.injured > 1 or state.group.critical > 0) then
    local commands = {}
    if state.character.level < 125 then commands[#commands + 1] = "cast 'final rites'" end
    commands[#commands + 1] = "stance soul"
    commands[#commands + 1] = "cast 'soul shackle'"
    local accepted = sequence(commands, "class:vizier:soul-shackle", 120)
    if accepted then M.soul_active = true end
    return accepted
  end
  if state.character.opponent_maxhp > 0 and
      util.percent(state.character.opponent_hp, state.character.opponent_maxhp) < 0.40 and
      state.vitals.mana >= 42 and state.vitals.lag <= 3 then
    local spell = state.character.level >= 125 and "enervate" or "phlebotomize"
    return submit("cast '" .. spell .. "'", "class:vizier:" .. spell, 90, { cooldown = 5 })
  end
  return false
end

local function vizier_final_rites()
  local state = Vago.state
  if not active_class("vizier") or not Vago.config.automation.autocast or not state.can_automate() or
      state.vitals.lag > 0 or state.vitals.mana <= 175 or state.affects.by_id.final_rites then return false end
  if state.character.sublevel <= 100 and state.character.level ~= 125 then return false end
  if state.character.level == 125 and not state.affects.by_id.stance_soul_exhaust and
      (state.group.injured > 1 or state.group.critical > 0) then return false end
  return submit("cast 'final rites'", "class:vizier:final-rites", 85, { cooldown = 15 })
end

local tank_classes = {
  warrior = true, ripper = true, bodyguard = true, monk = true, shadowfist = true,
  berserker = true, bladedancer = true, paladin = true, fusilier = true,
}

local function priest_reaction(kind, target, fear)
  local state = Vago.state
  target = util.name(target)
  local member = state.group.by_name[util.lower(target)]
  if not active_class("priest") or not Vago.config.automation.autoheal or not member then return false end
  if fear and tank_classes[member.class_key] and state.can_automate() then
    return sequence({ "quicken 5", "preach clarify", "preach clarify", "quicken off" },
      "class:priest:urgent-clarify", 125)
  end
  local now = M._now()
  M.priest_pending[kind] = { target = target, due = now, expires = now + 100 }
  return M.process_priest()
end

function M.process_priest()
  if not active_class("priest") or not Vago.config.automation.autoheal or not Vago.state.can_automate() then return false end
  local state, now = Vago.state, M._now()
  for kind, pending in pairs(M.priest_pending) do
    if now > pending.expires then M.priest_pending[kind] = nil
    elseif now >= pending.due and state.group.critical == 0 then
      local command
      if kind == "panacea" and state.character.level < 125 then
        if state.character.sublevel < 500 or state.combat.active then pending.due = now + 10
        else command = "cast panacea " .. pending.target end
      elseif state.character.level == 125 then
        command = "preach " .. kind
      else M.priest_pending[kind] = nil end
      if command then
        local accepted = submit(command, "class:priest:" .. kind, 112, { cooldown = 15 })
        if accepted then M.priest_pending[kind] = nil end
        return accepted
      end
    else pending.due = math.max(pending.due, now + 10) end
  end
  return false
end

local function solitude_request(speaker)
  local state = Vago.state
  if not active_class("priest") or state.character.level ~= 125 or
      not Vago.config.leader.enabled or util.lower(speaker) ~= util.lower(state.group.leader) then return false end
  local reason
  local position = util.lower(state.vitals.position)
  if position == "sleep" or position == "sleeping" then reason = "I am sleeping and cannot cast solitude."
  elseif state.affects.by_id.solitude_exhaust then reason = "My solitude is exhausted." end
  if reason then return submit("tell " .. speaker .. " " .. reason, "class:priest:solitude-reply", 130,
    { allow_suppressed = true, expected_lag = 0.25 }) end
  return submit("cast solitude " .. speaker, "class:priest:solitude", 120)
end

local tear_exclusions = {
  "chimerical griffon", "gith lookout", "rock wyrm mother",
  "inferno dragon", "ancient mindflayer",
}

local function ripper_death(mob)
  local state = Vago.state
  if not active_class("ripper") or not Vago.config.automation.autoskill or
      state.affects.by_id.tear_exhaust or state.group.by_name[util.lower(mob)] then return false end
  if state.affects.by_id.hand_of_god and
      util.lower(state.group.leader) == util.lower(state.character.name) then return false end
  local raw = state.vitals.raw or {}
  local remaining = (tonumber(raw.maxwgt or raw.maxweight) or 100) - (tonumber(raw.wgt or raw.weight) or 0)
  if remaining < 100 then return false end
  local lowered = util.lower(mob)
  for _, excluded in ipairs(tear_exclusions) do if lowered:find(excluded, 1, true) then return false end end
  local tear = state.character.level == 125 and state.character.armor < -2000 and "actear" or "tear corpse"
  return sequence({ "get all corpse", tear }, "class:ripper:tear", 100)
end

local ammo_types = { fusilier = "sling stones", archer = "arrows", druid = "arrows",
  assassin = "arrows", soldier = "bolts" }

local function collect_corpse_ammo()
  local ammo = ammo_types[Vago.state.character.class_key]
  if ammo and Vago.config.loot.enabled and Vago.state.can_automate() then
    return submit("get '" .. ammo .. "' corpse", "class:ranged:corpse-ammo", 42)
  end
  return false
end

local function reload_ammo(ammo)
  if not ammo then
    ammo = ({ fusilier = "stone", soldier = "bolt" })[Vago.state.character.class_key] or "arrow"
  end
  return submit("wear '" .. ammo .. "'", "class:ranged:reload", 105)
end

local function focus_fire()
  local automation = Vago.config.automation
  if active_class("archer") and not automation.autoheal and not automation.autocast and not automation.autoskill then
    return submit("focus", "class:archer:focus-fire", 95, { cooldown = 5 })
  end
  return false
end

local function stand_after_bash(turn_quicken_off)
  local commands = { "stand" }
  if turn_quicken_off and Vago.state.vitals.quicken_active then commands[#commands + 1] = "quicken off" end
  return sequence(commands, "combat:stand-after-bash", 140)
end

local function announce_revival(text, key, verb)
  if util.lower(Vago.state.character.race) ~= "troll" then return false end
  return submit((verb or "gtell") .. " " .. text, "racial:revival:" .. key, 130,
    { cooldown = 3, allow_suppressed = true, expected_lag = 0.25 })
end

local wall_directions = { northern = "n", southern = "s", eastern = "e", western = "w",
  upward = "u", downward = "d", north = "n", south = "s", east = "e", west = "w", up = "u", down = "d" }

local function wall_vanished(direction)
  local class = Vago.state.character.class_key
  direction = wall_directions[util.lower(direction)]
  if not direction or (class ~= "wizard" and class ~= "druid") or
      not Vago.config.automation.autocast or not Vago.state.can_automate() then return false end
  return submit("cast wall " .. direction, "class:wall:" .. direction, 90, { cooldown = 3 })
end

function M.longshot(arguments)
  arguments = util.trim(arguments)
  if arguments == "" or not arguments:match("^[%w%s'%-]+$") then return false end
  local state, class = Vago.state, Vago.state.character.class_key
  if state.vitals.hp < 1200 then
    if state.vitals.maxhp > 1200 then
      submit("gtell Longshot: need more than 1200hp", "class:ranged:longshot-hp", 130,
        { allow_suppressed = true, expected_lag = 0.25 })
    end
    return false
  end
  local command
  if class == "archer" or class == "druid" or class == "soldier" then command = "ls "
  elseif class == "assassin" and (state.character.level == 125 or state.character.sublevel > 250) then command = "snipe "
  elseif class == "assassin" and state.character.sublevel > 95 then command = "ls "
  else return false end
  M.longshot_pending_until = M._now() + 10
  return submit(command .. arguments, "leader:longshot", 130)
end

function M.revival_check()
  if util.lower(Vago.state.character.race) ~= "troll" then return false end
  local fatigue = Vago.state.affects.by_id.racial_revival_fatigue
  local text = fatigue and ("Revival EXHAUSTED: " .. tostring(fatigue) .. " ticks") or "Revival available"
  return submit("gtell " .. text, "leader:revival-check", 130,
    { allow_suppressed = true, expected_lag = 0.25 })
end

function M.wall_request(direction)
  direction = wall_directions[util.lower(direction)] or util.lower(direction)
  if not ({ n = true, s = true, e = true, w = true, u = true, d = true })[direction] or
      not active_class("wizard", "druid") or not Vago.config.automation.autocast then return false end
  return submit("cast wall " .. direction, "leader:wall:" .. direction, 130)
end

function M.comfort_request(augment, target)
  if not active_class("cleric", "druid") or Vago.state.character.level ~= 125 then return false end
  local member = Vago.state.group.by_name[util.lower(target)]
  if not member then return false end
  augment = augment and tonumber(augment)
  if augment and (augment < 1 or augment > 5) then return false end
  if augment then return sequence({ "augment " .. augment, "cast comfort " .. member.name, "augment off" },
    "leader:comfort:" .. util.lower(member.name), 130) end
  return submit("cast comfort " .. member.name, "leader:comfort:" .. util.lower(member.name), 130)
end

function M.process()
  if active_class("priest") then return M.process_priest() end
end

local function setup_vizier_priest()
  for index, line in ipairs({
    "There is a sickly red glow as a blood pool congeals!",
    "An eerie pool of blood has formed here!",
    "There is a sickly red glow as a blood pool congeals next to",
  }) do
    rune.trigger.starts(line, vizier_pool, { name = "vago-vizier-pool-" .. index, group = "vago" })
  end
  rune.trigger.regex("^([A-Za-z]+) dives into the pool[.]$", vizier_pool,
    { name = "vago-vizier-pool-dive", group = "vago" })
  for index, condition in ipairs({
    "has some big nasty wounds and scratches.", "looks pretty hurt.", "is in awful condition.",
  }) do
    local value = condition
    rune.trigger.contains(value, function() vizier_condition(value) end,
      { name = "vago-vizier-condition-" .. index, group = "vago" })
  end
  rune.trigger.starts("You start fighting", vizier_final_rites,
    { name = "vago-vizier-final-rites-start", group = "vago" })
  rune.trigger.starts("Your attack", vizier_final_rites,
    { name = "vago-vizier-final-rites-attack", group = "vago" })

  local clarify = {
    { "^([A-Za-z]+) starts to panic!$", false },
    { "^([A-Za-z]+) is surrounded by a pink outline[.]$", false },
    { "^The eyes of ([A-Za-z]+) dim and turn milky white[.]$", false },
    { "^([A-Za-z]+)'s body withers before your eyes!$", false },
    { "^A smarmy grin crosses ([A-Za-z]+)'s face!$", false },
    { "^([A-Za-z]+) pales as .+ death before .+[.]$", true },
    { "^([A-Za-z]+) is cursed with something[.][.][.]$", false },
  }
  for index, spec in ipairs(clarify) do
    local fear = spec[2]
    rune.trigger.regex(spec[1], function(matches) priest_reaction("clarify", matches[1], fear) end,
      { name = "vago-priest-clarify-" .. index, group = "vago" })
  end
  for index, pattern in ipairs({
    "^([A-Za-z]+) shivers and suffers[.]$", "^([A-Za-z]+) clutches at his heart in pain!$",
  }) do
    rune.trigger.regex(pattern, function(matches) priest_reaction("panacea", matches[1], false) end,
      { name = "vago-priest-panacea-" .. index, group = "vago" })
  end
  rune.trigger.regex("^([A-Za-z]+) tells you 'solitude'$", function(matches) solitude_request(matches[1]) end,
    { name = "vago-priest-solitude-tell", group = "vago" })
  rune.trigger.regex("^You dream of ([A-Za-z]+) telling you 'solitude'$", function(matches) solitude_request(matches[1]) end,
    { name = "vago-priest-solitude-dream", group = "vago" })
  Vago.events.on("action.sent", function(action)
    local command = action and util.lower(action.command) or ""
    if command == "preach clarify" then M.priest_pending.clarify = nil
    elseif command == "preach panacea" then M.priest_pending.panacea = nil end
  end, { name = "class-features-priest-manual-clear" })
end

local function setup_physical_ranged()
  rune.trigger.exact("Time to get some PAYBACK!", function()
    if active_class("bodyguard") and Vago.config.automation.autoskill and Vago.state.combat.active then
      submit("smash", "class:bodyguard:payback", 110, { cooldown = 3 })
    end
  end, { name = "vago-bodyguard-payback", group = "vago" })
  rune.trigger.regex("^(.+) is DEAD!!", function(matches) ripper_death(matches[1]) end,
    { name = "vago-ripper-tear", group = "vago" })
  rune.trigger.regex("^You attempt to bash into .+ and you fall down!$", function() stand_after_bash(false) end,
    { name = "vago-bash-failed-stand", group = "vago" })
  rune.trigger.contains("bashed into you and you go down!", function() stand_after_bash(true) end,
    { name = "vago-bashed-stand", group = "vago" })

  rune.trigger.regex("^You just shot your last ([A-Za-z]+)!$", function(matches) reload_ammo(matches[1]) end,
    { name = "vago-ranged-last-shot", group = "vago" })
  rune.trigger.exact("You have nothing to shoot!", function() reload_ammo() end,
    { name = "vago-ranged-no-ammo", group = "vago" })
  rune.trigger.regex("^     A brace of .+ (arrows|bolts|sling stones|bullets) are lying on the ground[.]$",
    function(matches)
      local expected = ammo_types[Vago.state.character.class_key]
      if expected and util.lower(matches[1]) == expected and Vago.config.loot.enabled then
        submit("get '" .. expected .. "'", "class:ranged:ground-ammo", 42)
      end
    end, { name = "vago-ranged-ground-ammo", group = "vago" })
  Vago.events.on("mob.died", collect_corpse_ammo, { name = "class-features-corpse-ammo" })
  rune.trigger.starts("There's no exit that way.", function()
    if M._now() <= M.longshot_pending_until then
      submit("gtell I can't shoot through walls, try again.", "class:ranged:longshot-wall", 130,
        { allow_suppressed = true, expected_lag = 0.25 })
    end
  end, { name = "vago-ranged-longshot-wall", group = "vago" })
  rune.trigger.exact("No such target can be seen in the specified direction.", function()
    if M._now() <= M.longshot_pending_until then
      submit("gtell Target not found, try again.", "class:ranged:longshot-target", 130,
        { allow_suppressed = true, expected_lag = 0.25 })
    end
  end, { name = "vago-ranged-longshot-target", group = "vago" })
  rune.trigger.starts("You focus fire against", focus_fire,
    { name = "vago-archer-focus-fire-self", group = "vago" })
  rune.trigger.regex("^[A-Za-z]+ initiates focused fire against", focus_fire,
    { name = "vago-archer-focus-fire-other", group = "vago" })

  rune.trigger.exact("You start to revive yourself!", function() announce_revival("Revival UP", "up") end,
    { name = "vago-troll-revival-up", group = "vago" })
  rune.trigger.exact("The revival of your body slows down.", function() announce_revival("Revival DOWN", "down") end,
    { name = "vago-troll-revival-down", group = "vago" })
  rune.trigger.starts("You feel less fatigued. (revival)", function()
    announce_revival("Revival available", "available", "emote")
  end,
    { name = "vago-troll-revival-available", group = "vago" })
  rune.trigger.regex("^An imp grabs an ([A-Za-z]+) wall of thorns and vanishes[.]$",
    function(matches) wall_vanished(matches[1]) end,
    { name = "vago-wall-vanished", group = "vago" })
end

function M.setup()
  setup_vizier_priest()
  setup_physical_ranged()
  Vago.events.on("combat.ended", function() M.soul_active = false; M.process_priest() end,
    { name = "class-features-combat-end" })
  Vago.events.on("session.disconnected", function()
    M.priest_pending, M.soul_active, M.longshot_pending_until = {}, false, 0
  end, { name = "class-features-disconnect" })
end

return M
