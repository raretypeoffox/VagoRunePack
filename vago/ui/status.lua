local M = {}

local function ratio(current, maximum)
  if maximum <= 0 then return "-" end
  return tostring(math.floor(current * 100 / maximum)) .. "%"
end

function M.render()
  local state, config = Vago.state, Vago.config
  local style = rune.style
  -- Older Rune builds lose their VM-local connection flag on /reload. Vago's
  -- recovered session state is also authoritative once GMCP traffic succeeds.
  local connected = state.session.connected or (rune.state and rune.state.connected == true) or false
  local identity = connected and (state.character.name ~= "" and state.character.name or "Connected") or "Disconnected"
  local opponent = state.combat.opponent ~= "" and state.combat.opponent or
    (state.character.opponent ~= "" and state.character.opponent or "?")
  local opponent_health = ratio(state.character.opponent_hp, state.character.opponent_maxhp)
  local combat = state.recovery.active and ("RECOVERY: " .. tostring(state.recovery.phase)) or
    (state.combat.active and ("COMBAT: " .. opponent ..
    (opponent_health ~= "-" and (" (" .. opponent_health .. ")") or "")) or nil)
  local flags = {
    config.automation.autocast and style.blue("C") or style.gray("-"),
    config.automation.autoheal and style.yellow("H") or style.gray("-"),
    config.automation.autoskill and style.white("S") or style.gray("-"),
    config.automation.autotarget and style.red("T") or style.gray("-"),
  }
  local automation_labels = style.white("[") .. table.concat(flags) .. style.white("]")
  if config.automation.autorescue then automation_labels = automation_labels .. " " .. style.cyan("AR") end
  automation_labels = automation_labels .. " "
  local vitals = string.format(" HP %d/%d(%s) MP %d/%d(%s)",
      state.vitals.hp, state.vitals.maxhp, ratio(state.vitals.hp, state.vitals.maxhp), state.vitals.mana,
      state.vitals.maxmana, ratio(state.vitals.mana, state.vitals.maxmana))
  local identity_color = not connected and style.red or (state.character.name ~= "" and style.cyan or style.yellow)
  local center
  if combat then center = style.red(combat)
  else
    local position = tostring(state.vitals.position or "unknown"):lower()
    local color = (position == "stand" or position == "standing") and style.cyan or
      (position == "rest" or position == "resting") and style.blue or
      (position == "sleep" or position == "sleeping") and style.magenta or
      (position == "dead" or position == "incapacitated" or position == "mortally wounded" or
        position == "stunned") and style.red or style.gray
    local room = state.room.name ~= "" and state.room.name or "Unknown room"
    center = color(position:upper() .. ": " .. room)
  end
  return { left = identity_color(identity) .. style.white(vitals),
    center = center,
    right = automation_labels .. style.white(string.format("lag:%d grp:%d", state.vitals.lag, #state.group.members)) }
end

function M.apply_layout()
  local layout = { bottom = { "input", "status" } }
  local chat = Vago.ui and Vago.ui.chat
  local entries = chat and chat.layout_entries and chat.layout_entries() or nil
  if entries and #entries > 0 then layout.top = entries end
  rune.ui.layout(layout)
end

function M.setup()
  if not Vago.config.ui.status then return end
  rune.ui.bar("status", M.render, { name = "vago-status", group = "vago" })
  M.apply_layout()
end

return M
