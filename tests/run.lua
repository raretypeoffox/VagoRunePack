package.path = "./?.lua;./?/init.lua;" .. package.path

local total, passed = 0, 0
local function test(name, callback)
  total = total + 1
  local ok, err = pcall(callback)
  if ok then passed = passed + 1; io.write("ok - " .. name .. "\n")
  else io.write("not ok - " .. name .. ": " .. tostring(err) .. "\n") end
end
local function equal(actual, expected, message)
  if actual ~= expected then error((message or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2) end
end
local function truthy(value, message) if not value then error(message or "expected truthy value", 2) end end

test("utility normalization", function()
  local util = require("vago.core.util")
  equal(util.number("12,345"), 12345)
  equal(util.name("vAgOnUtH"), "Vagonuth")
  equal(util.percent(25, 100), 0.25)
  local merged = util.merge({ list = { "old", "trailing" } }, { list = { "replacement" } })
  equal(#merged.list, 1); equal(merged.list[1], "replacement")
end)

test("affect duration and lookup normalization", function()
  local affects = require("vago.data.affects")
  equal(affects.duration("for 1,250 hours"), 1250)
  equal(affects.duration("continous"), "continuous")
  local result = affects.normalize({ ["Spell: sanctuary"] = "for a while", ["Spell: fly"] = "for 9 hours" })
  equal(result.by_id.sanctuary, "while")
  equal(result.by_id.fly, 9)
  result = affects.normalize({
    ["Exhausted Spell: brimstone"] = "for 3 hours",
    ["Spell: ether crash"] = "increased by 2 for 4 hours",
    ["Spell: inspiring dance"] = "for 5 hours",
    ["Exhausted Spell: veil of blades"] = "for 7 hours",
    ["Exhausted Spell: protective stance"] = "for 2 hours",
    ["Spell: vampire fang"] = "for 6 hours",
    ["Exhausted Spell: kinetic chain"] = "for 8 hours",
    ["Exhausted Spell: stunning weapon"] = "for 9 hours",
  })
  equal(result.by_id.brimstone_exhaust, 3)
  equal(result.by_id.ether_crash, 2)
  equal(result.by_id.inspiring_dance, 5)
  equal(result.by_id.veil_of_blades_exhaust, 7)
  equal(result.by_id.stance_protective_exhaust, 2)
  equal(result.by_id.vampire_fang, 6)
  equal(result.by_id.kinetic_chain_exhaust, 8)
  equal(result.by_id.stunning_weapon_exhaust, 9)
end)

test("safe area suppression", function()
  local safe = require("vago.data.safe_rooms")
  truthy(safe.is_safe({ zone = "{ ALL  } AVATAR  Sanctum" }, {}))
  truthy(not safe.is_safe({ zone = "{ TEST } Danger" }, {}))
end)

test("group summaries and healing selection", function()
  local fixture = dofile("tests/fixtures/avatar.lua")
  local config = { healing = { threshold = 0.85, critical = 0.40, exclusions = {}, target = "lowest", min_mana = 0.1 } }
  local group = require("vago.gmcp.group").normalize(fixture.group, config)
  equal(group.leader, "Tank")
  equal(group.injured, 1)
  equal(group.critical, 1)
  local state = { group = group }
  equal(require("vago.automation.healing").select_target(state, config).name, "Tank")
  config.healing.exclusions.Tank = true
  equal(require("vago.automation.healing").select_target(state, config), nil)
end)

test("action priority, deduplication, lag, and cooldown", function()
  local events, state = require("vago.core.events"), require("vago.core.state")
  events.clear(); state.reset(); state.bind(events)
  local actions = require("vago.core.actions")
  Vago = { events = events, state = state, actions = actions }
  state.session.connected, state.vitals.position, state.vitals.hp, state.vitals.maxhp = true, "stand", 100, 100
  state.vitals.lag, state.room.safe = 2, false
  local now, sent = 100, {}
  actions._now = function() return now end
  actions._timer_after = function() end
  actions._send = function(command) sent[#sent + 1] = command; return true end
  actions.reset()
  truthy(actions.submit({ command = "low", key = "low", priority = 1 }))
  truthy(actions.submit({ command = "high", key = "high", priority = 100 }))
  local duplicate, reason = actions.submit({ command = "duplicate", key = "high" })
  equal(duplicate, false); equal(reason, "duplicate")
  state.vitals.lag = 0; actions.on_lag(0); equal(sent[1], "high")
  state.vitals.lag = 2; actions.on_lag(2); state.vitals.lag = 0; actions.on_lag(0); equal(sent[2], "low")
  actions.reset(); state.vitals.lag = 0
  actions.submit({ command = "locked", key = "locked", cooldown = 10 }); actions.fail("test", false)
  local accepted, cooldown_reason = actions.submit({ command = "locked", key = "locked", cooldown = 10 })
  equal(accepted, false); equal(cooldown_reason, "cooldown")
  actions.reset(); actions.submit({ command = "retry", key = "retry", cooldown = 10, max_retries = 1 })
  actions.fail("fizzle", true); truthy(actions.inflight ~= nil); equal(actions.inflight.command, "retry")
  actions.reset(); sent = {}
  truthy(actions.submit_sequence({
    { command = "surge 2", expected_lag = 0.25 },
    { command = "cast 'maelstrom'", expected_lag = 5 },
    { command = "surge off", expected_lag = 0.25 },
  }, { key = "combat:cast", priority = 60 }))
  local sequence_duplicate, sequence_reason = actions.submit_sequence({ "duplicate" }, { key = "combat:cast" })
  equal(sequence_duplicate, false); equal(sequence_reason, "duplicate")
  equal(sent[1], "surge 2")
  actions.complete("test"); equal(sent[2], "cast 'maelstrom'")
  actions.complete("test"); equal(sent[3], "surge off")
  actions.complete("test"); equal(actions.sequences["combat:cast"], nil)
end)

test("spell selection swaps single and AOE safely", function()
  local spells = require("vago.automation.spells")
  local state = {
    character = { name = "Caster", class_key = "mage", level = 125, sublevel = 10 },
    vitals = { mana = 20000, quicken = 0 }, affects = { by_id = {} },
    room = { name = "Open Ground", mob_count = 2, players = {}, thunderhead = false },
    group = { members = { { name = "Caster" }, { name = "Tank" } } },
    combat = { active = true, opponent = "enemy", stomper = false },
  }
  local config = {
    automation = { autocast = true, autoaoe = true, autosurge = true, surge = 2,
      cast_spell = "maelstrom", cast_spell_single = "maelstrom", cast_spell_aoe = "meteor swarm" },
    aoe = { excluded_rooms = {}, excluded_mobs = {} }, modifiers = { spell_lag = 1 },
  }
  equal(spells.select(state, config), "maelstrom")
  state.room.mob_count = 3
  equal(spells.select(state, config), "meteor swarm")
  config.automation.autoaoe = false
  equal(spells.select(state, config), "maelstrom")
  config.automation.autoaoe = true
  state.room.name = "Ponderous Flowers"
  equal(spells.select(state, config), "maelstrom")
  state.room.name = "Open Ground"
  state.room.players = { { name = "1", fullname = "A naiad is here, staring fearfully at you." } }
  equal(spells.select(state, config), "maelstrom")
  state.room.players = {}

  state.character.class_key = "sorcerer"
  state.room.thunderhead = true
  equal(spells.select(state, config), "call lightning")
  state.room.mob_count = 1
  state.affects.by_id.brimstone_exhaust = true
  equal(spells.select(state, config), "maelstrom")

  state.character.class_key = "wizard"
  state.affects.by_id.ether_crash = 2
  state.room.mob_count = 4
  equal(spells.select(state, config), "maelstrom")
  spells.on_mob_death(state)
  equal(state.room.mob_count, 3)

  state.vitals.quicken, state.vitals.quicken_active = 9, false
  equal(spells.spell_lag("maelstrom", state, config), 5)
  state.vitals.quicken_active = true
  equal(spells.spell_lag("maelstrom", state, config), 2.5)
end)

test("surge policy and caster special cases match Artemis", function()
  local surge, spells = require("vago.automation.surge"), require("vago.automation.spells")
  local state = {
    character = { name = "Caster", class_key = "mage", level = 125, sublevel = 1, opponent = "enemy" },
    vitals = { mana = 100000, quicken = 0 }, affects = { by_id = {} },
    room = { name = "Open Ground", mob_count = 1, thunderhead = false,
      players = { { name = "1", fullname = "A foe." } } },
    group = { members = { { name = "Caster" } } },
    combat = { active = true, opponent = "enemy", stomper = false },
  }
  local config = {
    automation = { autocast = true, autoaoe = true, autosurge = true, surge = 2,
      cast_spell = "maelstrom", cast_spell_single = "maelstrom", cast_spell_aoe = "meteor swarm" },
    aoe = { excluded_rooms = {}, excluded_mobs = {} },
    modifiers = { arcane_cost = 1, psionic_cost = 1, spell_lag = 1 },
  }
  equal(surge.level("maelstrom", state, config), 4)
  state.vitals.mana = 5000
  equal(surge.level("maelstrom", state, config), 1)
  state.vitals.mana, config.automation.autosurge = 100000, false
  equal(surge.level("maelstrom", state, config), 2)
  config.automation.autosurge = true
  state.character.class_key, config.automation.surge = "cleric", 5
  equal(surge.level("divinity", state, config), 3)

  state.character.class_key, config.automation.surge = "psionicist", 2
  state.character.level, state.character.sublevel = 125, 1
  state.combat.stomper = true
  local action = spells.next_cast(state, config)
  truthy(action ~= nil)
  local cast_command
  for _, step in ipairs(action.steps) do if step.command:find("cast ", 1, true) then cast_command = step.command end end
  equal(cast_command, "cast 'mindwipe'")

  spells.reset_combat()
  state.character.class_key, state.combat.stomper = "stormlord", false
  state.vitals.mana, config.automation.cast_spell = 2000, "call lightning"
  state.affects.by_id = {}
  action = spells.next_cast(state, config)
  equal(action.steps[1].command, "cast 'thunderhead'")
  equal(action.steps[1].expected_lag, 2)
  spells.reset_combat()
  state.room.thunderhead = true
  action = spells.next_cast(state, config)
  cast_command = nil
  for _, step in ipairs(action.steps) do if step.command:find("cast ", 1, true) then cast_command = step.command end end
  equal(cast_command, "cast 'call lightning'")
end)

test("tiered AutoHeal chooses comfort, augment, preach, divinity, and cure light", function()
  local healing = require("vago.automation.healing")
  healing.threshold_cache = {}; healing._random = function() return 0 end
  local member = { name = "Tank", class_key = "warrior", position = "fight",
    hp = 300, maxhp = 1000, hp_percent = 0.30 }
  local state = {
    character = { name = "Healer", class_key = "priest", level = 125 },
    vitals = { mana = 7000 }, room = { zone = "{ LORD } Somewhere" },
    group = { members = { member }, by_name = { tank = member }, injured = 1, critical = 1 },
  }
  local config = {
    automation = { autoheal = true },
    healing = { spell = "auto", target = "lowest", threshold = 0.85, critical = 0.40,
      jitter = 0.05, exclusions = {}, classes = { priest = true } },
    modifiers = { divine_cost = 1, arcane_cost = 1, spell_lag = 1 },
  }
  equal(healing.threshold(state, config), 0.875)
  local action = healing.next_action(state, config)
  equal(action.steps[1].command, "augment 3")
  equal(action.steps[2].command, "cast comfort Tank")

  state.group.injured, state.group.critical = 3, 3
  action = healing.next_action(state, config)
  equal(action.steps[1].command, "augment 2")
  equal(action.steps[2].command, "preach comfort")

  state.character.level, state.vitals.mana = 51, 1000
  state.group.injured, state.group.critical = 1, 1
  member.hp, member.hp_percent = 700, 0.70
  action = healing.next_action(state, config)
  equal(action.steps[1].command, "cast divinity Tank")

  state.character.level = 20
  member.hp, member.hp_percent = 500, 0.50
  action = healing.next_action(state, config)
  equal(action.steps[1].command, "cast 'cure light' Tank")

  state.character.level, state.vitals.mana = 125, 10000
  state.room.zone = "{ LORD } Ctibor  Netherworld"
  action = healing.next_action(state, config)
  equal(action.steps[1].command, "cast divinity Tank")
  equal(healing.minimum_mana(state, { modifiers = { divine_cost = 2, arcane_cost = 1 } }), 5500)
end)

test("healing and rescue respect class gates", function()
  local healing, rescue = require("vago.automation.healing"), require("vago.automation.rescue")
  local state = { character = { class_key = "mage", name = "Caster" }, group = { members = {}, by_name = {} },
    mana_percent = function() return 1 end }
  local config = { automation = { autoheal = true, autorescue = true },
    healing = { min_mana = 0, classes = { priest = true }, target = "lowest", threshold = 1, exclusions = {} },
    rescue = { classes = { warrior = true }, threshold = 1, cooldown = 2 } }
  equal(healing.next_action(state, config), nil)
  equal(rescue.next_action(state, config), nil)
end)

test("Artemis class and race profile defaults", function()
  local defaults = require("vago.data.profile_defaults")
  local sorcerer = defaults.resolve({ name = "Xykoi", class_key = "sorcerer", race = "Elf", level = 125, sublevel = 42 })
  equal(sorcerer.automation.cast_spell, "brimstone")
  equal(sorcerer.automation.autocast, true)
  equal(sorcerer.automation.surge, 2)

  local mage = defaults.resolve({ name = "Mage", class_key = "mage", race = "Elf", level = 125, sublevel = 501 })
  equal(mage.automation.cast_spell, "void seeker")
  equal(mage.automation.cast_spell_aoe, "banshee wail")
  local hero_sorcerer = defaults.resolve({ name = "Hero", class_key = "sorcerer", race = "Elf", level = 51, sublevel = 101 })
  equal(hero_sorcerer.automation.cast_spell, "torment")

  local priest = defaults.resolve({ name = "Healer", class_key = "priest", race = "Elf", level = 125, sublevel = 1 })
  equal(priest.automation.autoheal, true)
  equal(priest.automation.kill_command, "")
  local stormlord = defaults.resolve({ name = "Storm", class_key = "stormlord", race = "Elf", level = 125, sublevel = 1 })
  equal(stormlord.automation.autokill, false)
  local hero_stormlord = defaults.resolve({ name = "StormHero", class_key = "stormlord", race = "Elf", level = 51, sublevel = 200 })
  equal(hero_stormlord.automation.cast_spell, "disintegrate")
  equal(hero_stormlord.automation.cast_spell_single, "disintegrate")
  equal(hero_stormlord.automation.cast_spell_aoe, "")
  local troll = defaults.resolve({ name = "Tank", class_key = "soldier", race = "Troll", level = 125, sublevel = 1 })
  equal(troll.automation.autoskill, true)
  equal(troll.automation.skill, "focus")
  equal(troll.automation.autoracial, true)
  equal(troll.automation.autofrenzy, true)
end)

test("saved combat preferences do not leak between characters", function()
  rune = require("tests.rune_stub").new()
  local state = require("vago.core.state")
  local config = require("vago.core.config")
  local defaults = require("vago.data.profile_defaults")
  state.reset()
  Vago = { state = state }
  config.load({})

  state.character = { name = "Xykoi", class = "Sorcerer", class_key = "sorcerer",
    race = "Elf", level = 125, sublevel = 42,
    raw = { race = "Elf", level = "125", sublevel = "42" } }
  defaults.initialized = nil
  truthy(defaults.apply(state.character, config))
  equal(config.automation.cast_spell, "brimstone")
  config.set("automation.surge", 5)
  equal(rune.store.get("vago.preferences").__character_identity, "Xykoi|sorcerer|elf")

  state.character = { name = "Tempest", class = "Stormlord", class_key = "stormlord",
    race = "Elf", level = 51, sublevel = 200,
    raw = { race = "Elf", level = "51", sublevel = "200" } }
  truthy(defaults.apply(state.character, config))
  equal(config.automation.cast_spell, "disintegrate")
  equal(config.automation.cast_spell_single, "disintegrate")
  equal(config.automation.cast_spell_aoe, "")
  equal(config.automation.surge, 1)
end)

test("chat classification and filter groups", function()
  local chat = require("vago.ui.chat")
  equal(chat.kind("*Leader* tells the group 'north'"), "Group")
  equal(chat.kind("You tell the group 'north'"), "Group")
  equal(chat.kind("Xykoi tells you 'hello'"), "Tell")
  equal(chat.kind("Xykoi is asleep, but you tell Xykoi 'hello'"), "Tell")
  equal(chat.kind("Vagonuth buddychats 'hello'"), "Buddy")
  equal(chat.kind("Someone herochats 'hello'"), "Hero")
  equal(chat.kind("You say 'hello'"), "Say")
  equal(chat.kind("[HERO INFO]: Someone has entered AVATAR."), "Info")
  equal(chat.kind("[LORD INFO]: Someone has shifted."), "Info")
  truthy(chat.matches("All", "Tell"))
  truthy(not chat.matches("All", "Info"))
  truthy(chat.matches("Public", "Public"))
  truthy(chat.matches("Public", "Hero"))
  truthy(chat.matches("Public", "Team"))
  truthy(not chat.matches("Public", "Say"))
  truthy(not chat.matches("Public", "Group"))
end)

test("chat dropdown lifecycle, sizing, filtering, and zero idle work", function()
  rune = require("tests.rune_stub").new()
  package.loaded["vago.ui.chat"] = nil
  local chat = require("vago.ui.chat")
  local status = require("vago.ui.status")
  Vago = { config = { ui = { chat = false } }, ui = { chat = chat, status = status } }

  chat.setup()
  equal(rune.pane.chat, nil)
  equal(rune.trigger._registry.by_name["vago-chat-capture"], nil)
  equal(rune.ui._registry.by_name["vago-chat-tabs"], nil)
  equal(rune.bindings.by_name["vago-chat-toggle"], nil)
  equal(rune.bindings.by_name["vago-chat-all"], nil)

  chat.setup(true)
  truthy(rune.pane.chat ~= nil)
  truthy(rune.trigger._registry.by_name["vago-chat-capture"] ~= nil)
  truthy(rune.ui._registry.by_name["vago-chat-tabs"] ~= nil)
  truthy(rune.bindings.by_name["vago-chat-toggle"] ~= nil)
  truthy(rune.bindings.by_name["vago-chat-info"] ~= nil)
  local capture_handle = rune.trigger._registry.by_name["vago-chat-capture"]
  local tabs_handle = rune.ui._registry.by_name["vago-chat-tabs"]
  local toggle_handle = rune.bindings.by_name["vago-chat-toggle"]
  local all_handle = rune.bindings.by_name["vago-chat-all"]
  equal(chat.display, "closed")
  equal(rune.ui.current_layout.top, nil)

  chat.write("*Leader* tells the group 'north'")
  chat.write("Friend buddychats 'hello'")
  chat.write("Someone chats 'public'")
  chat.write("Someone herochats 'hero'")
  chat.write("You say 'nearby'")
  chat.write("Friend tells you 'private'")
  chat.write("[HERO INFO]: Someone has entered AVATAR.")
  equal(#chat.history, 7)
  equal(#rune.pane.chat.lines, 6)

  rune.bindings.by_name["vago-chat-group"].action()
  equal(chat.display, "compact")
  equal(chat.view, "Group")
  truthy(rune.pane.chat.visible)
  equal(#rune.pane.chat.lines, 1)
  equal(#rune.ui.current_layout.top, 2)
  equal(rune.ui.current_layout.top[2].height, 9)

  rune.bindings.by_name["vago-chat-toggle"].action()
  equal(chat.display, "expanded")
  equal(rune.ui.current_layout.top[2].height, 19)
  rune.bindings.by_name["vago-chat-toggle"].action()
  equal(chat.display, "closed")
  equal(rune.ui.current_layout.top, nil)
  truthy(not rune.pane.chat.visible)

  rune.bindings.by_name["vago-chat-info"].action()
  equal(chat.display, "compact")
  equal(chat.view, "Info")
  equal(#rune.pane.chat.lines, 1)
  rune.bindings.by_name["vago-chat-public"].action()
  equal(#rune.pane.chat.lines, 2)
  rune.bindings.by_name["vago-chat-all"].action()
  equal(#rune.pane.chat.lines, 6)
  local tabs = rune.ui._registry.by_name["vago-chat-tabs"].action()
  truthy(tabs:find("F1 All", 1, true) ~= nil)
  truthy(tabs:find("F5 INFO", 1, true) ~= nil)

  chat.disable()
  equal(#chat.history, 0)
  equal(#rune.pane.chat.lines, 0)
  truthy(not rune.pane.chat.visible)
  truthy(capture_handle.removed)
  truthy(tabs_handle.removed)
  truthy(toggle_handle.removed)
  truthy(all_handle.removed)
  equal(rune.ui.current_layout.top, nil)
  truthy(not chat.write("Someone chats 'ignored'"))
  equal(#chat.history, 0)

  chat.setup(true)
  truthy(rune.trigger._registry.by_name["vago-chat-capture"] ~= nil)
  truthy(rune.bindings.by_name["vago-chat-all"] ~= nil)
  chat.disable()
end)

test("leader dispatcher rejects nonleaders and unknown commands", function()
  local leader = require("vago.commands.leader")
  leader.registry = {}
  Vago = { config = { leader = { enabled = true } }, state = { group = { leader = "Tank" } }, events = { emit = function() end } }
  local called = false
  leader.register("stand", function() called = true; return true end)
  local ok, reason = leader.dispatch("Intruder", "stand"); equal(ok, false); equal(reason, "unauthorized"); equal(called, false)
  ok, reason = leader.dispatch("Tank", "arbitrary lua text"); equal(ok, false); equal(reason, "unknown command")
  truthy(leader.dispatch("Tank", "stand")); equal(called, true)
end)

test("bootstrap registers exact GMCP handlers and replays payloads", function()
  rune = require("tests.rune_stub").new()
  rune.state.connected = false
  rune.state.address = "avatar.outland.org:3000"
  -- Reproduce older Rune's /reload bug: the socket still accepts GMCP while
  -- the newly loaded Lua VM incorrectly reports negotiation as disabled.
  rune.gmcp.enabled = false
  for key, value in pairs({
    name = "Vagonuth", class = "Mag", class_key = "mage", race = "Elf",
    level = "125", sublevel = "42", alignment = "0", hitroll = "0", damroll = "0", armor = "0",
  }) do rune.session.set("vago.character." .. key, value) end
  Vago = nil
  package.loaded["vago.bootstrap"] = nil
  local actions = require("vago.core.actions")
  actions._send = function(command) return rune.send_raw(command) end
  actions._timer_after = function(seconds, callback, opts) return rune.timer.after(seconds, callback, opts) end
  dofile("init.lua")
  equal(#rune.gmcp._registry.items, 8)
  local command_help = rune.alias._registry.by_name["vago-cmds"]
  truthy(command_help)
  local echoes_before = #rune.echoed
  command_help.action("")
  truthy(#rune.echoed > echoes_before + 10)
  local found_autocast = false
  for _, line in ipairs(rune.echoed) do
    if line:find("autocast", 1, true) then found_autocast = true; break end
  end
  truthy(found_autocast)
  local autocast = rune.alias._registry.by_name["vago-ac"]
  local autocast_echoes = #rune.echoed
  autocast.action("")
  truthy(#rune.echoed >= autocast_echoes + 5)
  local found_surge, found_auto_surge, found_aoe = false, false, false
  for index = autocast_echoes + 1, #rune.echoed do
    if rune.echoed[index]:find("Surge level", 1, true) then found_surge = true end
    if rune.echoed[index]:find("Auto surge", 1, true) then found_auto_surge = true end
    if rune.echoed[index]:find("Automated AOE", 1, true) then found_aoe = true end
    truthy(not rune.echoed[index]:find("Current selection", 1, true))
  end
  truthy(found_surge); truthy(found_auto_surge); truthy(found_aoe)
  local chatwindow = rune.alias._registry.by_name["vago-chat"]
  truthy(chatwindow ~= nil)
  equal(chatwindow.pattern, "chatwindow")
  chatwindow.action("on")
  truthy(rune.bindings.by_name["vago-chat-toggle"] ~= nil)
  truthy(rune.pane.chat ~= nil)
  equal(#rune.trigger._registry.items >= 1, true)
  equal(Vago.state.session.connected, true)
  equal(Vago.state.session.gmcp, true)
  equal(#rune.gmcp.sent, 7)
  local refresh_echoes = #rune.echoed
  rune.command._registry.by_name["vago"].action("refresh")
  equal(#rune.gmcp.sent, 14)
  truthy(rune.echoed[refresh_echoes + 1]:find("requested 6 state packages", 1, true) ~= nil)
  local housekeeping = rune.timer._registry.by_name["vago-housekeeping"]
  truthy(housekeeping ~= nil)
  housekeeping.action()
  equal(#rune.gmcp.sent, 15)
  equal(rune.gmcp.sent[15][1], "Char.Group.List")
  local fixture = dofile("tests/fixtures/avatar.lua")
  rune.gmcp.emit("Char.Vitals", fixture.vitals)
  rune.gmcp.emit("Room.Info", fixture.room)
  rune.gmcp.emit("Room.Players", fixture.players)
  rune.gmcp.emit("Char.Items.List", fixture.items)
  rune.gmcp.emit("Char.Group.List", fixture.group)
  rune.gmcp.emit("Char.Status", fixture.status)
  equal(Vago.state.character.name, "Vagonuth")
  equal(Vago.state.character.class_key, "mage")
  equal(Vago.state.vitals.hp, 875)
  equal(Vago.state.group.leader, "Tank")
  equal(Vago.state.affects.by_id.sanctuary, 12)
  equal(Vago.state.room.thunderhead, true)
  equal(Vago.state.combat.active, true)
  equal(Vago.automation.combat.class_name, "mage")
  equal(Vago.config.automation.cast_spell, "maelstrom")
  equal(rune.session.get("vago.character.name"), "Vagonuth")
  equal(rune.session.get("vago.character.class_key"), "mage")
  Vago.state.character.name, Vago.state.character.class, Vago.state.character.class_key = "", "", ""
  truthy(Vago.gmcp.character.restore())
  equal(Vago.state.character.name, "Vagonuth")
  equal(Vago.state.character.class_key, "mage")
  equal(Vago.state.character.raw.restored, true)

  rune.gmcp.emit("Char.Items.Remove", { location = "room", item = { name = "a thunderhead" } })
  equal(Vago.state.room.thunderhead, false)
  rune.gmcp.emit("Char.Items.Add", { location = "room", item = { name = "a thunderhead" } })
  equal(Vago.state.room.thunderhead, true)

  local quicken_on = rune.trigger._registry.by_name["vago-quicken-on-start"]
  local quicken_off = rune.trigger._registry.by_name["vago-quicken-off"]
  truthy(quicken_on ~= nil); truthy(quicken_off ~= nil)
  quicken_on.action(); equal(Vago.state.vitals.quicken_active, true)
  quicken_off.action(); equal(Vago.state.vitals.quicken_active, false)

  local autorescue = rune.alias._registry.by_name["vago-ar"]
  truthy(autorescue ~= nil)
  local rescue_help_start = #rune.echoed
  autorescue.action("")
  local found_rescue_add, found_rescue_auto = false, false
  for index = rescue_help_start + 1, #rune.echoed do
    if rune.echoed[index]:find("ar add", 1, true) then found_rescue_add = true end
    if rune.echoed[index]:find("ar auto", 1, true) then found_rescue_auto = true end
  end
  truthy(found_rescue_add); truthy(found_rescue_auto)

  autorescue.action("auto")
  truthy(Vago.config.rescue.list.sleeper)
  equal(Vago.config.rescue.list.tank, nil)
  autorescue.action("clear")
  autorescue.action("add Tank")
  autorescue.action("add Sleeper")
  truthy(Vago.config.rescue.list.tank)
  truthy(Vago.config.rescue.list.sleeper)
  -- Ordinary autorescue has no target HP threshold. It reacts to the direct
  -- attack line, even when the listed groupmate is still at full health, and
  -- batches candidates briefly so the lowest current raw HP is attempted first.
  equal(Vago.automation.rescue.select_target(Vago.state, Vago.config), nil)
  autorescue.action("on")
  local tank = Vago.state.group.by_name.tank
  local sleeper = Vago.state.group.by_name.sleeper
  tank.hp, tank.maxhp, tank.hp_percent, tank.position = 1000, 1000, 1, "stand"
  sleeper.hp, sleeper.maxhp, sleeper.hp_percent, sleeper.position = 100, 1000, 0.1, "sleep"
  local original_class = Vago.state.character.class_key
  Vago.state.character.class_key = "warrior"
  Vago.actions.reset()
  local rescue_sent = #rune.sent
  local accepted = Vago.automation.rescue.on_attack("slash", "Tank")
  truthy(accepted)
  accepted = Vago.automation.rescue.on_attack("claw", "Sleeper")
  truthy(accepted)
  local batch = rune.timer._registry.by_name["vago-rescue-batch"]
  truthy(batch ~= nil)
  batch.action()
  equal(rune.sent[rescue_sent + 1], "rescue Sleeper")
  truthy(rune.trigger._registry.by_name["vago-autorescue-attack"] ~= nil)

  Vago.actions.reset()
  Vago.automation.rescue.reset_combat()
  local ignored, reason = Vago.automation.rescue.on_attack("meteor swarm", "Tank")
  equal(ignored, false); equal(reason, "area-or-empty")
  Vago.state.vitals.hp = 10
  ignored, reason = Vago.automation.rescue.on_attack("slash", "Tank")
  equal(ignored, false); equal(reason, "self-hp")
  Vago.state.vitals.hp = 875

  -- ar mon is the sole target-HP threshold mode and works even before this
  -- character has entered combat. It switches itself off after a rescue.
  Vago.state.vitals.monitor, Vago.state.vitals.monitor_hp, Vago.state.vitals.monitor_maxhp = "Tank", 24, 100
  Vago.config.rescue.monitor_enabled = true
  local was_active = Vago.state.combat.active
  Vago.state.combat.active = false
  local monitor_action = Vago.automation.combat.next_action()
  equal(monitor_action.target, "Tank")
  equal(monitor_action.source, "monitor")
  Vago.automation.rescue.on_rescued("Tank")
  equal(Vago.config.rescue.monitor_enabled, false)
  Vago.state.combat.active = was_active
  Vago.state.character.class_key = original_class

  local rescue_status_start = #rune.echoed
  autorescue.action("")
  local attack_status, target_threshold = false, false
  for index = rescue_status_start + 1, #rune.echoed do
    if rune.echoed[index]:find("rescue when attacked", 1, true) then attack_status = true end
    if rune.echoed[index]:find("rescue below 55%", 1, true) then target_threshold = true end
  end
  truthy(attack_status); equal(target_threshold, false)
  autorescue.action("remove Tank")
  autorescue.action("remove Sleeper")
  equal(Vago.config.rescue.list.tank, nil)
  equal(Vago.config.rescue.list.sleeper, nil)

  -- AVATAR may send an empty or partial Char.Status while reconnecting. It
  -- must not erase identity or affects already established by a full update.
  rune.gmcp.emit("Char.Status", {})
  equal(Vago.state.character.name, "Vagonuth")
  equal(Vago.state.character.class_key, "mage")
  equal(Vago.state.character.opponent, "a test dummy")
  equal(Vago.state.affects.by_id.sanctuary, 12)
  rune.gmcp.emit("Char.Status", { character_name = "", class = "", opponent_name = "" })
  equal(Vago.state.character.name, "Vagonuth")
  equal(Vago.state.character.class_key, "mage")
  equal(Vago.state.character.opponent, "")
  equal(Vago.state.combat.active, false)
  rune.gmcp.emit("Char.Status", "")
  equal(Vago.state.character.name, "Vagonuth")

  -- Rune restores its temporary search path after initial script loading. Lazy
  -- class policies must still resolve from Vago.package_root afterward.
  package.loaded["vago.automation.classes.mage"] = nil
  package.loaded["vago.automation.classes.priest"] = nil
  local original_path = package.path
  package.path = "sentinel"
  local policy = Vago.automation.combat.load_class("priest")
  package.path = original_path
  equal(policy.name, "priest")
  Vago.automation.combat.load_class(Vago.state.character.class_key)
end)

test("priority battle text starts casting and gates groupmate starts to Solitude", function()
  local state = Vago.state
  state.set_combat(false, "", "test")
  state.character.opponent = ""
  state.vitals.lag, state.vitals.mana = 0, 1000
  Vago.actions.reset()

  local group_strike = rune.trigger._registry.by_name["vago-combat-groupmate-strike"]
  local condition = rune.trigger._registry.by_name["vago-combat-condition-1"]
  local flow = rune.trigger._registry.by_name["vago-combat-your-attack"]
  local finish = rune.trigger._registry.by_name["vago-combat-finish-8"]
  truthy(group_strike ~= nil); truthy(condition ~= nil); truthy(flow ~= nil); truthy(finish ~= nil)

  local sent_before = #rune.sent
  group_strike.action({ "Tank", "attack" })
  equal(state.combat.active, false)
  equal(#rune.sent, sent_before)

  condition.action()
  equal(state.combat.active, true)
  truthy(#rune.sent > sent_before, "combat start did not submit an autocast")
  truthy(rune.sent[sent_before + 1]:find("cast ", 1, true) ~= nil)
  finish.action()
  equal(state.combat.active, false)
  Vago.actions.reset()

  state.affects.by_id.solitude = true
  group_strike.action({ "Tank", "attack" })
  equal(state.combat.active, true)
  finish.action()
  Vago.actions.reset()
  state.affects.by_id.solitude = nil

  flow.action({}, { line = { clean = function()
    return "Your attack flow is enhanced for identical cutting weapons of weight 10."
  end } })
  equal(state.combat.active, false)
  condition.action()
  equal(state.combat.active, true)
  rune.trigger._registry.by_name["vago-combat-end"].action()
  equal(state.combat.active, false)
  Vago.actions.reset()
end)

test("autokill authenticates leader emotes and applies Artemis killstyle rules", function()
  local trigger = rune.trigger._registry.by_name["vago-autokill-leader-emote"]
  truthy(trigger ~= nil)
  local state, config = Vago.state, Vago.config
  local original = {
    name = state.character.name, class_key = state.character.class_key,
    level = state.character.level, sublevel = state.character.sublevel,
    hp = state.vitals.hp, combat = state.combat.active,
    autokill = config.automation.autokill, autotarget = config.automation.autotarget,
    killstyle = config.automation.kill_command,
  }
  state.combat.active = false
  config.automation.autokill, config.automation.autotarget = true, false
  config.automation.kill_command = "bash"

  local function fire(attacker, target)
    Vago.actions.reset()
    local before = #rune.sent
    trigger.action({ attacker, target })
    return rune.sent[before + 1]
  end

  local accepted, reason = Vago.automation.autoattack.on_leader_kill("Tank", "a test dummy")
  truthy(accepted, "autokill rejected leader: " .. tostring(reason))
  Vago.actions.reset()
  equal(fire("Tank", "a test dummy"), "bash a test dummy")
  equal(fire("Intruder", "a test dummy"), nil)
  config.automation.autotarget = true
  equal(fire("Tank", "a test dummy"), nil)
  config.automation.autotarget = false
  state.combat.active = true
  equal(fire("Tank", "a test dummy"), nil)
  state.combat.active = false
  state.character.name = "Tank"
  equal(fire("Tank", "a test dummy"), nil)
  state.character.name = original.name

  config.automation.kill_command = "pounce"
  state.vitals.hp = 400
  equal(fire("Tank", "a test dummy"), "kill a test dummy")
  config.automation.kill_command = "shadowcast"
  state.character.class_key, state.character.level, state.character.sublevel = "black_circle_initiate", 51, 102
  state.vitals.hp = 875
  equal(fire("Tank", "a test dummy"), "shadowcast fear a test dummy")
  state.character.class_key = "mage"
  equal(fire("Tank", "a test dummy"), "surp a test dummy")

  config.automation.autokill = false
  equal(fire("Tank", "a test dummy"), nil)
  config.automation.autokill = original.autokill
  config.automation.autotarget = original.autotarget
  config.automation.kill_command = original.killstyle
  state.character.name, state.character.class_key = original.name, original.class_key
  state.character.level, state.character.sublevel = original.level, original.sublevel
  state.vitals.hp, state.combat.active = original.hp, original.combat
end)

test("root entry point adds its own module paths", function()
  local original_path = package.path
  package.path = "sentinel"
  dofile("./init.lua")
  truthy(package.path:find("./?.lua;./?/init.lua;", 1, true) == 1)
  package.path = original_path
end)

test("cmds aliases provide Artemis-style help without Vago brackets", function()
  local names = {
    "vago-autokill", "vago-autoattack", "vago-killstyle", "vago-ks",
    "vago-ac", "vago-aoe", "vago-as", "vago-ah", "vago-at", "vago-ar", "vago-autobuff", "vago-autofrenzy",
    "vago-autosurge", "vago-asurge", "vago-surge-1", "vago-surge-s1",
    "vago-autostance", "vago-stance", "vago-chat", "vago-status-alias", "vago-cmds", "vago-password",
    "vago-preachup",
  }
  for _, name in ipairs(names) do truthy(rune.alias._registry.by_name[name] ~= nil, "missing alias " .. name) end

  local first = #rune.echoed + 1
  for _, name in ipairs({
    "vago-autokill", "vago-killstyle", "vago-ac", "vago-aoe", "vago-as", "vago-ah", "vago-at", "vago-ar", "vago-autobuff", "vago-autofrenzy",
    "vago-autosurge", "vago-autostance", "vago-stance", "vago-chat",
    "vago-status-alias", "vago-cmds",
  }) do
    rune.alias._registry.by_name[name].action("")
  end
  for index = first, #rune.echoed do
    truthy(rune.echoed[index]:sub(1, 6) ~= "[Vago]", "legacy [Vago] prefix in: " .. rune.echoed[index])
  end

  local cmds_start = #rune.echoed + 1
  rune.alias._registry.by_name["vago-cmds"].action("")
  local found_autokill, found_killstyle, found_pwd = false, false, false
  for index = cmds_start, #rune.echoed do
    if rune.echoed[index]:find("autokill", 1, true) then found_autokill = true end
    if rune.echoed[index]:find("killstyle", 1, true) then found_killstyle = true end
    if rune.echoed[index]:find("pwd", 1, true) then found_pwd = true end
  end
  truthy(found_autokill); truthy(found_killstyle); truthy(found_pwd)

  rune.alias._registry.by_name["vago-autokill"].action("off")
  equal(Vago.config.automation.autokill, false)
  rune.alias._registry.by_name["vago-autoattack"].action("on")
  equal(Vago.config.automation.autokill, true)
  rune.alias._registry.by_name["vago-ks"].action("backstab")
  equal(Vago.config.automation.kill_command, "backstab")
  rune.alias._registry.by_name["vago-at"].action("delay 2.5")
  equal(Vago.config.targeting.delay, 2.5)
  rune.alias._registry.by_name["vago-at"].action("hp 60")
  equal(Vago.config.targeting.min_hp, 0.60)
  rune.alias._registry.by_name["vago-ah"].action("exclude Sleeper")
  truthy(Vago.config.healing.exclusions.Sleeper)
  rune.alias._registry.by_name["vago-ah"].action("inc Sleeper")
  equal(Vago.config.healing.exclusions.Sleeper, nil)
  rune.alias._registry.by_name["vago-as"].action("shield block")
  equal(Vago.config.automation.skill, "shield block")
  rune.alias._registry.by_name["vago-autostance"].action("on")
  equal(Vago.config.automation.autostance, true)
  rune.alias._registry.by_name["vago-stance"].action("tiger stance")
  equal(Vago.config.automation.stance, "tiger stance")
  rune.alias._registry.by_name["vago-asurge"].action("off")
  equal(Vago.config.automation.autosurge, false)
  rune.alias._registry.by_name["vago-autofrenzy"].action("on")
  equal(Vago.config.automation.autofrenzy, true)
  rune.alias._registry.by_name["vago-autofrenzy"].action("off")
  rune.alias._registry.by_name["vago-aoe"].action("off")
  equal(Vago.config.automation.autoaoe, false)
  rune.alias._registry.by_name["vago-aoe"].action("on")
  equal(Vago.config.automation.autoaoe, true)
end)

test("status identity follows connection and character state", function()
  local status = require("vago.ui.status")
  Vago.state.character.name = "Vagonuth"
  rune.state.connected = false
  Vago.state.session.connected = false
  truthy(status.render().left:find("Disconnected", 1, true) == 1)
  rune.state.connected = true
  Vago.state.session.connected = true
  truthy(status.render().left:find("Vagonuth", 1, true) == 1)
  Vago.state.vitals.position, Vago.state.room.name = "stand", "Test Chamber"
  truthy(status.render().center:find("STAND: Test Chamber", 1, true) ~= nil)
  rune.state.connected = false
  Vago.state.session.connected = true
  truthy(status.render().left:find("Vagonuth", 1, true) == 1)
  Vago.state.combat.active, Vago.state.combat.opponent = true, "a test dummy"
  Vago.state.character.opponent_hp, Vago.state.character.opponent_maxhp = 75, 100
  Vago.config.automation.autotarget = true
  Vago.config.automation.autocast = true
  Vago.config.automation.autoheal = true
  Vago.config.automation.autoskill = true
  Vago.config.automation.autorescue = true
  local rendered = status.render()
  truthy(rendered.center:find("COMBAT: a test dummy (75%)", 1, true) ~= nil)
  truthy(rendered.right:find("[CHST] AR lag:", 1, true) ~= nil)
end)

test("affect status selects class and race rows and formats active, cooldown, missing, and harmful states", function()
  local state, panel = Vago.state, Vago.ui.affect_status
  local old_character, old_vitals, old_affects = state.character, state.vitals, state.affects
  state.character = { name = "Shield", class = "Paladin", class_key = "paladin",
    race = "Troll", level = 125, sublevel = 250 }
  state.vitals = { oath = "destruction" }
  state.affects = {
    by_id = { sanctuary = 10, awen = 10, fervor = 8, stance_protective_exhaust = 3,
      racial_revival_fatigue = 7, poison = 4, strange_blessing = true, regeneration = 6,
      detect_invis = 10, holy_aura = 10, infravision = 10, protection_evil = 10 },
    raw = { ["Spell: sanctuary"] = "for 10 hours", ["Spell: moon sparkle"] = "for 9 hours" },
  }

  local sections = panel.build(state)
  local found = {}
  for _, section in ipairs(sections) do
    for _, row in ipairs(section.rows) do found[row.label] = row end
  end
  equal(found.Sanctuary.value, "10"); equal(found.Sanctuary.condition, "active")
  equal(found.Fervor.value, "8"); equal(found.Frenzy, nil)
  equal(found.Protective.value, "cd 3"); equal(found.Protective.condition, "cooldown")
  equal(found["Racial Revival"].value, "cd 7")
  equal(found.Poison.value, "4"); equal(found.Poison.condition, "warning")
  equal(found.Oath.value, "destruction")
  equal(found["Strange Blessing"], nil)
  equal(found["Moon Sparkle"], nil)
  equal(found.Regeneration.value, "6")
  equal(found["Detect Invis"], nil)
  equal(found["Holy Aura"], nil)
  equal(found.Infravision, nil)
  equal(found["Protection Evil"], nil)

  local rendered = panel.render(state, { columns = 2, width = 34 })
  local text = table.concat(rendered, "\n")
  truthy(text:find("AFFECTS - Paladin / Troll", 1, true) ~= nil)
  truthy(text:find("Sanctuary", 1, true) ~= nil)
  truthy(text:find("....", 1, true) ~= nil)
  equal(rune.alias._registry.by_name["vago-affects"], nil)
  truthy(rune.command._registry.by_name["affects"] ~= nil)
  local before = #rune.echoed
  local callback_result = rune.command._registry.by_name["affects"].action("1")
  equal(callback_result, nil)
  truthy(#rune.echoed > before + 5)

  state.character, state.vitals, state.affects = old_character, old_vitals, old_affects
end)

test("Pain Elemental affects follow the active Artemis racial alignment", function()
  local affects, panel = require("vago.data.affects"), Vago.ui.affect_status
  local normalized = affects.normalize({
    ["Spell: racial alignment to water"] = "for 12 hours",
    ["Spell: racial liquify"] = "for 8 hours",
    ["Racial sweep fatigue"] = "for 3 hours",
    ["Racial airdome fatigue"] = "for 4 hours",
  })
  local state = {
    character = { class = "Mage", class_key = "mage", race = "Pain Elemental", level = 125, sublevel = 1 },
    vitals = {}, affects = normalized,
  }
  local sections, race_section = panel.build(state)
  for _, value in ipairs(sections) do if value.name == "RACE - Pain Elemental" then race_section = value end end
  truthy(race_section ~= nil)
  local found = {}
  for _, row in ipairs(race_section.rows) do found[row.label] = row end
  equal(found["Alignment - Water"].value, "12")
  equal(found.Liquify.value, "8")
  equal(found.Sweep.value, "cd 3")
  equal(found.Airdome.value, "cd 4")
  equal(found["Pain Aura"], nil)
  equal(found.Firering, nil)

  state.affects = affects.normalize({ ["Racial align fatigue"] = "for 6 hours",
    ["Spell: racial pain aura"] = "for 9 hours" })
  sections, race_section = panel.build(state), nil
  for _, value in ipairs(sections) do if value.name == "RACE - Pain Elemental" then race_section = value end end
  found = {}
  for _, row in ipairs(race_section.rows) do found[row.label] = row end
  equal(found["Alignment - Off"].value, "cd 6")
  equal(found["Pain Aura"].value, "9")
  equal(found.Liquify, nil)
end)

test("Artemis generic active labels and Commune are fully represented", function()
  local affects, panel = require("vago.data.affects"), Vago.ui.affect_status
  local normalized = affects.normalize({
    ["Spell: regeneration"] = "for 5 hours",
    ["Spell: endurance"] = "for 5 hours",
    ["Spell: black glow"] = "continuous",
    ["Spell: racial heraldry"] = "for 5 hours",
    ["Spell: artificer blessing aura"] = "for 5 hours",
    ["Spell: discordia aura"] = "for 5 hours",
    ["Spell: divine adjutant aura"] = "for 5 hours",
    ["Spell: grim harvest aura"] = "for 5 hours",
    ["Spell: hallowed nimbus aura"] = "for 5 hours",
    ["Spell: aura protection"] = "for 5 hours",
    ["Spell: sylvan benediction aura"] = "for 5 hours",
    ["Spell: rampage aura"] = "for 5 hours",
    ["Spell: malice aura"] = "for 5 hours",
    ["Spell: intervention"] = "for 5 hours",
    ["Spell: solitude"] = "for 5 hours",
    ["Spell: thousand cuts"] = "for 5 hours",
    ["Spell: hand of god"] = "for 5 hours",
    ["Spell: commune"] = "for 5 hours",
  })
  local state = {
    character = { class = "Mage", class_key = "mage", race = "Human", level = 125, sublevel = 1 },
    vitals = {}, affects = normalized,
  }
  local by_section = {}
  for _, section in ipairs(panel.build(state)) do by_section[section.name] = section end
  local core, other = {}, {}
  for _, row in ipairs(by_section.CORE.rows) do core[row.label] = row end
  for _, row in ipairs(by_section["OTHER ACTIVE"].rows) do other[row.label] = row end
  equal(core.Commune.value, "5")
  local expected = {
    "Regeneration", "Endurance", "Black Glow", "Heraldry", "Artificer Blessing Aura",
    "Discordia Aura", "Divine Adjutant Aura", "Grim Harvest Aura", "Hallowed Nimbus Aura",
    "Protective Vigil Aura", "Sylvan Benediction Aura", "Unholy Rampage Aura", "Malice Aura",
    "Intervention", "Solitude", "Thousand Cuts", "HOG",
  }
  equal(#by_section["OTHER ACTIVE"].rows, #expected)
  for _, label in ipairs(expected) do truthy(other[label] ~= nil, label .. " missing from OTHER ACTIVE") end
  equal(by_section["ACTIVE WARNINGS"], nil)
end)

test("leader portal phrases are authenticated and safely normalized", function()
  local leader, state = Vago.commands.leader, Vago.state
  local old_leader = state.group.leader
  state.group.leader = "Tank"
  state.session.connected, state.vitals.lag, state.vitals.position = true, 0, "stand"

  Vago.actions.reset()
  local before = #rune.sent
  truthy(leader.dispatch("Tank", "enter portal"))
  equal(rune.sent[before + 1], "enter portal")

  Vago.actions.reset()
  before = #rune.sent
  truthy(leader.dispatch("Tank", "ente /r/portal"))
  equal(rune.sent[before + 1], "enter |r|portal")

  Vago.actions.reset()
  before = #rune.sent
  local accepted, reason = leader.dispatch("Intruder", "enter portal")
  equal(accepted, false); equal(reason, "unauthorized"); equal(#rune.sent, before)
  accepted, reason = leader.dispatch("Tank", "enter portal now")
  equal(accepted, false); equal(reason, "command unavailable"); equal(#rune.sent, before)
  accepted, reason = leader.dispatch("Tank", "send arbitrary command")
  equal(accepted, false); equal(reason, "command unavailable")
  state.group.leader = old_leader
end)

test("Priest preachup and follower PreachUp preserve Artemis ordering and class buffs", function()
  local state, config, preachup = Vago.state, Vago.config, Vago.automation.preachup
  local old_character, old_vitals, old_affects, old_group = state.character, state.vitals, state.affects, state.group
  local old_preachup = require("vago.core.util").copy(config.preachup)

  state.character = { name = "Testpriest", class = "Priest", class_key = "priest",
    race = "Human", level = 125, sublevel = 300, alignment = 0, armor = 0 }
  state.vitals = { hp = 10000, maxhp = 10000, mana = 4000, maxmana = 10000,
    move = 1000, maxmove = 1000, lag = 0, position = "sleep", monitor = "",
    surge = 0, augment = 0, quicken = 0 }
  state.affects = { raw = {}, by_id = {} }
  state.group = { members = {}, by_name = {}, leader = "" }
  state.session.connected = true

  Vago.actions.reset()
  local first = #rune.sent + 1
  truthy(preachup.preach_group())
  for _ = 1, 10 do if Vago.actions.inflight then Vago.actions.complete("test") end end
  local expected = {
    "wake", "gtell Spells incoming, sanctuary is last",
    "preach iron skin", "preach holy sight", "preach water breathing",
    "preach fortitudes", "preach foci", "preach aegis", "preach sanctuary", "sleep",
  }
  for index, command in ipairs(expected) do equal(rune.sent[first + index - 1], command) end

  state.character = { name = "Testsorc", class = "Sorcerer", class_key = "sorcerer",
    race = "Drow", level = 125, sublevel = 200, alignment = -500, armor = 0 }
  state.vitals = { hp = 10000, maxhp = 10000, mana = 12000, maxmana = 12000,
    move = 500, maxmove = 500, lag = 0, position = "stand", monitor = "",
    surge = 5, augment = 3, quicken = 2 }
  state.affects = { raw = {}, by_id = {} }
  state.group = {
    members = {
      { name = "Testsorc", class_key = "sorcerer", maxhp = 10000 },
      { name = "Dancer", class_key = "bladedancer", maxhp = 8000 },
    },
    by_name = { testsorc = {}, dancer = {} }, leader = "Tank",
  }
  config.preachup.mday, config.preachup.custom = true, {}
  local commands = preachup.build()
  local found = {}
  for _, command in ipairs(commands) do found[command] = true end
  truthy(found["cast 'dark embrace'"])
  truthy(found["cast mystical"])
  truthy(found["cast 'vile philosophy'"])
  truthy(found["cast 'death shroud'"])
  truthy(found["cast 'summon necrit'"])
  truthy(found["cast 'protection good'"])
  truthy(found["surge off"]); truthy(found["augment off"]); truthy(found["quicken off"])
  truthy(found["monitor Dancer"])

  config.preachup = old_preachup
  state.character, state.vitals, state.affects, state.group = old_character, old_vitals, old_affects, old_group
  Vago.actions.reset()
end)

test("inventory hygiene normalizes deltas, protects unknowns, and paces allegiance before junk", function()
  local state, actions, loot = Vago.state, Vago.actions, Vago.automation.loot
  local junk = require("vago.data.junk")
  local count = 0
  for _ in pairs(junk) do count = count + 1 end
  equal(count, 249, "unique mappings from 256 active Artemis rows")
  equal(loot.classify("Iron Dha"), "allegiance")
  equal(select(2, loot.classify("Iron Dha")), "iron dha")
  equal(loot.classify("small wooden lockbox"), "junk")
  equal(loot.classify("an unknown jeweled sword"), "unknown")
  junk["iron dha"] = "wrong"
  equal(loot.classify("Iron Dha"), "allegiance", "allegiance must take precedence")
  junk["iron dha"] = nil

  state.session.connected, state.vitals.position = true, "stand"
  state.vitals.hp, state.vitals.maxhp, state.vitals.lag = 100, 100, 0
  state.combat.active, state.recovery.active = true, false
  Vago.config.loot.enabled, Vago.config.loot.autojunk, Vago.config.loot.autoalleg = true, true, true
  Vago.config.loot.alleg_bag = "alleg"
  actions.reset(); loot.reset()
  local sent_before = #rune.sent
  rune.gmcp.emit("Char.Items.List", { location = "inv", items = {
    { id = "u1", name = "an unknown jeweled sword" },
    { id = "j1", name = "small wooden lockbox" },
    { id = "a1", name = "Iron Dha", count = "2" },
  } })
  equal(state.inventory.counts["iron dha"], 2)
  equal(#rune.sent, sent_before, "cleanup must pause in combat")
  equal(#actions.queue, 3)

  state.combat.active = false
  actions.pump()
  equal(rune.sent[sent_before + 1], "put 'iron dha' alleg")
  actions.complete("paced-test")
  equal(rune.sent[sent_before + 2], "put 'iron dha' alleg")
  actions.complete("paced-test")
  equal(rune.sent[sent_before + 3], "drop 'small wooden lockbox'")
  actions.complete("paced-test")
  equal(#rune.sent, sent_before + 3, "unknown items must be retained")

  rune.gmcp.emit("Char.Items.Remove", { location = "inv", item = { id = "a1", name = "Iron Dha" } })
  equal(state.inventory.counts["iron dha"], 1)
  local stored = rune.store.get("vago.preferences") or {}
  truthy(stored.inventory == nil, "GMCP inventory must never be persisted")
end)

test("bag failures retain allegiance items and new loot commands authenticate leaders", function()
  local state, actions, loot = Vago.state, Vago.actions, Vago.automation.loot
  state.session.connected, state.vitals.position, state.vitals.lag = true, "stand", 0
  state.vitals.hp, state.vitals.maxhp = 100, 100
  state.combat.active, state.recovery.active = false, false
  actions.reset(); loot.reset()
  local before = #rune.sent
  rune.gmcp.emit("Char.Items.List", { location = "inv", items = {
    { id = "alleg-fail", name = "Iron Dha" },
  } })
  equal(rune.sent[before + 1], "put 'iron dha' alleg")
  truthy(loot.bag_failure("bag full"))
  equal(actions.inflight, nil)
  truthy(loot.blocked_alleg["id:alleg-fail"] ~= nil)
  for index = before + 1, #rune.sent do
    truthy(not rune.sent[index]:find("drop ", 1, true), "allegiance item fell back to dropping")
  end

  local old_leader = state.group.leader
  state.group.leader = "Tank"
  local requests = #rune.gmcp.sent
  truthy(Vago.commands.leader.dispatch("Tank", "dropjunk"))
  equal(rune.gmcp.sent[requests + 1][1], "Char.Items.Inv")
  local accepted, reason = Vago.commands.leader.dispatch("Intruder", "dj")
  equal(accepted, false); equal(reason, "unauthorized")
  state.group.leader = old_leader
end)

test("survival recovery and guarded death routes fail safe", function()
  local state, actions = Vago.state, Vago.actions
  local survival, recovery = Vago.automation.survival, Vago.automation.recovery
  local old_character, old_group, old_room = state.character, state.group, state.room
  local old_routes = require("vago.core.util").copy(Vago.config.recovery.routes)
  local old_bots = require("vago.core.util").copy(Vago.config.recovery.heal_bots)
  local old_mday = Vago.config.recovery.mday

  state.session.connected = true
  state.character = { name = "Testpriest", class = "Priest", class_key = "priest",
    race = "Human", level = 125, sublevel = 50 }
  state.group = { leader = "Tank", members = { { name = "Tank" }, { name = "Testpriest" } }, by_name = {} }
  state.room = { id = "10", name = "Danger", zone = "Danger", safe = false, players = {} }
  state.vitals.position, state.vitals.hp, state.vitals.maxhp, state.vitals.lag = "stand", 100, 100, 0
  state.affects = { raw = {}, by_id = { fortitude = true } }
  state.combat.active, state.recovery.active = false, false
  Vago.config.recovery.mday = true
  survival.sanctuary_pending = false
  actions.reset()
  local before = #rune.sent
  truthy(survival.sanctuary_lost("test"))
  equal(rune.sent[before + 1], "preach sanc")
  equal(actions.inflight.priority, 100)
  actions.complete("test")

  survival.recovery_pending = {}
  state.character.class_key, state.character.class = "cleric", "Cleric"
  state.affects.by_id.poison = true
  before = #rune.sent
  truthy(survival.recover_debuff("poison", "test"))
  equal(rune.sent[before + 1], "cast 'cure poison' self")
  actions.complete("test")

  actions.reset()
  state.character.level, state.character.class_key = 125, "warrior"
  state.room = { id = "lord-start", name = "Unknown Lord Death Room", zone = "Unknown", safe = false, players = {} }
  state.recovery.active = true
  before = #rune.sent
  local matched, reason = recovery.retry()
  equal(matched, false); equal(reason, "no route"); equal(#rune.sent, before)
  truthy(state.recovery.warning:find("no guarded route", 1, true) ~= nil)

  Vago.config.recovery.routes = {
    { name = "invalid-lord", level = 125, start_room = "Unknown Lord Death Room", steps = { "down" } },
  }
  equal(recovery.match_route(), nil, "Lord routes require both room and zone guards")
  Vago.config.recovery.routes[1].start_zone = "Unknown"
  truthy(recovery.match_route() ~= nil)
  recovery.cancel("test")

  actions.reset()
  state.character.level, state.character.class_key = 51, "warrior"
  state.room = { id = "cloud", name = "On a Cloud", zone = "{ 1   4} Crom    The Meadow", safe = false, players = {} }
  state.recovery.active, state.recovery.phase = true, "retry"
  Vago.config.recovery.routes = {}
  truthy(recovery.retry())
  equal(rune.sent[#rune.sent], "down")
  actions.complete("verification-test")
  rune.timer._registry.by_name["vago-recovery-room-verify"].action()
  equal(state.recovery.phase, "blocked")
  truthy(state.recovery.warning:find("room did not change", 1, true) ~= nil)
  recovery.cancel("test")

  actions.reset()
  state.recovery.active = false
  state.room.id = "cloud"
  Vago.config.recovery.heal_bots = {}
  truthy(recovery.start("test-death"))
  truthy(state.recovery.corpse_help_pending)
  truthy(rune.timer._registry.by_name["vago-corpse-help"] ~= nil)
  recovery.corpse_looted()
  equal(state.recovery.corpse_help_pending, false)
  truthy(rune.timer._registry.by_name["vago-corpse-help"].removed)
  recovery.cancel("test")

  Vago.config.recovery.routes, Vago.config.recovery.heal_bots = old_routes, old_bots
  Vago.config.recovery.mday = old_mday
  state.character, state.group, state.room = old_character, old_group, old_room
  state.recovery.active = false
  actions.reset()
end)

test("beckon and missing-follower operations use authenticated group state", function()
  local state, actions = Vago.state, Vago.actions
  state.session.connected, state.vitals.position, state.vitals.lag = true, "sleep", 0
  state.vitals.hp, state.vitals.maxhp = 100, 100
  state.recovery.active, state.combat.active = false, false
  state.character.name = "Vagonuth"
  state.group = {
    leader = "Tank",
    members = { { name = "Tank" }, { name = "Vagonuth" }, { name = "Healer" } },
    by_name = {},
  }
  state.room.players = { { name = "Tank", fullname = "Tank is here." } }
  local missing = Vago.automation.group_ops.missing_followers()
  equal(#missing, 1); equal(missing[1], "Healer")

  actions.reset()
  local beckon = rune.trigger._registry.by_name["vago-follow-beckon"]
  local before = #rune.sent
  beckon.action({ "Intruder" })
  equal(#rune.sent, before)
  beckon.action({ "Tank" })
  equal(rune.sent[before + 1], "stand")
  actions.complete("test")
  equal(rune.sent[before + 2], "follow Tank")
  actions.complete("test")

  actions.reset(); state.vitals.position = "stand"
  before = #rune.sent
  truthy(Vago.commands.leader.dispatch("Tank", "check missing"))
  equal(rune.sent[before + 1], "gtell Missing followers: Healer")
  actions.complete("test")
end)

test("every supported class loads an explicit policy with positive and negative gates", function()
  local specs = {
    mage = "cast", sorcerer = "cast", wizard = "cast", psionicist = "cast", mindbender = "cast",
    stormlord = "cast", necromancer = "cast", fury = "both", cleric = "cast", priest = "cast",
    druid = "cast", paladin = "both", vizier = "cast", warrior = "skill", bodyguard = "skill",
    ripper = "skill", ranger = "skill", soldier = "skill", berserker = "skill", monk = "skill",
    shadowfist = "skill", bladedancer = "skill", rogue = "skill", assassin = "skill",
    black_circle_initiate = "both", archer = "skill", fusilier = "skill",
  }
  local state = {
    character = { name = "Policy", class_key = "", level = 125, sublevel = 300,
      opponent = "enemy", opponent_hp = 100, opponent_maxhp = 100, opponent_level = 100 },
    vitals = { mana = 100000, maxmana = 100000, lag = 0, inner_qi = 1, outer_qi = 0,
      ammo = 1, max_ammo = 1 },
    affects = { by_id = {} },
    room = { name = "Open Ground", mob_count = 1, players = {}, thunderhead = false },
    group = { members = { { name = "Policy" } }, leader = "Tank" },
    combat = { active = true, opponent = "enemy", stomper = false },
  }
  function state.self_hp_percent() return 1 end
  local config = {
    automation = { autocast = true, autoskill = true, autostance = false, autoaoe = false,
      autosurge = false, surge = 1, cast_spell = "magic missile", cast_spell_single = "magic missile",
      cast_spell_aoe = "", skill = "bash" },
    modifiers = { spell_lag = 1, arcane_cost = 1, divine_cost = 1, psionic_cost = 1 },
    aoe = { excluded_rooms = {}, excluded_mobs = {} }, class = {},
  }
  for name, kind in pairs(specs) do
    local policy = Vago.loader.require("vago.automation.classes." .. name)
    equal(policy.name, name)
    state.character.class_key = name
    local cast, skill = policy.next_cast(state, config), policy.next_skill(state, config)
    if kind == "cast" or kind == "both" then truthy(cast, name .. " missing positive cast gate")
    else equal(cast, nil, name .. " unexpectedly casts") end
    if kind == "skill" or kind == "both" then truthy(skill, name .. " missing positive skill gate")
    else equal(skill, nil, name .. " unexpectedly skills") end
    state.character.class_key = "different_class"
    equal(policy.next_cast(state, config), nil, name .. " cast lacks negative class gate")
    equal(policy.next_skill(state, config), nil, name .. " skill lacks negative class gate")
  end

  local bci = Vago.loader.require("vago.automation.classes.black_circle_initiate")
  state.character.class_key, state.character.opponent_level = "black_circle_initiate", 150
  state.character.opponent_hp, state.character.opponent_maxhp = 50, 100
  equal(bci.next_cast(state, config).command, "quickcast mindwipe eye")
  state.affects.by_id.quickcast_exhaust = true
  truthy(bci.next_cast(state, config).command ~= "quickcast mindwipe eye")
end)

test("GameLoop-BLD patterns transition, restart, manage trance, and avoid exhausted targets", function()
  local dance = require("vago.automation.bladedancer")
  local state = {
    character = { class_key = "bladedancer", level = 125, sublevel = 300,
      opponent_hp = 80, opponent_maxhp = 100 },
    combat = { active = true },
    vitals = { lag = 0, mana = 12000, maxmana = 20000, trance_depth = 2 },
    affects = { by_id = { veil_of_blades = 1, bladetrance = 10 } },
  }
  local config = { automation = { autostance = true, autoskill = true, skill = "vs" },
    class = { bladedancer = { pattern = "default", min_opponent_hp = 0.30,
      break_trance_mana = 2000, trance_mana_percent = 0.50,
      deepen_once_mana = 5000, deepen_twice_mana = 10000 } } }
  dance.next_dance, dance.next_threshold = nil, nil

  local action = dance.next_action(state, config)
  equal(action.steps[1], "stance inspiring dance")
  equal(action.steps[2], "bladetrance break")

  state.affects.by_id, state.vitals.trance_depth = { inspiring_dance = 1 }, 0
  action = dance.next_action(state, config)
  equal(action.steps[1], "stance veil of blades")
  equal(action.steps[2], "bladetrance enter")
  equal(action.steps[3], "bladetrance deepen")
  equal(action.steps[4], "bladetrance deepen")
  truthy(not action.steps[5], "trance deepening must remain a bounded sequential action")

  state.affects.by_id, state.vitals.mana, state.vitals.trance_depth = { bladetrance = 10 }, 1500, 2
  action = dance.next_action(state, config)
  equal(action.command, "bladetrance break")

  state.vitals.mana, state.vitals.trance_depth = 12000, 0
  state.affects.by_id = { inspiring_dance_exhaust = 4 }
  action = dance.next_action(state, config)
  equal(action.command, "stance veil of blades")

  state.affects.by_id = { veil_of_blades = 1, inspiring_dance_exhaust = 4 }
  equal(dance.next_action(state, config), nil, "must not switch into an exhausted target dance")

  state.character.level, state.character.sublevel, config.class.bladedancer.pattern = 51, 200, ""
  state.affects.by_id = {}
  action = dance.next_action(state, config)
  equal(action.command, "stance bladedance")

  state.character.level, state.character.sublevel = 125, 300
  local restarts = {
    default = "stance inspiring dance", melee = "stance bladedance", tank = "stance veil of blades",
    inspire = "stance inspiring dance", fast_inspire = "stance inspiring dance",
    prac = "stance inspiring dance", unend_inspire = "stance unending dance", hero = "stance bladedance",
  }
  for pattern, command in pairs(restarts) do
    config.class.bladedancer.pattern, state.affects.by_id = pattern, {}
    action = dance.next_action(state, config)
    equal(action.command, command, pattern .. " restart order differs")
  end

  state.character.opponent_hp = 20
  equal(dance.next_action(state, config), nil)
  state.character.opponent_hp, config.automation.autostance = 80, false
  equal(dance.next_action(state, config), nil)

  truthy(rune.alias._registry.by_name["vago-dance-pattern"] ~= nil)
  truthy(rune.alias._registry.by_name["vago-next-dance"] ~= nil)
  truthy(rune.alias._registry.by_name["vago-dance-check"] ~= nil)
  local enter = rune.trigger._registry.by_name["vago-bld-trance-enter"]
  local deepen = rune.trigger._registry.by_name["vago-bld-trance-deepen"]
  local broken = rune.trigger._registry.by_name["vago-bld-trance-break"]
  truthy(enter); truthy(deepen); truthy(broken)
  local old_depth = Vago.state.vitals.trance_depth
  enter.action(); equal(Vago.state.vitals.trance_depth, 1)
  deepen.action(); equal(Vago.state.vitals.trance_depth, 2)
  broken.action(); equal(Vago.state.vitals.trance_depth, 0)
  Vago.state.vitals.trance_depth = old_depth
end)

test("race policies use Artemis combat gates including Troll low-HP revival", function()
  local races = require("vago.automation.races")
  local state = {
    character = { name = "Racer", race = "Troll", level = 125, sublevel = 1,
      opponent_level = 200, hitroll = 250, damroll = 250 },
    vitals = { hp = 400, maxhp = 1000, lag = 0 },
    affects = { by_id = { foci = true } },
    group = { leader = "Tank" }, combat = { active = true },
  }
  function state.self_hp_percent() return state.vitals.hp / state.vitals.maxhp end
  function state.can_automate() return true end
  local config = { automation = { autoracial = true }, race = { troll = { hp = 0.50 } } }
  equal(races.next_action(state, config).command, "racial revival")
  state.vitals.hp = 600; equal(races.next_action(state, config), nil)
  state.vitals.hp, state.combat.active = 400, false; equal(races.next_action(state, config), nil)

  local cases = {
    { "Firedrake", 125, "racial breath" }, { "Dragon", 125, "racial breath full" },
    { "Kzinti", 125, "racial frenzy" }, { "Half-Orc", 125, "racial frenzy" },
    { "Orc", 125, "racial frenzy" }, { "Ignatur", 51, "racial fireaura" },
    { "Illithid", 125, "racial mindflay" }, { "Drider", 125, "racial imbue" },
  }
  state.affects.by_id, state.combat.active, state.vitals.hp = {}, true, 1000
  for _, fixture in ipairs(cases) do
    state.character.race, state.character.level = fixture[1], fixture[2]
    local next_action = races.next_action(state, config)
    truthy(next_action, fixture[1] .. " missing racial action")
    equal(next_action.command, fixture[3])
  end
  state.combat.active, state.character.race = false, "Giant"
  equal(races.next_action(state, config).command, "racial frenzy")
  state.character.race = "Gargoyle"
  equal(races.next_action(state, config).command, "racial galvanize")
end)

test("opt-in group support enforces participant, room, class, lag, and leader safeguards", function()
  local state, actions, support = Vago.state, Vago.actions, Vago.automation.support
  local old_character, old_group, old_room, old_vitals = state.character, state.group, state.room, state.vitals
  local old_support = require("vago.core.util").copy(Vago.config.support)
  state.session.connected, state.recovery.active = true, false
  state.character = { name = "Helper", class = "Cleric", class_key = "cleric", level = 125, sublevel = 1 }
  state.group = {
    leader = "Tank",
    members = { { name = "Tank" }, { name = "Helper" }, { name = "Dead" } },
    by_name = { tank = { name = "Tank" }, helper = { name = "Helper" }, dead = { name = "Dead" } },
  }
  state.room = { id = "support", name = "Support Room", zone = "Plane", safe = false, players = {} }
  state.vitals = { hp = 1000, maxhp = 1000, mana = 1000, maxmana = 1000, lag = 0, position = "stand" }
  state.combat.active = false
  Vago.config.support = {
    auto_gurney = false, salvation = false, soul_cleanse = false, threnody = false,
    remove_curse = false, poison = false, ordering = false, trace_actions = false,
  }
  actions.reset()
  equal(support.group_death("Dead"), false)
  Vago.config.support.auto_gurney = true
  truthy(support.group_death("Dead"))
  local before = #rune.sent
  truthy(support.group_shift("Dead"))
  equal(rune.sent[before + 1], "cast gurney Dead")
  actions.complete("test")

  Vago.config.support.salvation = true
  truthy(support.salvation_start("Dead", "Support Room"))
  local salvation_timer = rune.timer._registry.by_name["vago-support-salvation"]
  truthy(salvation_timer ~= nil)
  before = #rune.sent
  salvation_timer.action()
  equal(rune.sent[before + 1], "cast salvation Dead")
  actions.complete("test")

  Vago.config.support.soul_cleanse = true
  before = #rune.sent
  truthy(support.soul_cleanse("Tank", "Dead"))
  equal(rune.sent[before + 1], "cast 'soul cleanse' Dead")
  actions.complete("test")

  Vago.config.support.remove_curse = true
  before = #rune.sent
  truthy(Vago.commands.leader.dispatch("Tank", "rc"))
  equal(rune.sent[before + 1], "cast 'remove curse' Tank")
  actions.complete("test")
  local accepted, reason = Vago.commands.leader.dispatch("Intruder", "rc")
  equal(accepted, false); equal(reason, "unauthorized")

  Vago.config.support.poison = true
  before = #rune.sent
  truthy(Vago.commands.leader.dispatch("Tank", "cure poison Dead"))
  equal(rune.sent[before + 1], "cast 'cure poison' Dead")
  actions.complete("test")

  Vago.config.support.trace_actions = true
  local echoed = #rune.echoed
  actions.submit({ command = "look", key = "support:trace-test", allow_suppressed = true })
  truthy(#rune.echoed > echoed)
  truthy(rune.echoed[#rune.echoed]:find("[Vago trace] look", 1, true) ~= nil)
  actions.complete("test")

  Vago.config.support = old_support
  state.character, state.group, state.room, state.vitals = old_character, old_group, old_room, old_vitals
  actions.reset()
end)

test("AutoFletch is sequential, class-gated, resumable, and leader-authenticated", function()
  local util = require("vago.core.util")
  local state, actions, fletch = Vago.state, Vago.actions, Vago.automation.fletch
  local old_character, old_group = state.character, state.group
  local old_vitals, old_combat, old_recovery = state.vitals, state.combat, state.recovery
  local old_fletch = util.copy(Vago.config.fletch)

  state.session.connected = true
  state.character = { name = "Bowyer", class = "Archer", class_key = "archer", level = 51, sublevel = 1 }
  state.group = { leader = "Tank", members = {}, by_name = {} }
  state.vitals = { hp = 1000, maxhp = 1000, mana = 1000, maxmana = 1000, lag = 0, position = "stand" }
  state.combat, state.recovery = { active = false }, { active = false }
  Vago.config.fletch = { min_mana = 500 }
  actions.reset(); fletch.stop("test-reset")

  local before = #rune.sent
  truthy(fletch.start("arrow barbed"))
  equal(rune.sent[before + 1], "fletch arrow barbed")
  truthy(fletch.result())
  equal(rune.sent[before + 2], "score")
  actions.complete("test-score")
  equal(rune.sent[before + 3], "fletch arrow barbed")
  truthy(fletch.stop("manual"))
  actions.complete("test-stop-inflight")
  equal(fletch.status(), "off (manual)")

  state.character.class_key = "cleric"
  local accepted, reason = fletch.start("arrow barbed")
  equal(accepted, false); equal(reason, "not-fletcher")

  state.character.class_key, state.character.level = "archer", 125
  state.vitals.mana, state.vitals.position = 499, "stand"
  actions.reset(); before = #rune.sent
  truthy(fletch.start("bolt serrated"))
  equal(rune.sent[before + 1], "sleep")
  actions.complete("test-sleep")
  state.vitals.position, state.vitals.mana = "sleeping", 1000
  Vago.events.emit("vitals.updated", state.vitals, {})
  equal(rune.sent[before + 2], "stand")
  actions.complete("test-stand")
  state.vitals.position = "stand"
  Vago.events.emit("vitals.updated", state.vitals, {})
  equal(rune.sent[before + 3], "fletch bolt serrated")
  fletch.stop("test"); actions.complete("test-cleanup")

  actions.reset(); state.character.level, state.vitals.position = 51, "stand"
  before = #rune.sent
  truthy(Vago.commands.leader.dispatch("Tank", "fletch dart sharp"))
  equal(rune.sent[before + 1], "fletch dart sharp")
  local unauthorized, auth_reason = Vago.commands.leader.dispatch("Intruder", "fletch dart sharp")
  equal(unauthorized, false); equal(auth_reason, "unauthorized")
  truthy(Vago.commands.leader.dispatch("Tank", "fletch stop"))
  actions.complete("test-leader-stop")

  Vago.config.fletch = old_fletch
  state.character, state.group, state.vitals = old_character, old_group, old_vitals
  state.combat, state.recovery = old_combat, old_recovery
  actions.reset()
end)

test("GameLoop maintenance preserves Artemis class buffs and Frenzy/Fervor gates", function()
  local maintenance = require("vago.automation.maintenance")
  local function fixture(class)
    local state = {
      character = { name = "Follower", class_key = class, class = class, race = "Human",
        level = 125, sublevel = 300, alignment = 0 },
      vitals = { hp = 10000, maxhp = 10000, mana = 12000, maxmana = 15000,
        move = 25000, maxmove = 25000, lag = 0, position = "stand",
        inner_qi = 10, outer_qi = 10, oath = "" },
      affects = { by_id = { foci = 10, fortitude = 10 } },
      group = { leader = "Tank", members = {
        { name = "Follower", class_key = class }, { name = "Tank", class_key = "warrior" },
      } },
      room = { safe = false }, combat = { active = false },
    }
    function state.can_automate() return true end
    function state.mana_percent() return state.vitals.mana / state.vitals.maxmana end
    function state.self_hp_percent() return state.vitals.hp / state.vitals.maxhp end
    return state
  end
  local config = {
    automation = { autobuff = true, autofrenzy = false, autorescue = false },
    rescue = { list = {} }, preachup = { paladin_oath = "", stratum_commands = { "cast 'gale stratum'" } },
    maintenance = { high_magick_spell = "" },
  }
  local cases = {
    sorcerer = "cast 'death shroud'", wizard = "cast 'ether link'", mage = "cast mystical",
    necromancer = "cast mystical", stormlord = "cast stratum gale",
    black_circle_initiate = "cast 'kahbyss insight'", bodyguard = "alertness",
    monk = "cast 'stone fist'", shadowfist = "cast 'stone fist'",
    psionicist = "cast 'illusory shield'", mindbender = "cast 'illusory shield'",
    fury = "cast wildmind", druid = "cast 'sidereal reflections'",
  }
  for class, command in pairs(cases) do
    local state = fixture(class)
    local next_action = maintenance.next_class_buff(state, config)
    truthy(next_action, class .. " missing maintenance action")
    equal(next_action.command, command, class .. " maintenance ordering differs")
  end

  local state = fixture("black_circle_initiate")
  state.affects.by_id.kahbyss_insight_exhaust = 3
  equal(maintenance.next_class_buff(state, config).command, "cast 'sense weakness'")

  state = fixture("paladin")
  state.vitals.oath, config.automation.autorescue = "war", true
  equal(maintenance.next_class_buff(state, config).command, "cast 'shared boon'")

  state.vitals.oath, config.automation.autorescue = "destruction", false
  equal(maintenance.next_frenzy(state, config).command, "cast fervor")
  state.affects.by_id.fervor, config.automation.autofrenzy = 10, true
  equal(maintenance.next_frenzy(state, config).command, "cast frenzy")
  state.character.race = "High Elf"
  equal(maintenance.next_frenzy(state, config), nil)

  state = fixture("cleric")
  config.automation.autofrenzy = true
  state.affects.by_id.fortitude = nil
  equal(maintenance.next_frenzy(state, config).command, "cast frenzy",
    "eligible healer does not require Fortitude")
  state.combat.active = true
  equal(maintenance.next_frenzy(state, config), nil)
  state.combat.active, state.group.leader = false, ""
  equal(maintenance.next_class_buff(state, config), nil)
  state.group.leader, state.affects.by_id.foci = "Tank", 1
  equal(maintenance.next_class_buff(state, config), nil)

  state = fixture("cleric")
  config.preachup.cleric_spell = "protective vigil"
  equal(maintenance.next_class_buff(state, config).command, "cast 'protective vigil'")
  state.affects.by_id.glorious_conquest = 10
  equal(maintenance.next_class_buff(state, config), nil, "an active Pantheon spell blocks replacement")

  state = fixture("mage")
  state.affects.by_id.mystical_barrier = 10
  config.maintenance.high_magick_spell = "sympathetic resonance"
  equal(maintenance.next_class_buff(state, config).command, "cast 'sympathetic resonance'")

  state = fixture("psionicist")
  state.affects.by_id.illusory_shield, state.affects.by_id.kinetic_chain, state.affects.by_id.gravitas = 10, 10, 10
  config.preachup.kinetic_enhancers = { "stunning weapon", "disabling weapon" }
  equal(maintenance.next_class_buff(state, config).command, "cast 'stunning weapon'")
  state.affects.by_id.stunning_weapon = 10
  equal(maintenance.next_class_buff(state, config).command, "cast 'disabling weapon'")

  state = fixture("mage")
  state.session, state.recovery = { connected = true }, { active = false }
  state.vitals.position, state.vitals.mana, state.vitals.maxmana = "sleeping", 15000, 15000
  local wake = maintenance.next_wake(state, config)
  equal(wake.command, "stand"); equal(wake.allow_suppressed, true)
  state.room.safe, state.group.leader = true, ""
  equal(maintenance.next_wake(state, config), nil)
end)

test("GameLoop physical policies adapt stances and sequence QI safely", function()
  local physical = require("vago.automation.physical")
  local function fixture(class)
    local state = {
      character = { name = "Fighter", class_key = class, class = class, race = "Human",
        level = 125, sublevel = 300, opponent = "a demon", opponent_level = 200 },
      vitals = { hp = 1000, maxhp = 1000, lag = 0, position = "fight",
        inner_qi = 7, outer_qi = 10 },
      affects = { by_id = {} },
      combat = { active = true, opponent = "a demon", chakras = {}, chakra_ambiguous = {} },
      room = { safe = false },
    }
    function state.self_hp_percent() return state.vitals.hp / state.vitals.maxhp end
    return state
  end
  local config = {
    automation = { autostance = true, autorescue = true },
    class = {
      monk = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
      shadowfist = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
    },
  }

  local state = fixture("warrior")
  equal(physical.next_action("warrior", state, config).command, "stance protective")
  state.affects.by_id.stance_protective_exhaust = 2
  equal(physical.next_action("warrior", state, config).command, "stance surefoot")
  state.affects.by_id, config.automation.autorescue = {}, false
  equal(physical.next_action("warrior", state, config).command, "stance surefoot")
  state.affects.by_id.stance_surefoot = 10
  config.automation.autoskill, config.automation.skill, config.automation.stance = true, "bash", "relentless"
  local warrior = Vago.loader.require("vago.automation.classes.warrior")
  equal(warrior.next_skill(state, config).command, "bash",
    "legacy selected stance must not override the adaptive Warrior stance")

  state = fixture("soldier")
  config.automation.autorescue = false
  equal(physical.next_action("soldier", state, config).command, "stance echelon")
  state.affects.by_id.stance_echelon_exhaust = 2
  equal(physical.next_action("soldier", state, config).command, "stance square")

  state = fixture("monk")
  config.automation.autorescue = true
  equal(physical.next_action("monk", state, config).command, "stance bear")
  state.affects.by_id.bear_stance = 10
  truthy(physical.record_chakra("a demon", "red", state))
  local action = physical.next_action("monk", state, config)
  equal(action.steps[1], "qi wave")
  equal(action.steps[2], "qi invert red")
  local recorded, reason = physical.record_chakra("a demon", "blue", state)
  equal(recorded, false); equal(reason, "ambiguous")
  equal(physical.current_chakra(state), nil)

  Vago.automation.rescue.pending = { tank = { name = "Tank" } }
  state.vitals.outer_qi = 0
  action = physical.next_action("monk", state, config)
  equal(action, nil, "pending rescues suppress inner-QI attacks")
  Vago.automation.rescue.pending = {}

  state = fixture("shadowfist")
  state.vitals.hp = 700
  action = physical.next_action("shadowfist", state, config)
  equal(action.steps[1], "stance vampire fang")
  equal(action.steps[2], "ctr vital stay")
  state.affects.by_id.vampire_fang, state.vitals.outer_qi = 10, 0
  physical.record_chakra("a demon", "gold", state)
  action = physical.next_action("shadowfist", state, config)
  equal(action.command, "qi drain gold")

  config.automation.autostance = false
  local none, handled = physical.next_action("shadowfist", state, config)
  equal(none, nil); equal(handled, false)
  truthy(rune.trigger._registry.by_name["vago-chakra-energy"] ~= nil)
  truthy(rune.trigger._registry.by_name["vago-chakra-brilliant"] ~= nil)
end)

test("slash affects, status position, and ordinary version output expose the revised UX", function()
  equal(rune.alias._registry.by_name["vago-affects"], nil)
  equal(rune.alias._registry.by_name["vago-affs"], nil)
  equal(rune.alias._registry.by_name["vago-spell-status"], nil)
  truthy(rune.command._registry.by_name["affects"] ~= nil)
  Vago.state.combat.active, Vago.state.recovery.active = false, false
  Vago.state.vitals.position, Vago.state.room.name = "sleeping", "A Quiet Alcove"
  truthy(Vago.ui.status.render().center:find("SLEEPING: A Quiet Alcove", 1, true) ~= nil)
  local before = #rune.echoed
  Vago.commands.aliases.status()
  local found = false
  for index = before + 1, #rune.echoed do
    if rune.echoed[index]:find(Vago.version, 1, true) then found = true end
  end
  truthy(found)
end)

test("stealth loss is gated, cooldowned, and PreachUp does not duplicate equipment affects", function()
  local state, config = Vago.state, Vago.config
  state.session.connected, state.vitals.position, state.vitals.lag = true, "stand", 0
  state.room.safe, state.combat.active, state.recovery.active = false, false, false
  state.affects.by_id = { fortitude = 10 }
  config.automation.autobuff = true
  Vago.actions.reset()
  local before = #rune.sent
  rune.trigger._registry.by_name["vago-buff-sneak-lost"].action()
  equal(rune.sent[before + 1], "sneak")
  Vago.actions.complete("test")
  rune.trigger._registry.by_name["vago-buff-sneak-lost"].action()
  equal(#rune.sent, before + 1)
  state.affects.by_id.fortitude = nil
  rune.trigger._registry.by_name["vago-buff-move-hidden-lost"].action()
  equal(#rune.sent, before + 1)

  local old_character, old_vitals, old_group = state.character, state.vitals, state.group
  state.character = { name = "Sneaker", class_key = "rogue", class = "Rogue", race = "Elf", level = 51, sublevel = 700,
    alignment = 0, armor = 0 }
  state.vitals = { hp = 10000, maxhp = 10000, mana = 10000, maxmana = 10000, move = 1000, maxmove = 1000,
    surge = 0, augment = 0, quicken = 0, monitor = "" }
  state.group = { members = {}, by_name = {}, leader = "Sneaker" }
  state.affects.by_id = { sneak = 10, move_hidden = 10, concentrate = 10, barkskin = 10, steel_skeleton = 10 }
  local commands = Vago.automation.preachup.build()
  for _, command in ipairs(commands) do
    truthy(command ~= "sneak" and command ~= "sn" and command ~= "move hidden")
  end
  state.character, state.vitals, state.group = old_character, old_vitals, old_group
end)

test("two-south traversal uses the Artemis delay, sequence, retry, lock, and disconnect cancellation", function()
  local state, travel = Vago.state, Vago.automation.travel
  state.session.connected, state.vitals.position, state.vitals.lag = true, "stand", 0
  state.room.name, state.room.safe, state.vitals.hp = "Outside a Vent", false, 3000
  state.group.leader = "Tank"
  travel.two_south_active, travel.two_south_locked_until = false, 0
  travel._now = function() return 100 end
  Vago.actions.reset()
  truthy(Vago.commands.leader.dispatch("Tank", "2s"))
  equal(rune.timer._registry.by_name["vago-two-south-start"].pattern, 2)
  equal(Vago.commands.leader.dispatch("Tank", "2s"), false)
  local before = #rune.sent
  rune.timer._registry.by_name["vago-two-south-start"].action()
  equal(rune.sent[before + 1], "south")
  Vago.actions.complete("test"); equal(rune.sent[before + 2], "south")
  Vago.actions.complete("test"); equal(rune.sent[before + 3], "look")
  Vago.actions.complete("test")
  truthy(rune.timer._registry.by_name["vago-two-south-retry"] ~= nil)
  state.room.name = "Within the Nest"
  rune.timer._registry.by_name["vago-two-south-retry"].action()
  equal(travel.two_south_active, false)
  equal(Vago.commands.leader.dispatch("Tank", "2s"), false)
  travel.two_south_locked_until, state.room.name = 0, "Outside a Vent"
  truthy(Vago.commands.leader.dispatch("Tank", "2s"))
  rune.hooks.emit("disconnected")
  equal(travel.two_south_active, false)
  truthy(rune.timer._registry.by_name["vago-two-south-start"].removed)
end)

test("plane following requires correlated leader output and applies plane gates and delay", function()
  local state, travel = Vago.state, Vago.automation.travel
  state.session.connected, state.vitals.position, state.vitals.lag = true, "stand", 0
  state.character.level, state.vitals.hp = 125, 20000
  state.group.leader = "Tank"
  state.group.members = { { name = "Tank" }, { name = "Follower" }, { name = "Third" } }
  state.affects.by_id = { foci = 10 }
  Vago.config.follow.planes = true
  Vago.actions.reset(); travel.output_line, travel.departure = 0, nil
  local info = rune.trigger._registry.by_name["vago-follow-plane"]
  local depart = rune.trigger._registry.by_name["vago-follow-plane-departure"]
  info.action({ "Tank", "shifted", nil, "WaterRealm" })
  equal(rune.timer._registry.by_name["vago-follow-plane-delay"], nil)
  travel.output_line = 10
  depart.action({ "Tank" })
  travel.output_line = 12
  info.action({ "Tank", "shifted", nil, "WaterRealm" })
  equal(rune.timer._registry.by_name["vago-follow-plane-delay"].pattern, 6)
  local before = #rune.sent
  rune.timer._registry.by_name["vago-follow-plane-delay"].action()
  equal(rune.sent[before + 1], "cast plane water")
  Vago.actions.reset()
  state.group.members = { { name = "Tank" }, { name = "Follower" } }
  travel.departure, travel.output_line = { name = "Tank", line = 20 }, 21
  info.action({ "Tank", "shifted", nil, "Thorngate" })
  equal(#rune.sent, before + 1)
  state.group.members[3], state.affects.by_id.foci = { name = "Third" }, nil
  travel.departure, travel.output_line = { name = "Tank", line = 30 }, 31
  info.action({ "Tank", "shifted", nil, "EarthRealm" })
  equal(#rune.sent, before + 1)
end)

test("class selection aliases persist validated Artemis choices and normalize stratums", function()
  local state, special = Vago.state, Vago.commands.special
  state.affects.by_id = {}
  state.character.class_key, state.character.level, state.character.sublevel = "cleric", 51, 200
  truthy(special.pantheon("gc")); equal(Vago.config.preachup.cleric_spell, "glorious conquest")
  equal(special.pantheon("divine"), false)
  state.character.class_key, state.character.level, state.character.sublevel = "psionicist", 125, 800
  truthy(special.kinetic("stunning weapon disabling weapon"))
  equal(Vago.config.preachup.kinetic_enhancers[2], "disabling weapon")
  equal(special.kinetic("stunning stunning"), false)
  state.character.class_key = "mage"
  equal(special.high_magick("a"), false)
  truthy(special.high_magick("symp")); equal(Vago.config.maintenance.high_magick_spell, "sympathetic resonance")
  state.character.class_key, state.character.sublevel = "stormlord", 25
  truthy(special.stratum("gale sleet")); equal(Vago.config.preachup.stratums[2], "sleet")
  local commands = require("vago.data.selections").stratum_commands(Vago.config, state)
  equal(commands[1], "cast stratum gale"); equal(commands[2], "cast stratum sleet")
  truthy(special.stratum("clear")); equal(Vago.config.preachup.stratums[1], "off")
  Vago.config.preachup.stratums, Vago.config.preachup.stratum_commands = {}, { "cast 'gale stratum'" }
  equal(require("vago.data.selections").stratum_commands(Vago.config, state)[1], "cast stratum gale")
end)

test("undocumented aliases schedule safe sequences and authenticated inspire", function()
  local state, special = Vago.state, Vago.commands.special
  state.session.connected, state.vitals.position, state.vitals.lag = true, "stand", 0
  state.room.safe, state.recovery.active, state.combat.active = false, false, false
  local function drain()
    local guard = 0
    while Vago.actions.inflight and guard < 20 do Vago.actions.complete("test"); guard = guard + 1 end
  end
  Vago.actions.reset(); local before = #rune.sent
  truthy(special.flash("say ready")); drain()
  equal(rune.sent[before + 1], "say ready"); equal(rune.sent[before + 5], "quicken off")
  Vago.actions.reset(); before = #rune.sent
  truthy(special.speedwalk("2s,e,d")); drain()
  equal(rune.sent[before + 1], "south"); equal(rune.sent[before + 4], "down")
  equal(special.speedwalk("201s"), false)
  state.character.class_key, state.character.level, state.character.sublevel = "bladedancer", 125, 150
  state.vitals.trance_depth, state.affects.by_id = 1, {}
  Vago.actions.reset(); before = #rune.sent
  truthy(special.veil_max()); drain()
  equal(rune.sent[before + 1], "stance veil of blades")
  equal(rune.sent[before + 4], "bladetrance deepen")
  state.group.leader, state.affects.by_id = "Tank", { inspiring_dance_exhaust = 3 }
  Vago.actions.reset(); before = #rune.sent
  equal(Vago.commands.leader.dispatch("Intruder", "inspire"), false)
  truthy(Vago.commands.leader.dispatch("Tank", "inspire"))
  equal(rune.sent[before + 1], "gtell Inspire is still exhausted for 3 ticks")
end)

test('authenticated x/flash requests are MDAY-only and retain Artemis guards', function()
  local state, special, leader = Vago.state, Vago.commands.special, Vago.commands.leader
  local old_now = special._now
  state.session.connected, state.vitals.position, state.vitals.lag = true, 'stand', 0
  state.room.safe, state.recovery.active, state.combat.active = false, false, false
  state.character = { name = 'Xykoi', class = 'Sorcerer', class_key = 'sorcerer',
    level = 125, sublevel = 1, armor = -2100 }
  state.vitals.hp, state.vitals.maxhp = 12000, 12000
  state.group = { leader = 'Tank', members = {
    { name = 'Tank', class_key = 'warrior', hp = 20000 },
    { name = 'Xykoi', class_key = 'sorcerer', hp = 12000 },
  }, by_name = {} }

  special._now = function() return os.time({ year = 2026, month = 8, day = 5, hour = 12 }) end
  Vago.actions.reset()
  local before = #rune.sent
  equal(leader.dispatch('Tank', 'n/flash'), false)
  equal(#rune.sent, before)

  special._now = function() return os.time({ year = 2026, month = 8, day = 6, hour = 12 }) end
  equal(leader.dispatch('Intruder', 'n/flash'), false)
  state.character.armor = -1999
  equal(leader.dispatch('Tank', 'n/flash'), false)
  state.character.armor, state.vitals.hp = -2100, 9999
  equal(leader.dispatch('Tank', 'flash north'), false)
  state.vitals.hp = 12000
  state.group.members[#state.group.members + 1] = { name = 'Larger', class_key = 'wizard', hp = 13000 }
  equal(leader.dispatch('Tank', 'flash n pl'), false)
  state.group.members[#state.group.members] = nil

  truthy(leader.dispatch('Tank', 'flash west'))
  local guard = 0
  while Vago.actions.inflight and guard < 10 do
    Vago.actions.complete('test')
    guard = guard + 1
  end
  equal(rune.sent[before + 1], 'west')
  equal(rune.sent[before + 5], 'quicken off')
  special._now = old_now
end)

test("shared password precedence, missing-password safety, and Ctrl-R reconnect are named", function()
  local session = Vago.session
  local original_reader, original_password = session._shared_password, Vago.config.profile.password
  local name_prompt = rune.trigger._registry.by_name["vago-login-name"]
  local password_prompt = rune.trigger._registry.by_name["vago-login-password"]
  local reconnect_prompt = rune.trigger._registry.by_name["vago-login-reconnect"]
  equal(name_prompt.kind, "starts")
  equal(password_prompt.kind, "starts")
  equal(reconnect_prompt.kind, "starts")
  session._shared_password = function() return "shared-secret" end
  Vago.config.profile.password = nil
  equal(session.password(), "shared-secret")
  local configured_sent = #rune.sent
  password_prompt.action()
  equal(rune.sent[configured_sent + 1], "shared-secret")
  Vago.config.profile.password = "profile-secret"
  equal(session.password(), "profile-secret")
  Vago.config.profile.password, session._shared_password = nil, function() return nil end
  local before_sent, before_echo = #rune.sent, #rune.echoed
  rune.trigger._registry.by_name["vago-login-password"].action()
  equal(#rune.sent, before_sent); truthy(#rune.echoed > before_echo)
  rune.store.set("last_address", "example.test:4000")
  truthy(rune.bindings.by_name["vago-reconnect"] ~= nil)
  rune.bindings.by_name["vago-reconnect"].action()
  equal(rune.connected_to, "example.test:4000")
  rune.store.delete("last_address"); rune.bindings.by_name["vago-reconnect"].action()
  equal(rune.connected_to, Vago.config.server)
  session._shared_password, Vago.config.profile.password = original_reader, original_password
end)

test("pwd manages the shared password without exposing it through echo", function()
  local session, aliases = Vago.session, Vago.commands.aliases
  local original_root, original_password = Vago.package_root, Vago.config.profile.password
  local original_open, original_remove = session._open, session._remove
  local separator = package.config:sub(1, 1)
  local temp_root = "password-test-root"
  local profiles_dir = temp_root .. separator .. "profiles"
  local password_file = profiles_dir .. separator .. "password.txt"
  local files, fail_write, fail_read = {}, false, false
  session._open = function(path, mode)
    if mode == "rb" then
      if fail_read then return nil, "access denied", 13 end
      if files[path] == nil then return nil, "missing", 2 end
      return { read = function() return files[path] end, close = function() return true end }
    end
    if mode == "wb" then
      if fail_write then return nil, "denied" end
      local value = ""
      return {
        write = function(_, chunk) value = value .. chunk; return true end,
        close = function() files[path] = value; return true end,
      }
    end
    return nil, "unsupported mode"
  end
  session._remove = function(path)
    if files[path] == nil then return nil, "missing" end
    files[path] = nil
    return true
  end

  local ok, failure = pcall(function()
    Vago.package_root, Vago.config.profile.password = temp_root, nil
    truthy(session.set_shared_password("  p\195\164ss word!  "))
    equal(files[password_file], "p\195\164ss word!")
    equal(session.password(), "p\195\164ss word!")
    equal(session.password_source(), "shared")

    local password_alias = rune.alias._registry.by_name["vago-password"]
    truthy(password_alias ~= nil)
    equal(password_alias.action(""), nil)
    equal(password_alias.action("new secret with spaces!"), nil)
    equal(session.password(), "new secret with spaces!")
    local sent_before = #rune.sent
    rune.trigger._registry.by_name["vago-login-password"].action()
    equal(rune.sent[sent_before + 1], "new secret with spaces!")

    Vago.config.profile.password = "profile-secret"
    equal(session.password_source(), "profile")
    equal(password_alias.action("shared-replacement"), nil)
    equal(session.password(), "profile-secret")
    equal(password_alias.action("clear"), nil)
    equal(session.password(), "profile-secret")
    Vago.config.profile.password = nil
    equal(session.password(), nil)
    equal(password_alias.action("clear"), nil)

    truthy(not session.set_shared_password("one\ntwo"))
    files[password_file] = "one\ntwo"
    local source, reason = session.password_source()
    equal(source, nil); truthy(tostring(reason):find("malformed", 1, true) ~= nil)

    fail_read = true
    source, reason = session.password_source()
    equal(source, nil); truthy(tostring(reason):find("cannot read", 1, true) ~= nil)
    local cleared, clear_reason = session.clear_shared_password()
    equal(cleared, false); truthy(tostring(clear_reason):find("cannot read", 1, true) ~= nil)
    fail_read = false

    fail_write = true
    truthy(not session.set_shared_password("cannot-write"))
    fail_write = false

    local echo_hook = rune.hooks._registry.by_name["vago-password-echo"]
    truthy(echo_hook ~= nil); equal(echo_hook.opts.priority, 10)
    equal(echo_hook.action("pwd hidden-secret"), false)
    equal(echo_hook.action("PWD another-secret"), "PWD another-secret")
    equal(echo_hook.action("pwd"), "pwd")
    equal(echo_hook.action("pwd clear"), "pwd clear")

    session.setup()
    local active_echo_hooks = 0
    for _, hook in ipairs(rune.hooks._registry.items) do
      if hook.opts.name == "vago-password-echo" and hook.enabled and not hook.removed then
        active_echo_hooks = active_echo_hooks + 1
      end
    end
    equal(active_echo_hooks, 1)
  end)

  Vago.package_root, Vago.config.profile.password = original_root, original_password
  session._open, session._remove = original_open, original_remove
  if not ok then error(failure, 0) end
end)

test("scoped spell blocks and shadow policy fail closed without changing identity", function()
  local state, actions = Vago.state, Vago.actions
  local old_character, old_room, old_session, old_vitals = state.character, state.room, state.session, state.vitals
  state.character = { name = "Shadow", class_key = "mage", class = "Mage", race = "Elf",
    level = 125, sublevel = 500, shadowed = true }
  state.room = { name = "Blocked", safe = false, spell_blocked = true, players = {} }
  state.session = { connected = true }
  state.vitals = { lag = 0, position = "stand", hp = 1000, maxhp = 1000 }
  equal(state.effective_character().level, 51)
  equal(state.character.level, 125)
  actions.reset()
  local accepted, reason = actions.submit({ command = "cast maelstrom", key = "test:blocked" })
  equal(accepted, false); equal(reason, "room-spell-block")
  accepted = actions.submit({ command = "stand", key = "test:stand" })
  truthy(accepted)
  actions.reset()
  state.room.spell_blocked = false
  truthy(actions.submit({ command = "cast first", key = "test:first" }))
  truthy(actions.submit({ command = "cast second", key = "test:second" }))
  equal(#actions.queue, 1)
  rune.trigger._registry.by_name["vago-feedback-no-spell-room"].action()
  equal(#actions.queue, 0); equal(actions.inflight, nil); truthy(state.room.spell_blocked)
  actions.reset()
  state.room.spell_blocked = false
  truthy(actions.submit({ command = "cast 'unknown spell' Tank", key = "test:unknown-one" }))
  rune.trigger._registry.by_name["vago-feedback-not-learned"].action({ "unknown spell" })
  accepted, reason = actions.submit({ command = "cast 'unknown spell' Other", key = "test:unknown-two" })
  equal(accepted, false); equal(reason, "not-learned")
  actions.reset()
  local normalized = require("vago.data.affects").normalize({ ["Spell: shadow form"] = "continuous" })
  truthy(normalized.by_id.shadow_form); truthy(normalized.by_id.sneak)
  state.character, state.room, state.session, state.vitals = old_character, old_room, old_session, old_vitals
end)

test("special rescue shares attacker tracking while preserving Paladin and Fury gates", function()
  local state, config, rescue, actions = Vago.state, Vago.config, Vago.automation.rescue, Vago.actions
  local old_character, old_room, old_group, old_affects, old_vitals = state.character, state.room,
    state.group, state.affects, state.vitals
  local old_enabled, old_list = config.automation.autorescue, config.rescue.list
  state.character = { name = "Helper", class_key = "paladin", class = "Paladin", race = "Elf",
    level = 51, sublevel = 300, opponent = "a test dummy" }
  state.room = { safe = false, players = { { name = "2", fullname = "A test dummy is here." } } }
  local tank = { name = "Tank", class_key = "warrior", hp = 800, maxhp = 1000, hp_percent = 0.8 }
  state.group = { members = { tank }, by_name = { tank = tank }, leader = "Tank", injured = 2, critical = 1 }
  state.affects = { by_id = { sanctuary = true, joined_boon = true } }
  state.vitals = { hp = 900, maxhp = 1000, lag = 0, position = "fight" }
  state.session.connected, config.automation.autorescue, config.rescue.list = true, true, {}
  actions.reset(); rescue.reset_combat()
  rescue.on_attack("slash", "Tank", "a test dummy")
  local before = #rune.sent
  truthy(rescue.on_condition())
  equal(rune.sent[before + 1], "rescue Tank")
  actions.reset(); rescue.reset_combat()
  state.character.class_key = "fury"
  state.affects.by_id = { sanctuary = true, wildmind = true }
  rescue.on_attack("slash", "Tank", "a test dummy")
  before = #rune.sent
  truthy(rescue.on_condition())
  equal(rune.sent[before + 1], "rescue Tank")
  actions.reset()
  state.character, state.room, state.group, state.affects, state.vitals = old_character, old_room,
    old_group, old_affects, old_vitals
  config.automation.autorescue, config.rescue.list = old_enabled, old_list
end)

test("class event triggers schedule Vizier, Priest, Bodyguard, Ripper, and Bladedancer behavior", function()
  local state, config, actions = Vago.state, Vago.config, Vago.actions
  local old_character, old_room, old_group, old_affects, old_vitals, old_combat =
    state.character, state.room, state.group, state.affects, state.vitals, state.combat
  local old_autoheal, old_autocast, old_autoskill = config.automation.autoheal,
    config.automation.autocast, config.automation.autoskill
  local tank = { name = "Tank", class_key = "warrior", hp = 500, maxhp = 1000, hp_percent = 0.5 }
  state.room = { safe = false, players = {} }
  state.group = { members = { tank }, by_name = { tank = tank }, leader = "Tank", injured = 3, critical = 2 }
  state.affects = { by_id = {} }
  state.vitals = { hp = 900, maxhp = 1000, mana = 1200, maxmana = 1000, lag = 0,
    position = "fight", trance_depth = 0, raw = { maxwgt = 500, wgt = 0 } }
  state.combat = { active = true, opponent = "mob", chakras = {}, chakra_ambiguous = {} }
  state.session.connected = true
  config.automation.autoheal, config.automation.autocast, config.automation.autoskill = true, true, true

  state.character = { name = "Viz", class_key = "vizier", class = "Vizier", race = "Elf",
    level = 125, sublevel = 200, armor = -1000, opponent_hp = 80, opponent_maxhp = 100 }
  actions.reset()
  local before = #rune.sent
  rune.trigger._registry.by_name["vago-vizier-pool-1"].action()
  equal(rune.sent[before + 1], "augment 4")

  actions.reset()
  before = #rune.sent
  rune.trigger._registry.by_name["vago-vizier-final-rites-start"].action()
  equal(#rune.sent, before)
  state.affects.by_id.stance_soul_exhaust = true
  rune.trigger._registry.by_name["vago-vizier-final-rites-start"].action()
  equal(rune.sent[before + 1], "cast 'final rites'")
  state.affects.by_id.stance_soul_exhaust = nil

  actions.reset()
  state.character.class_key, state.character.class = "priest", "Priest"
  before = #rune.sent
  rune.trigger._registry.by_name["vago-priest-clarify-6"].action({ "Tank" })
  equal(rune.sent[before + 1], "quicken 5")

  actions.reset()
  state.character.class_key, state.character.class = "bodyguard", "Bodyguard"
  before = #rune.sent
  rune.trigger._registry.by_name["vago-bodyguard-payback"].action()
  equal(rune.sent[before + 1], "smash")

  actions.reset()
  state.character.class_key, state.character.class, state.character.armor = "ripper", "Ripper", -2100
  before = #rune.sent
  rune.trigger._registry.by_name["vago-ripper-tear"].action({ "a fallen goblin" })
  equal(rune.sent[before + 1], "get all corpse")

  state.character.class_key, state.character.class = "bladedancer", "Bladedancer"
  rune.trigger._registry.by_name["vago-bld-trance-depth"].action({ "3" })
  equal(state.vitals.trance_depth, 3)

  actions.reset()
  state.character, state.room, state.group, state.affects, state.vitals, state.combat =
    old_character, old_room, old_group, old_affects, old_vitals, old_combat
  config.automation.autoheal, config.automation.autocast, config.automation.autoskill =
    old_autoheal, old_autocast, old_autoskill
end)

test("new class and Lord leader routes authenticate and submit safe sequences", function()
  local state, config, actions, leader = Vago.state, Vago.config, Vago.actions, Vago.commands.leader
  local old_character, old_room, old_group, old_affects, old_vitals = state.character, state.room,
    state.group, state.affects, state.vitals
  local old_prayer, old_autocast, old_leader, old_follow = config.preachup.prayer,
    config.automation.autocast, config.leader.enabled, require("vago.core.util").copy(config.follow)
  local tank = { name = "Tank", class_key = "warrior", hp = 900, maxhp = 1000, hp_percent = 0.9 }
  state.room = { safe = false, players = {} }
  state.group = { members = { tank }, by_name = { tank = tank }, leader = "Tank", injured = 1, critical = 0 }
  state.affects = { by_id = {} }
  state.vitals = { hp = 3000, maxhp = 3000, mana = 5000, maxmana = 5000, lag = 0, position = "stand" }
  state.session.connected, config.automation.autocast, config.leader.enabled = true, true, true

  state.character = { name = "Comforter", class_key = "cleric", class = "Cleric", race = "Elf",
    level = 125, sublevel = 100, armor = -1000 }
  actions.reset()
  local before = #rune.sent
  truthy(leader.dispatch("Tank", "comf3 Tank"))
  equal(rune.sent[before + 1], "augment 3")

  actions.reset()
  state.character.class_key, state.character.class = "druid", "Druid"
  before = #rune.sent
  truthy(leader.dispatch("Tank", "wall north"))
  equal(rune.sent[before + 1], "cast wall n")

  actions.reset()
  state.character.class_key, state.character.class, state.character.level = "archer", "Archer", 51
  before = #rune.sent
  truthy(leader.dispatch("Tank", "ls goblin north"))
  equal(rune.sent[before + 1], "ls goblin north")

  actions.reset()
  state.character.class_key, state.character.class, state.character.level, state.character.race =
    "rogue", "Rogue", 125, "Elf"
  before = #rune.sent
  truthy(leader.dispatch("Tank", "pick north"))
  equal(rune.sent[before + 1], "get door loot")

  actions.reset()
  state.character.class_key, state.character.class, state.character.level = "mage", "Mage", 125
  before = #rune.sent
  truthy(leader.dispatch("Tank", "send Tank air"))
  equal(rune.sent[before + 1], "cast send Tank air")

  actions.reset()
  state.vitals.position = "fight"
  before = #rune.sent
  rune.trigger._registry.by_name["vago-group-planar-anchor"].action({ "Tank" })
  equal(#rune.sent, before)
  state.vitals.position = "stand"
  rune.trigger._registry.by_name["vago-group-planar-anchor"].action({ "Tank" })
  equal(rune.sent[before + 1], "cast 'planar anchor' summon")

  actions.reset()
  config.follow = { portals = false, planes = false, beckon = false }
  before = #rune.sent
  rune.trigger._registry.by_name["vago-follow-need-fly"].action({ "north" })
  equal(#rune.sent, before)
  config.follow.beckon = true
  rune.trigger._registry.by_name["vago-follow-need-fly"].action({ "north" })
  equal(rune.sent[before + 1], "cast fly")
  actions.complete("test")
  rune.trigger._registry.by_name["vago-follow-fly-ready"].action()
  equal(rune.sent[before + 2], "n")

  actions.reset()
  state.character.class_key, state.character.class, state.character.level, state.character.race =
    "paladin", "Paladin", 125, "Elf"
  before = #rune.sent
  Vago.commands.aliases.handle_prayer("Tor")
  equal(config.preachup.prayer, "Tor")
  equal(rune.sent[before + 1], "cast prayer 'Tor'")

  actions.reset()
  state.character, state.room, state.group, state.affects, state.vitals =
    old_character, old_room, old_group, old_affects, old_vitals
  config.preachup.prayer, config.automation.autocast, config.leader.enabled =
    old_prayer, old_autocast, old_leader
  config.follow = old_follow
end)

test("fifty-profile structural fixture keeps state isolated and one repeating timer", function()
  local util = require("vago.core.util")
  local profiles = {}
  for index = 1, 50 do
    profiles[index] = util.merge(Vago.config.defaults, {
      loot = { alleg_bag = "alleg" .. tostring(index) },
      profile = { character = "Follower" .. tostring(index) },
    })
  end
  profiles[1].loot.alleg_bag = "changed"
  equal(profiles[2].loot.alleg_bag, "alleg2")
  equal(profiles[50].profile.character, "Follower50")

  local repeating = 0
  for _, timer in ipairs(rune.timer._registry.items) do
    if not timer.removed and timer.kind == "every" then repeating = repeating + 1 end
  end
  equal(repeating, 1)
  truthy(rune.timer._registry.by_name["vago-housekeeping"] ~= nil)
  equal(#rune.gmcp._registry.items, 8)
  for _, name in ipairs({
      "vago-char-vitals", "vago-char-status", "vago-char-group-list", "vago-room-info",
      "vago-room-players", "vago-char-items-list", "vago-char-items-add", "vago-char-items-remove",
    }) do truthy(rune.gmcp._registry.by_name[name] ~= nil, "missing exact GMCP handler " .. name) end
  local snapshot = Vago.config.snapshot()
  truthy(snapshot.inventory == nil, "transient inventory must not enter durable configuration")
end)

io.write(string.format("%d/%d tests passed\n", passed, total))
if passed ~= total then os.exit(1) end
