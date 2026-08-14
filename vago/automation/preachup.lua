local util = require("vago.core.util")
local data = require("vago.data.preachup")
local selections = require("vago.data.selections")
local M = {}

local function has(id)
  return Vago.state.affects.by_id[id] ~= nil and Vago.state.affects.by_id[id] ~= false
end

local function is_position(...)
  local position = util.lower(Vago.state.vitals.position)
  for index = 1, select("#", ...) do
    if position == select(index, ...) then return true end
  end
  return false
end

local function expected_lag(command)
  command = util.lower(command)
  if command:match("^cast ") or command:match("^preach ") then return 2 end
  if command:match("^tell ") or command:match("^gtell ") then return 0.5 end
  return 1
end

local function steps(commands)
  local result = {}
  for _, command in ipairs(commands) do
    command = util.trim(command)
    if command ~= "" and not command:find(";", 1, true) then
      result[#result + 1] = { command = command, expected_lag = expected_lag(command),
        allow_suppressed = true }
    end
  end
  return result
end

local function submit(commands, key)
  local sequence = steps(commands)
  if #sequence == 0 then return false, "no actions needed" end
  return Vago.actions.submit_sequence(sequence, {
    key = key, priority = 125, expected_lag = 1, allow_suppressed = true,
  })
end

local function grouped()
  return #Vago.state.group.members > 1
end

local function is_group_leader()
  return util.lower(Vago.state.group.leader) == util.lower(Vago.state.character.name)
end

local function player_present(name)
  local wanted = util.lower(name)
  for _, player in ipairs(Vago.state.room.players or {}) do
    if util.lower(player.name) == wanted or util.lower(player.fullname):match("^" .. wanted .. "%f[%W]") then
      return true
    end
  end
  return false
end

