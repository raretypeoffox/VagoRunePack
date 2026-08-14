local util = require("vago.core.util")
local affect_status = require("vago.ui.affect_status")
local M = {}

local function on_off(value, current)
  value = util.lower(value)
  if value == "on" then return true elseif value == "off" then return false elseif value == "" then return current end
  return nil
end

local function clean_action(value)
  return util.trim(value):match("^[%w%s'%-]+$") and util.trim(value) or nil
end

local function message(label, text, label_color)
  label_color = label_color or rune.style.cyan
  rune.echo(label_color(label .. ":") .. " " .. text)
end

local function state(value)
  return value and rune.style.green("ON") or rune.style.red("OFF")
end

local function help(title, syntax, rows)
  rune.echo(rune.style.bold(rune.style.cyan(title)))
  rune.echo("  " .. rune.style.yellow("Syntax: " .. syntax))
  for _, row in ipairs(rows or {}) do
    rune.echo("  " .. rune.style.yellow(row[1]) .. (row[2] and ("  " .. rune.style.gray(row[2])) or ""))
  end
end

function M.autocast_status()
  message("AutoCast", "Currently " .. state(Vago.config.automation.autocast))
  if Vago.config.automation.cast_spell and Vago.config.automation.cast_spell ~= "" then
    message("AutoCast", "Spell set to " .. rune.style.yellow(Vago.config.automation.cast_spell))
  end
  local surge = tonumber(Vago.config.automation.surge) or 1
  message("AutoCast", "Surge level set to " ..
    (surge == 1 and rune.style.red("OFF") or rune.style.yellow(tostring(surge))))
  message("AutoCast", "Auto surge set to " .. state(Vago.config.automation.autosurge))
  message("AutoCast", "Automated AOE set to " .. state(Vago.config.automation.autoaoe))
end

function M.handle_autocast(args)
  local toggle = on_off(args, Vago.config.automation.autocast)
  if toggle ~= nil and (util.lower(args) == "on" or util.lower(args) == "off") then
    Vago.config.set("automation.autocast", toggle)
  elseif util.trim(args) ~= "" then
    local spell = clean_action(args)
    if not spell then message("AutoCast Error", "Invalid spell name", rune.style.red); return end
    Vago.config.set("automation.cast_spell", spell:lower())
  end
  M.autocast_status()
end

function M.autoskill_status()
  message("AutoSkill", "Set to " .. state(Vago.config.automation.autoskill))
  local skill = Vago.config.automation.skill
  message("AutoSkill", "Current trigger skill is " ..
    (skill and skill ~= "" and rune.style.yellow(skill) or rune.style.red("not set")))
end

function M.handle_autoskill(args)
  args = util.trim(args)
  if args == "" then
    help("AutoSkill", "autoskill|as (on|off|<skill>)", {
      { "autoskill on|off", "Enable or disable automatic combat skills." },
      { "autoskill <skill>", "Set the skill used during battle." },
    })
    M.autoskill_status(); return
  end
  local lowered = util.lower(args)
  if lowered == "on" then
    if not Vago.config.automation.skill or Vago.config.automation.skill == "" then
      message("AutoSkill Error", "Set a skill first with autoskill <skill>", rune.style.red); return
    end
    Vago.config.set("automation.autoskill", true)
  elseif lowered == "off" then
    Vago.config.set("automation.autoskill", false)
  else
    local skill = clean_action(args)
    if not skill then message("AutoSkill Error", "Invalid skill name", rune.style.red); return end
    Vago.config.set("automation.skill", skill:lower())
  end
  M.autoskill_status()
end