local function ask_bot(commands, bot_list, request)
  for _, name in ipairs(bot_list or {}) do
    if player_present(name) then
      commands[#commands + 1] = "tell " .. util.name(name) .. " " .. request
      return true
    end
  end
  return false
end

local function append(commands, values)
  if type(values) == "string" then values = { values } end
  for _, command in ipairs(values or {}) do
    if type(command) == "string" and not command:find(";", 1, true) then
      commands[#commands + 1] = command
    end
  end
end

local function spell_key(spell)
  return util.lower(spell):gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
end

local function monitor_target()
  local current = util.lower(Vago.state.vitals.monitor)
  if current ~= "" and Vago.state.group.by_name[current] then return nil end
  local class = Vago.state.character.class_key
  local target
  if class == "bodyguard" then
    local priests, lowest = {}, math.huge
    for _, name in ipairs(Vago.config.preachup.priest_bots or {}) do priests[util.lower(name)] = true end
    for _, member in ipairs(Vago.state.group.members) do
      if util.lower(member.name) ~= util.lower(Vago.state.character.name) and
          not priests[util.lower(member.name)] and member.maxhp > 0 and member.maxhp < lowest then
        target, lowest = member, member.maxhp
      end
    end
  elseif class == "berserker" then
    for _, member in ipairs(Vago.state.group.members) do
      if member.class_key == "cleric" then target = member; break end
    end
  else
    for _, member in ipairs(Vago.state.group.members) do
      if member.class_key == "bladedancer" then target = member; break end
    end
  end
  if target and util.lower(target.name) ~= "someone" then return target.name end
end

function M.build()
  local state, config = Vago.state, Vago.config
  local character, vitals = state.character, state.vitals
  local class = character.class_key
  local level, sublevel = tonumber(character.level) or 0, tonumber(character.sublevel) or 0
  local alignment, armor = tonumber(character.alignment) or 0, tonumber(character.armor) or 0
  local lord, hero = level == 125, level == 51
  local mday = config.preachup.mday ~= false
  local commands = lord and
    { "stand", "config -savespell", "config +autoloot" } or
    { "stand", "config +savespell" }

  if not has("concentrate") and not ((class == "paladin" and not lord) or class == "berserker") then
    commands[#commands + 1] = "cast concentrate"
  end

  if not has("barkskin") then
    local self_cast = mday and
      (((class == "archer" or class == "druid" or class == "fusilier") and (lord or sublevel > 69)) or
       (class == "wizard" and lord))
    if self_cast then commands[#commands + 1] = "cast barkskin"
    else ask_bot(commands, config.preachup.druid_bots, "bark") end
  end

  if not has("steel_skeleton") then
    local self_cast = mday and
      (((class == "psionicist" or class == "mindbender") and level >= 50) or
       (class == "black_circle_initiate" and lord))
    if self_cast then commands[#commands + 1] = "cast 'steel skeleton'"
    else ask_bot(commands, config.preachup.psi_bots, "steel") end
  end

  if not has("dark_embrace") and data.dark_races[util.lower(character.race)] then
    local barred = class == "paladin" or class == "priest" or class == "berserker" or class == "druid"
    if mday and not barred and (lord or sublevel > 29) then commands[#commands + 1] = "cast 'dark embrace'"
    else ask_bot(commands, config.preachup.psi_bots, "de") end
  end

  local oath = util.lower(config.preachup.paladin_oath)
  local paladin_fervor = class == "paladin" and level >= 51 and oath ~= "" and oath ~= "creation" and oath ~= "peace"
  if class == "paladin" then
    if paladin_fervor and not has("fervor") then commands[#commands + 1] = "cast fervor" end
    if paladin_fervor and oath == "destruction" and config.automation.autofrenzy and
        util.lower(character.race) ~= "high elf" and not has("frenzy") then
      commands[#commands + 1] = "cast frenzy"
    end
  elseif config.automation.autofrenzy and level >= 51 and util.lower(character.race) ~= "high elf" and
      not has("frenzy") then
    local barred = class == "berserker" or class == "priest"
    if mday and not barred and (lord or sublevel > 41) then commands[#commands + 1] = "cast frenzy"
    else ask_bot(commands, config.preachup.druid_bots, "frenzy") end
  end

  if class == "paladin" then
    if not has("prayer") and config.preachup.prayer ~= "" then
      commands[#commands + 1] = "cast prayer '" .. config.preachup.prayer .. "'"
    end
    if (lord or sublevel > 101) and oath == "war" and not has("holy_zeal") then
      commands[#commands + 1] = "cast 'holy zeal'"
    end
    if (lord or sublevel > 250) and oath == "evolution" and not has("joined_boon") and not has("shared_boon") then
      commands[#commands + 1] = "cast " .. (lord and "shared" or "joined")
    end
  elseif class == "priest" and (lord or sublevel > 250) and not has("intervention") and
      not has("intervention_exhaust") then
    commands[#commands + 1] = util.command_arg("cast intervention", config.preachup.intervention_target)
  elseif class == "cleric" then
    local spell = config.preachup.cleric_spell
    if spell == "" then spell = data.cleric_spells[util.lower(character.name)] or "" end
    if spell ~= "" and not has(spell_key(spell)) then commands[#commands + 1] = "cast '" .. spell .. "'" end
  elseif class == "psionicist" and level >= 51 and vitals.maxmana > 3000 then
    if not has("kinetic_chain") then commands[#commands + 1] = "cast 'kinetic chain'" end
    for index, enhancer in ipairs(config.preachup.kinetic_enhancers or {}) do
      if index <= (lord and 2 or 1) and (lord or sublevel >= 500) then
        local spell = type(enhancer) == "table" and enhancer.spell or enhancer
        local affect = type(enhancer) == "table" and enhancer.affect or spell_key(spell)
        if spell and spell ~= "" and not has(affect) then commands[#commands + 1] = "cast '" .. spell .. "'" end
      end
    end
    if (lord or sublevel > 101) and not has("savvy") then commands[#commands + 1] = "cast savvy" end
    if lord then
      if not has("illusory_shield") then commands[#commands + 1] = "cast 'illusory shield'" end
      if sublevel > 200 and not has("gravitas") then commands[#commands + 1] = "cast gravitas" end
    end
  elseif class == "mindbender" and lord then
    if not has("illusory_shield") then commands[#commands + 1] = "cast 'illusory shield'" end
    if not has("hive_mind") then commands[#commands + 1] = "cast 'hive mind'" end
  elseif class == "fury" and level >= 51 then
    if lord and not has("wildmind") then commands[#commands + 1] = "cast wildmind" end
  elseif class == "mage" and level >= 51 then
    if (lord or sublevel > 101) and not has("savvy") then commands[#commands + 1] = "cast savvy" end
    if vitals.maxmana > 5000 and not has("mystical_barrier") then commands[#commands + 1] = "cast mystical" end
  elseif class == "wizard" and level >= 51 then
    if vitals.maxmana > 5000 and not has("savvy") then commands[#commands + 1] = "cast savvy" end
    if vitals.maxmana > 5000 and not has("mystical_barrier") then commands[#commands + 1] = "cast mystical" end
    if lord and not has("ether_link") then commands[#commands + 1] = "cast 'ether link'" end
  elseif class == "stormlord" and level >= 51 then
    if (lord or sublevel > 101) and not has("savvy") then commands[#commands + 1] = "cast savvy" end
    if lord or (hero and sublevel >= 675) then append(commands, selections.stratum_commands(config, state)) end
  elseif class == "sorcerer" and level >= 51 then
    if vitals.maxmana > 5000 and not has("savvy") then commands[#commands + 1] = "cast savvy" end
    if vitals.maxmana > 5000 and not has("mystical_barrier") then commands[#commands + 1] = "cast mystical" end
    if lord and sublevel >= 200 and not has("vile_philosophy") then commands[#commands + 1] = "cast 'vile philosophy'" end
    if not has("death_shroud") then commands[#commands + 1] = "cast 'death shroud'" end
    if not has("summon_necrit") then commands[#commands + 1] = "cast 'summon necrit'" end
  elseif class == "necromancer" and level >= 51 then
    if vitals.maxmana > 5000 and not has("mystical_barrier") then commands[#commands + 1] = "cast mystical" end
    if (lord or (hero and sublevel >= 101)) and not has("bhyss_blind_eye") and
        not has("bhyss_blind_eye_exhaust") then
      commands[#commands + 1] = "cast 'bhyss blind eye'"
    end
  elseif class == "black_circle_initiate" and level >= 51 then
    if not has("nightcloak") then commands[#commands + 1] = "cast nightcloak" end
    if lord and not has("kahbyss_insight") then commands[#commands + 1] = "cast 'kahbyss insight'"
    elseif (lord or sublevel >= 250) and not has("sense_weakness") then commands[#commands + 1] = "cast 'sense weakness'" end
  elseif class == "bladedancer" and lord then
    if not (has("bladedance") or has("dervish_dance") or has("inspiring_dance") or has("unending_dance")) then
      commands[#commands + 1] = "stance unending"
    end
  elseif class == "monk" then
    if lord then
      if not has("blind_devotion") then commands[#commands + 1] = "cast 'blind devotion'" end
      if not has("consummation") then commands[#commands + 1] = "cast consummation" end
      if not has("stone_fist") then commands[#commands + 1] = "cast 'stone fist'" end
    elseif hero and sublevel > 150 and armor < -500 and not has("dagger_hand") then
      commands[#commands + 1] = "cast 'dagger hand'"
    end
  elseif class == "shadowfist" then
    if lord then
      if not has("consummation") then commands[#commands + 1] = "cast consummation" end
      if not has("stone_fist") then commands[#commands + 1] = "cast 'stone fist'" end
    elseif hero and sublevel > 150 and armor < -500 and not has("dagger_hand") then
      commands[#commands + 1] = "cast 'dagger hand'"
    elseif hero and sublevel > 200 and not has("stone_fist") then commands[#commands + 1] = "cast 'stone fist'" end
  end

  if lord and (class == "assassin" or class == "rogue" or class == "black_circle_initiate") then
    if not has("alertness") then commands[#commands + 1] = "alertness" end
  end
  if util.lower(character.race) == "drider" then commands[#commands + 1] = "racial imbue" end
  if lord and class == "berserker" then
    commands[#commands + 1] = "rest"
    commands[#commands + 1] = "gtell remember to send the bzk :)"
  end
  local no_haven = class == "soldier" or class == "berserker" or class == "shadowfist" or
    class == "black_circle_initiate"
  if lord and not no_haven and vitals.mana > 2000 and grouped() and not has("detect_haven") then
    commands[#commands + 1] = "cast 'detect haven'"
  end
  if vitals.maxmove < 1000 and sublevel > 7 and class ~= "berserker" and not has("endurance") then
    commands[#commands + 1] = "cast endurance"
  end

  if mday then append(commands, data.custom[util.lower(character.name)]) end
  append(commands, config.preachup.custom[util.lower(character.name)] or
    config.preachup.custom[character.name])

  if not has("protection_good") and alignment < -300 then
    commands[#commands + 1] = "cast 'protection good'"
  end
  local no_sneak = class == "paladin" or class == "priest" or class == "berserker" or
    class == "wizard" or class == "bodyguard" or class == "stormlord"
  if hero and not has("move_hidden") then commands[#commands + 1] = "move hidden" end
  if level >= 51 and not no_sneak and not has("sneak") then
    if (class == "sorcerer" or class == "black_circle_initiate") and (lord or sublevel >= 5) then
      commands[#commands + 1] = "shadow form"
    else commands[#commands + 1] = "sneak" end
  end

  if not grouped() then
    if lord then
      if not has("intervention") then ask_bot(commands, config.preachup.priest_bots, "intervention") end
      if not has("invis") then commands[#commands + 1] = "cast 'improved invis'" end
    end
    if class == "sorcerer" and not has("defiled_flesh") and (sublevel >= 250 or level >= 51) then
      commands[#commands + 1] = "cast defiled"
      ask_bot(commands, config.preachup.priest_bots, "comf3")
    end
  else
    if vitals.surge > 0 then commands[#commands + 1] = "surge off" end
    if vitals.augment > 0 then commands[#commands + 1] = "augment off" end
    if vitals.quicken > 0 then commands[#commands + 1] = "quicken off" end
  end

  local monitor = monitor_target()
  if monitor then commands[#commands + 1] = "monitor " .. monitor end
  if level < 125 and not is_group_leader() then commands[#commands + 1] = "sleep" end
  return commands
end

function M.run()
  local state, config = Vago.state, Vago.config
  if config.preachup.mday == false and state.character.level == 125 and
      state.vitals.maxmana > 0 and state.vitals.mana / state.vitals.maxmana < 0.95 then
    rune.echo(rune.style.red("PreachUp:") .. " requested before full regeneration; staying asleep")
    return false, "low-regen"
  end
  Vago.events.emit("preachup.requested", state.character)
  if Vago.automation and Vago.automation.combat then Vago.automation.combat.cancel_actions() end
  local accepted, reason = submit(M.build(), "preachup:follower")
  Vago.events.emit("preachup.started", state.character, accepted, reason)
  return accepted, reason
end

function M.preach_group()
  if Vago.state.character.class_key ~= "priest" then return false, "not-priest" end
  if Vago.state.vitals.mana < 3500 then return false, "low-mana" end
  local commands, was_asleep = {}, is_position("sleep", "sleeping")
  if was_asleep then commands[#commands + 1] = "wake" end
  append(commands, {
    "gtell Spells incoming, sanctuary is last",
    "preach iron skin", "preach holy sight", "preach water breathing",
    "preach fortitudes", "preach foci", "preach aegis", "preach sanctuary",
  })
  if was_asleep then commands[#commands + 1] = "sleep" end
  return submit(commands, "preachup:priest")
end

return M