local function excluded_names()
  local names = {}
  for name, excluded in pairs(Vago.config.healing.exclusions or {}) do
    if excluded then names[#names + 1] = util.name(name) end
  end
  table.sort(names, function(a, b) return util.lower(a) < util.lower(b) end)
  return names
end

function M.autoheal_status()
  message("AutoHeal", "Currently " .. state(Vago.config.automation.autoheal))
  local target = Vago.config.healing.target == "lowest" and "lowest HP %" or Vago.config.healing.target
  message("AutoHeal", "Target set to " .. rune.style.yellow(target))
  message("AutoHeal", "Exclusions: " .. rune.style.yellow(tostring(#excluded_names())))
end

function M.handle_autoheal(args)
  local words = util.split_words(args)
  local command, argument = util.lower(words[1]), util.trim(table.concat(words, " ", 2))
  if command == "" then
    help("AutoHeal — automatically heals during combat", "autoheal|ah <option>", {
      { "autoheal on|off", "Enable or disable automatic healing." },
      { "autoheal lowest|<name>", "Heal the lowest eligible groupmate or one fixed target." },
      { "autoheal exclude|ex <name>", "Exclude a groupmate from automatic healing." },
      { "autoheal include|inc|remove|rm <name>", "Remove a healing exclusion." },
      { "autoheal exclusions|list|show", "Show the exclusion list." },
      { "autoheal clear exclusions", "Clear every healing exclusion." },
    })
    M.autoheal_status(); return
  elseif command == "on" or command == "off" then
    Vago.config.set("automation.autoheal", command == "on")
  elseif command == "exclude" or command == "ex" then
    if argument == "" then message("AutoHeal Error", "Exclude needs a target name", rune.style.red); return end
    local name = util.name(argument); Vago.config.healing.exclusions[name] = true; Vago.config.save()
    message("AutoHeal", rune.style.yellow(name) .. " excluded from automatic healing")
    return
  elseif command == "include" or command == "inc" or command == "remove" or command == "rm" then
    if argument == "" then message("AutoHeal Error", command .. " needs a target name", rune.style.red); return end
    local name = util.name(argument); Vago.config.healing.exclusions[name] = nil; Vago.config.save()
    message("AutoHeal", rune.style.yellow(name) .. " removed from healing exclusions")
    return
  elseif command == "exclusions" or command == "excluded" or command == "list" or command == "show" then
    local names = excluded_names()
    message("AutoHeal", #names == 0 and rune.style.gray("Exclusion list is empty") or
      ("Exclusion list: " .. rune.style.yellow(table.concat(names, ", "))))
    return
  elseif command == "clear" and (argument == "" or util.lower(argument) == "exclusions" or util.lower(argument) == "excluded") then
    Vago.config.healing.exclusions = {}; Vago.config.save()
    message("AutoHeal", "Exclusion list cleared")
    return
  elseif command == "lowest" then
    Vago.config.set("healing.target", "lowest")
  elseif Vago.state.group.by_name[util.lower(args)] then
    Vago.config.set("healing.target", Vago.state.group.by_name[util.lower(args)].name)
  else
    message("AutoHeal Error", rune.style.yellow(util.name(args)) .. " is not in the group", rune.style.red); return
  end
  M.autoheal_status()
end

function M.autotarget_status()
  message("AutoTarget", "Set to " .. state(Vago.config.automation.autotarget))
  message("AutoTarget", "Caster delay: " .. rune.style.yellow(tostring(Vago.config.targeting.delay)) .. " seconds")
  message("AutoTarget", "Minimum HP: " .. rune.style.yellow(tostring(math.floor(Vago.config.targeting.min_hp * 100))) .. "%")
end

function M.handle_autotarget(args)
  local words = util.split_words(args)
  local command, value = util.lower(words[1]), tonumber(words[2])
  if command == "" then
    help("AutoTarget", "autotarget|at (on|off|delay <#>|hp <#>)", {
      { "autotarget on|off", "Automatically attack an eligible mob after entering or looking." },
      { "autotarget delay <0-5>", "Set the delay before attacking (default 1 second)." },
      { "autotarget hp <0-100>", "Set the minimum self HP needed to target (default 50%)." },
    })
    M.autotarget_status(); return
  elseif command == "on" or command == "off" then
    Vago.config.set("automation.autotarget", command == "on")
  elseif command == "delay" then
    if not value or value < 0 or value > 5 then
      message("AutoTarget Error", "Delay must be between 0 and 5", rune.style.red); return
    end
    Vago.config.set("targeting.delay", value)
  elseif command == "hp" then
    if not value or value < 0 or value > 100 then
      message("AutoTarget Error", "HP must be between 0 and 100", rune.style.red); return
    end
    Vago.config.set("targeting.min_hp", value / 100)
  else
    message("AutoTarget Error", "Use on, off, delay <#>, or hp <#>", rune.style.red); return
  end
  M.autotarget_status()
end

function M.handle_aoe(args)
  local value = on_off(args, Vago.config.automation.autoaoe)
  if util.trim(args) == "" then
    help("AOE", "aoe (on|off)", {
      { "aoe on", "Allow automatic area spells when at least three mobs are present." },
      { "aoe off", "Force automatic casting to use the configured single-target spell." },
    })
  elseif value == nil then
    message("AOE Error", "Expected on or off", rune.style.red); return
  else
    Vago.config.set("automation.autoaoe", value)
    if Vago.state.combat.active and Vago.automation then Vago.automation.combat.decide() end
  end
  message("AOE", "Automated AOE " .. state(Vago.config.automation.autoaoe))
  if Vago.automation and Vago.automation.spells then
    message("AOE", "Selected spell: " .. rune.style.yellow(Vago.automation.spells.select(Vago.state, Vago.config)))
  end
end

function M.autokill_status()
  message("AutoKill", "Set to " .. state(Vago.config.automation.autokill))
  local killstyle = Vago.config.automation.kill_command
  message("AutoKill", "Current killstyle is " ..
    (killstyle and killstyle ~= "" and rune.style.yellow(killstyle) or rune.style.red("not set")))
end

function M.handle_autokill(args)
  local value = on_off(args, Vago.config.automation.autokill)
  if util.trim(args) == "" then
    help("AutoKill", "autokill|autoattack (on|off)", {
      { "autokill on|off", "Attack with killstyle when the group leader emotes a target." },
      { "killstyle <style>", "Set the opening command, such as kill, bash, or backstab." },
    })
  elseif value == nil then
    message("AutoKill Error", "Expected on or off", rune.style.red); return
  else
    Vago.config.set("automation.autokill", value)
  end
  M.autokill_status()
end

function M.handle_killstyle(args)
  local style = clean_action(args)
  if not style then
    help("KillStyle", "killstyle|ks <style>", {
      { "killstyle <style>", "Set the command used after the leader's '<name> is killing <target>' emote." },
      { "autokill on|off", "Enable or disable attacking from the leader emote." },
    })
    M.autokill_status(); return
  end
  Vago.config.set("automation.kill_command", style:lower())
  message("KillStyle", "Trigger set to " .. rune.style.yellow(style:lower()))
  message("AutoKill", "Set to " .. state(Vago.config.automation.autokill))
end

function M.set_surge(value)
  value = util.lower(value):gsub("^s", "")
  if value == "off" then value = "1" end
  local level = tonumber(value)
  if not level or level < 1 or level > 5 then message("Surge Error", "Level must be 1-5", rune.style.red); return false end
  Vago.config.set("automation.surge", level)
  Vago.actions.submit({ command = level == 1 and "surge off" or ("surge " .. level), key = "manual:surge",
    priority = 120, expected_lag = 0.5, allow_suppressed = true })
  M.autocast_status()
  return true
end

function M.handle_autosurge(args)
  local value = on_off(args, Vago.config.automation.autosurge)
  if value == nil then message("AutoSurge Error", "Expected on or off", rune.style.red); return end
  if util.trim(args) ~= "" then Vago.config.set("automation.autosurge", value) end
  message("AutoSurge", "Auto surge is " .. state(Vago.config.automation.autosurge))
  M.autocast_status()
end

function M.handle_autobuff(args)
  local value = on_off(args, Vago.config.automation.autobuff)
  if util.trim(args) == "" then
    help("AutoBuff", "autobuff (on|off)", {
      { "autobuff on|off", "Recast configured out-of-combat buffs after combat." },
    })
  elseif value == nil then message("AutoBuff Error", "Expected on or off", rune.style.red); return
  else Vago.config.set("automation.autobuff", value) end
  message("AutoBuff", "Set to " .. state(Vago.config.automation.autobuff))
end

function M.handle_autofrenzy(args)
  local value = on_off(args, Vago.config.automation.autofrenzy)
  if util.trim(args) == "" then
    help("AutoFrenzy", "autofrenzy (on|off)", {
      { "autofrenzy on|off", "Maintain Frenzy after combat when class, race, and Fortitude allow it." },
      { "Paladin note", "Eligible oaths maintain Fervor even when AutoFrenzy is off." },
    })
  elseif value == nil then message("AutoFrenzy Error", "Expected on or off", rune.style.red); return
  else
    Vago.config.set("automation.autofrenzy", value)
    if value and Vago.automation.maintenance then Vago.automation.maintenance.process() end
  end
  message("AutoFrenzy", "Set to " .. state(Vago.config.automation.autofrenzy))
end

function M.handle_autostance(args)
  local value = on_off(args, Vago.config.automation.autostance)
  if util.trim(args) == "" then
    help("AutoStance", "autostance (on|off)", {
      { "autostance on|off", "Automatically switch to the selected physical stance." },
      { "stance <name|off>", "Choose or clear the stance used by AutoStance." },
    })
  elseif value == nil then message("AutoStance Error", "Expected on or off", rune.style.red); return
  else Vago.config.set("automation.autostance", value) end
  message("AutoStance", "Set to " .. state(Vago.config.automation.autostance))
  message("AutoStance", "Selected stance: " ..
    (Vago.config.automation.stance ~= "" and rune.style.yellow(Vago.config.automation.stance) or rune.style.red("not set")))
end

function M.handle_stance(args)
  local stance = clean_action(args)
  if not stance then
    help("Stance", "stance <name|off>", { { "stance <name|off>", "Set or clear the stance used by AutoStance." } })
    message("Stance", "Selected: " ..
      (Vago.config.automation.stance ~= "" and rune.style.yellow(Vago.config.automation.stance) or rune.style.red("not set")))
    return
  end
  if util.lower(stance) == "off" then stance = "" end
  Vago.config.set("automation.stance", stance:lower())
  message("Stance", stance ~= "" and ("Selected " .. rune.style.yellow(stance:lower())) or rune.style.red("Selection cleared"))
end

function M.handle_dancepattern(args)
  local dance = Vago.automation.bladedancer
  args = util.lower(args)
  if args == "" then
    local status = dance.status()
    message("DancePattern", "Current " .. rune.style.yellow(status.pattern) ..
      "; available: " .. table.concat(require("vago.data.bladedancer").pattern_names(false), ", "))
    return true
  end
  if Vago.state.character.class_key ~= "bladedancer" then
    message("DancePattern Error", "This command is only for Bladedancers", rune.style.red); return false
  end
  local accepted, result = dance.set_pattern(args)
  if not accepted then
    message("DancePattern Error", "Unknown pattern; available: " ..
      table.concat(require("vago.data.bladedancer").pattern_names(false), ", "), rune.style.red)
    return false
  end
  message("DancePattern", "Set to " .. rune.style.yellow(result))
  return true
end

function M.handle_nextdance(args)
  local words = util.split_words(args)
  if #words == 0 then
    help("NextDance", "nextdance|nextstance <dance> [0-20]", {
      { "nextdance inspire|veil|unend|dervish|bladedance [timer]", "Override the next pattern transition." },
    }); return true
  end
  if #words > 2 then message("NextDance Error", "Expected one dance name and optional timer", rune.style.red); return false end
  local accepted, result = Vago.automation.bladedancer.set_next(words[1], words[2])
  if not accepted then message("NextDance Error", tostring(result), rune.style.red); return false end
  message("NextDance", rune.style.yellow(result) .. " at timer " ..
    tostring(Vago.automation.bladedancer.next_threshold))
  return true
end

function M.handle_dancecheck()
  if Vago.state.character.class_key ~= "bladedancer" then
    message("DanceCheck Error", "This command is only for Bladedancers", rune.style.red); return false
  end
  local status = Vago.automation.bladedancer.status()
  message("DanceCheck", "pattern " .. rune.style.yellow(status.pattern) .. " | current " ..
    rune.style.green(status.current) .. " | trance " .. rune.style.yellow(status.trance) ..
    " | next " .. rune.style.yellow(status.next))
  return true
end

function M.handle_chat(args)
  local value = on_off(args, Vago.config.ui.chat)
  if util.trim(args) == "" then
    help("Chat History", "chatwindow (on|off)", {
      { "chatwindow on|off", "Enable or fully unload the filtered backtick chat pane." },
    })
  elseif value == nil then message("Chat Error", "Expected on or off", rune.style.red); return
  else
    Vago.config.set("ui.chat", value)
    if value then Vago.ui.chat.setup(true) else Vago.ui.chat.disable() end
  end
  message("Chat", "History " .. state(Vago.config.ui.chat) .. " — " ..
    rune.style.yellow("`") .. " cycles size; " .. rune.style.yellow("F1-F5") .. " filter")
end

function M.handle_preachup()
  local accepted, reason = Vago.automation.preachup.preach_group()
  if accepted then
    message("PreachUp", rune.style.green("Full group spell-up queued") ..
      "; sanctuary will be preached last")
  elseif reason == "not-priest" then
    message("PreachUp", "Not a priest!", rune.style.red)
  elseif reason == "low-mana" then
    message("PreachUp", "Need at least " .. rune.style.yellow("3500 mana") ..
      " before preaching a full spell-up", rune.style.red)
  elseif reason == "duplicate" then
    message("PreachUp", "A spell-up is already queued", rune.style.yellow)
  else
    message("PreachUp", "Could not queue spell-up: " .. tostring(reason), rune.style.red)
  end
end

function M.handle_prayer(args)
  args = util.trim(args)
  if Vago.state.character.class_key ~= "paladin" then
    message("Prayer Error", "Prayer is only available to Paladins", rune.style.red); return false
  end
  if args == "" then
    local selected = util.trim((Vago.config.preachup or {}).prayer)
    message("Prayer", selected ~= "" and rune.style.yellow(selected) or rune.style.red("OFF"))
    rune.echo("  " .. rune.style.gray("Use prayer <deity> or prayer off."))
    return true
  end
  if util.lower(args) == "off" then
    Vago.config.set("preachup.prayer", "")
    message("Prayer", rune.style.red("OFF")); return true
  end
  if not args:match("^[%a%-]+$") then
    message("Prayer Error", "Expected one deity name or off", rune.style.red); return false
  end
  Vago.config.set("preachup.prayer", args)
  message("Prayer", "Set to " .. rune.style.yellow(args))
  if not Vago.state.affects.by_id.prayer and Vago.state.can_automate() then
    Vago.actions.submit({ command = "cast prayer '" .. args .. "'", key = "manual:prayer",
      priority = 80, expected_lag = 2 })
  end
  return true
end

local function loot_toggle(path, label, args)
  local current = Vago.config.get(path)
  local value = on_off(args, current)
  if util.trim(args) ~= "" then
    if value == nil then message(label .. " Error", "Expected on or off", rune.style.red); return end
    Vago.config.set(path, value)
  end
  message(label, state(Vago.config.get(path)))
end

function M.handle_autojunk(args) loot_toggle("loot.autojunk", "AutoJunk", args) end
function M.handle_autoalleg(args) loot_toggle("loot.autoalleg", "AutoAlleg", args) end

function M.handle_allegbag(args)
  args = util.trim(args)
  if args ~= "" then
    local bag = clean_action(args)
    if not bag then message("AllegBag Error", "Invalid bag keyword", rune.style.red); return end
    Vago.config.set("loot.alleg_bag", bag:lower())
  end
  message("AllegBag", rune.style.yellow(Vago.config.loot.alleg_bag))
end

function M.handle_dropjunk()
  if Vago.automation.loot.request() then
    message("DropJunk", "Fresh inventory requested; allegiance items will be bagged before junk is dropped")
  else
    message("DropJunk", "GMCP inventory request was not accepted", rune.style.red)
  end
end

function M.handle_autofletch(args)
  args = util.trim(args)
  if args == "" then
    help("AutoFletch", "autofletch <ammo> <type> [component]|stop", {
      { "autofletch <ammo> <type>", "Craft continuously, one scheduler action at a time." },
      { "autofletch stop", "Stop after the command currently in flight." },
    })
    message("AutoFletch", Vago.automation.fletch.status()); return
  end
  local accepted, reason = Vago.automation.fletch.start(args)
  if accepted then message("AutoFletch", Vago.automation.fletch.status(), rune.style.green)
  else message("AutoFletch Error", tostring(reason), rune.style.red) end
end

function M.handle_recovery(args)
  local command = util.lower(util.trim(args))
  if command == "" or command == "status" then
    message("Recovery", Vago.automation.recovery.status(),
      Vago.state.recovery.active and rune.style.red or rune.style.cyan)
  elseif command == "cancel" then
    Vago.automation.recovery.cancel("manual")
    message("Recovery", "cancelled; ordinary automation may resume")
  elseif command == "retry" then
    local accepted, reason = Vago.automation.recovery.retry()
    message("Recovery", accepted and "guarded route retry started" or ("retry stopped: " .. tostring(reason)),
      accepted and rune.style.green or rune.style.red)
  else
    message("Recovery Error", "Expected status, cancel, or retry", rune.style.red)
  end
end

function M.handle_trace(args)
  local value = on_off(args, Vago.config.support.trace_actions)
  if util.trim(args) ~= "" then
    if value == nil then message("Trace Error", "Expected on or off", rune.style.red); return end
    Vago.config.set("support.trace_actions", value)
  end
  message("Action Trace", state(Vago.config.support.trace_actions))
end

function M.handle_grouporder(args)
  local phrase = util.lower(util.trim(args))
  local allowed = {
    n = true, s = true, e = true, w = true, u = true, d = true,
    north = true, south = true, east = true, west = true, up = true, down = true,
    sleep = true, wake = true, rest = true, stand = true, preach = true, preachup = true,
    dropjunk = true, dj = true, ["check missing"] = true, ["missing followers"] = true,
  }
  if not Vago.config.support.ordering then
    message("GroupOrder", "Disabled in support.ordering", rune.style.red); return
  end
  if util.lower(Vago.state.group.leader) ~= util.lower(Vago.state.character.name) then
    message("GroupOrder", "Only the current GMCP group leader may order followers", rune.style.red); return
  end
  if not allowed[phrase] then
    message("GroupOrder", "Command is not in the ordering allowlist", rune.style.red); return
  end
  Vago.actions.submit({ command = "gtell " .. phrase, key = "support:group-order",
    priority = 130, expected_lag = 0.25, allow_suppressed = true })
end

local function password_override_active()
  local configured = Vago.config.profile and Vago.config.profile.password
  return configured ~= nil and tostring(configured) ~= ""
end

local function password_status()
  local source, reason = Vago.session.password_source()
  if source == "profile" then
    message("Password", "configured by this character's profile override")
  elseif source == "shared" then
    message("Password", "configured by the shared profiles/password.txt file")
  else
    message("Password", "not configured" .. (reason and (" (" .. tostring(reason) .. ")") or ""), rune.style.red)
  end
end

function M.handle_password(args)
  args = util.trim(args)
  if args == "" then
    help("Shared Password", "pwd <password>|clear", {
      { "pwd <password>", "Set the shared password used by every profile without an override." },
      { "pwd clear", "Delete only the shared password file." },
    })
    password_status()
    message("Password Warning", "password-setting input is hidden from echo and logs but remains in Rune command history",
      rune.style.yellow)
    return true
  end

  local ok, reason
  if util.lower(args) == "clear" then
    ok, reason = Vago.session.clear_shared_password()
    if ok then
      message("Password", reason == "already missing" and "shared password was already clear" or "shared password cleared")
    else
      message("Password Error", tostring(reason), rune.style.red)
      return false
    end
  else
    ok, reason = Vago.session.set_shared_password(args)
    if not ok then
      message("Password Error", tostring(reason), rune.style.red)
      return false
    end
    message("Password", "shared password updated")
    message("Password Warning", "the submitted password remains in Rune command history", rune.style.yellow)
  end

  if password_override_active() then
    message("Password", "this character's profile override still takes precedence", rune.style.yellow)
  end
  return true
end

function M.status()
  local action = Vago.actions.status()
  message("VagoRunePack " .. tostring(Vago.version), string.format("%s %s | HP %d/%d MP %d/%d | lag %d | combat %s | queue %d",
    Vago.state.character.name ~= "" and rune.style.cyan(Vago.state.character.name) or rune.style.gray("unknown"),
    Vago.state.character.class ~= "" and rune.style.yellow(Vago.state.character.class) or rune.style.gray("class?"),
    Vago.state.vitals.hp, Vago.state.vitals.maxhp, Vago.state.vitals.mana, Vago.state.vitals.maxmana,
    Vago.state.vitals.lag, Vago.state.combat.active and
      (Vago.state.combat.opponent ~= "" and Vago.state.combat.opponent or "yes") or "no", action.queued))
  local blocked = Vago.state.automation_block_reason()
  message("Automation", blocked and rune.style.red("BLOCKED: " .. blocked) or rune.style.green("ready"))
  message("AutoCast", state(Vago.config.automation.autocast) .. " | spell " ..
    rune.style.yellow(Vago.config.automation.cast_spell ~= "" and Vago.config.automation.cast_spell or "not set") ..
    " | mana " .. tostring(Vago.state.vitals.mana) .. " | class policy " ..
    rune.style.yellow((Vago.automation and Vago.automation.combat.class_name) or "not loaded"))
  if action.inflight then message("Action", "in flight: " .. rune.style.yellow(action.inflight.command))
  elseif action.queued > 0 then message("Action", tostring(action.queued) .. " queued; lag " .. tostring(Vago.state.vitals.lag))
  else message("Action", rune.style.gray("queue empty")) end
end

function M.handle_affects(args)
  local words = util.split_words(args)
  local columns = tonumber(words[1])
  if words[1] and not columns then
    message("Affects Error", "Optional column count must be 1, 2, or 3", rune.style.red); return false
  end
  if columns and (columns < 1 or columns > 3) then
    message("Affects Error", "Column count must be 1, 2, or 3", rune.style.red); return false
  end
  affect_status.show(Vago.state, { columns = columns })
end

function M.commands_help()
  local style = rune.style
  local function heading(text) rune.echo(style.bold(style.cyan(text))) end
  local function command(syntax, description) rune.echo("  " .. style.yellow(syntax) .. "  " .. style.gray(description)) end
  local function enabled(value) return value and style.green("ON") or style.red("OFF") end

  rune.echo("")
  heading("VagoRunePack — key commands")
  rune.echo(string.format("  Character: %s  Class: %s  |  Kill %s  Cast %s  Heal %s  Skill %s  Target %s",
    Vago.state.character.name ~= "" and style.cyan(Vago.state.character.name) or style.gray("unknown"),
    Vago.state.character.class ~= "" and style.yellow(Vago.state.character.class) or style.gray("unknown"),
    enabled(Vago.config.automation.autokill), enabled(Vago.config.automation.autocast), enabled(Vago.config.automation.autoheal),
    enabled(Vago.config.automation.autoskill), enabled(Vago.config.automation.autotarget)))

  heading("Combat automation")
  command("autokill|autoattack [on|off]", "Attack when the group leader emotes '<leader> is killing <target>'.")
  command("killstyle|ks <style>", "Set the leader-emote and autotarget opening command.")
  command("autocast|ac [on|off|spell]", "Toggle casting or select the combat spell.")
  command("aoe [on|off]", "Allow or suppress automatic AOE spell selection.")
  command("autoheal|ah [options]", "Configure healing; type autoheal for complete help.")
  command("autoskill|as [on|off|skill]", "Configure the automatic combat skill.")
  command("autotarget|at [on|off|delay #|hp #]", "Configure automatic room targeting.")
  command("autorescue|ar <command>", "Manage autorescue; type ar for complete help.")

  heading("Buffs, surge, stance, and chat")
  command("preachup", "Priest: preach the full Artemis group spell-up, sanctuary last.")
  command("autobuff [on|off]", "Recast configured buffs after combat.")
  command("autofrenzy [on|off]", "Maintain eligible Frenzy; Paladin Fervor follows oath rules.")
  command("prayer [<deity>|off]", "Paladin: show, set, or disable maintained Prayer.")
  command("autosurge|asurge [on|off]", "Allow automatic surge adjustment.")
  command("1-5 | s1-s5", "Set the desired surge level; level 1 means off.")
  command("autostance [on|off]", "Toggle automatic stance switching.")
  command("stance <name|off>", "Select or clear the automatic stance.")
  command("dancepattern [pattern]", "Bladedancer: select default, melee, tank, inspire, fast_inspire, prac, or unend_inspire.")
  command("nextdance <dance> [0-20]", "Bladedancer: override the next timer-based transition.")
  command("dancecheck", "Bladedancer: show current dance, pattern, trance depth, and pending override.")
  command("chatwindow [on|off]", "chatwindow on enables the chat window. Press ` to view window.")

  heading("Loot hygiene")
  command("dropjunk|dj", "Request a fresh inventory and bag allegiance items before dropping known junk.")
  command("autojunk [on|off]", "Toggle automatic disposal of explicitly whitelisted junk.")
  command("autoalleg [on|off]", "Toggle automatic allegiance-item bagging.")
  command("allegbag [keyword]", "Show or set the allegiance bag keyword.")
  command("autofletch <ammo> <type> [component]|stop", "Sequential fletching for Archer, Assassin, and Fusilier.")
  command("recovery status|cancel|retry", "Inspect or control guarded death recovery.")
  command("vtrace [on|off]", "Opt in to echoing every scheduler command for diagnosis.")
  command("grouporder <allowlisted command>", "Leader-only opt-in follower ordering.")
  command("pwd [<password>|clear]", "Show, set, or clear the shared login password; type pwd for security details.")

  heading("Status and diagnostics")
  command("vago", "Show character, vitals, combat, lag, and action-queue status.")
  command("/affects [1-3]", "Show class/race-aware affects in one to three columns.")
  command("/vago status|queue|pump|refresh|version", "Inspect, wake, or refresh package state.")
  command("/lua Vago.state.<section>", "Inspect character, vitals, affects, group, room, or combat state.")
  command("/gmcp", "Show GMCP negotiation, subscriptions, and handlers.")

  heading("MDAY follower behavior")
  rune.echo("  " .. style.gray("Leader tells are authenticated and restricted to allowlisted commands."))
  command("leader: preach|preachup", "Run this follower's Artemis class/race spell-up.")
  command("leader: enter <portal>", "Enter normal or color-coded portals; en/ent/ente also work.")
  command("leader: movement and support", "Directions, sleep/wake, planes, shrine, saves, surge, and class requests.")
  rune.echo("  " .. style.gray("Automation pauses while disconnected, dead, sleeping, resting, or in a safe room."))
  rune.echo("")
end

function M.setup()
  rune.alias.exact("autokill", M.handle_autokill, { group = "vago", name = "vago-autokill" })
  rune.alias.exact("autoattack", M.handle_autokill, { group = "vago", name = "vago-autoattack" })
  rune.alias.exact("killstyle", M.handle_killstyle, { group = "vago", name = "vago-killstyle" })
  rune.alias.exact("ks", M.handle_killstyle, { group = "vago", name = "vago-ks" })
  rune.alias.exact("aoe", M.handle_aoe, { group = "vago", name = "vago-aoe" })
  rune.alias.exact("autocast", M.handle_autocast, { group = "vago", name = "vago-autocast" })
  rune.alias.exact("ac", M.handle_autocast, { group = "vago", name = "vago-ac" })
  rune.alias.exact("autoskill", M.handle_autoskill, { group = "vago", name = "vago-autoskill" })
  rune.alias.exact("as", M.handle_autoskill, { group = "vago", name = "vago-as" })
  rune.alias.exact("autoheal", M.handle_autoheal, { group = "vago", name = "vago-autoheal" })
  rune.alias.exact("ah", M.handle_autoheal, { group = "vago", name = "vago-ah" })
  rune.alias.exact("autotarget", M.handle_autotarget, { group = "vago", name = "vago-autotarget" })
  rune.alias.exact("at", M.handle_autotarget, { group = "vago", name = "vago-at" })
  rune.alias.exact("autosurge", M.handle_autosurge, { group = "vago", name = "vago-autosurge" })
  rune.alias.exact("asurge", M.handle_autosurge, { group = "vago", name = "vago-asurge" })
  for level = 1, 5 do
    local value = tostring(level)
    rune.alias.exact(value, function() M.set_surge(value) end, { group = "vago", name = "vago-surge-" .. value })
    rune.alias.exact("s" .. value, function() M.set_surge(value) end, { group = "vago", name = "vago-surge-s" .. value })
  end
  rune.alias.exact("autobuff", M.handle_autobuff, { group = "vago", name = "vago-autobuff" })
  rune.alias.exact("autofrenzy", M.handle_autofrenzy, { group = "vago", name = "vago-autofrenzy" })
  rune.alias.exact("autostance", M.handle_autostance, { group = "vago", name = "vago-autostance" })
  rune.alias.exact("stance", M.handle_stance, { group = "vago", name = "vago-stance" })
  rune.alias.exact("dancepattern", M.handle_dancepattern, { group = "vago", name = "vago-dance-pattern" })
  rune.alias.exact("nextdance", M.handle_nextdance, { group = "vago", name = "vago-next-dance" })
  rune.alias.exact("nextstance", M.handle_nextdance, { group = "vago", name = "vago-next-stance" })
  rune.alias.exact("dancecheck", M.handle_dancecheck, { group = "vago", name = "vago-dance-check" })
  rune.alias.exact("chatwindow", M.handle_chat, { group = "vago", name = "vago-chat" })
  rune.alias.exact("preachup", M.handle_preachup, { group = "vago", name = "vago-preachup" })
  rune.alias.exact("prayer", M.handle_prayer, { group = "vago", name = "vago-prayer" })
  rune.alias.exact("dropjunk", M.handle_dropjunk, { group = "vago", name = "vago-dropjunk" })
  rune.alias.exact("dj", M.handle_dropjunk, { group = "vago", name = "vago-dj" })
  rune.alias.exact("autojunk", M.handle_autojunk, { group = "vago", name = "vago-autojunk" })
  rune.alias.exact("autoalleg", M.handle_autoalleg, { group = "vago", name = "vago-autoalleg" })
  rune.alias.exact("allegbag", M.handle_allegbag, { group = "vago", name = "vago-allegbag" })
  rune.alias.exact("autofletch", M.handle_autofletch, { group = "vago", name = "vago-autofletch" })
  rune.alias.exact("recovery", M.handle_recovery, { group = "vago", name = "vago-recovery" })
  rune.alias.exact("vtrace", M.handle_trace, { group = "vago", name = "vago-trace" })
  rune.alias.exact("grouporder", M.handle_grouporder, { group = "vago", name = "vago-group-order" })
  rune.alias.exact("pwd", function(args)
    M.handle_password(args)
  end, { group = "vago", name = "vago-password" })
  rune.alias.exact("vago", M.status, { group = "vago", name = "vago-status-alias" })
  rune.alias.exact("cmds", M.commands_help, { group = "vago", name = "vago-cmds" })
end

return M
