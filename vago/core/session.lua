local M = {}

M._open = function(path, mode)
  if not io or not io.open then return nil, "file access is unavailable" end
  return io.open(path, mode)
end

M._remove = function(path)
  if not os or not os.remove then return nil, "file access is unavailable" end
  return os.remove(path)
end

local function password_path()
  local root = Vago.package_root or (Vago.config.profile and Vago.config.profile.package_root)
  if not root or root == "" then return nil, "package root is not configured" end
  local separator = package.config and package.config:sub(1, 1) or "/"
  return root .. separator .. "profiles" .. separator .. "password.txt"
end

local function file_is_missing(open_error, open_code)
  if tonumber(open_code) == 2 then return true end
  local text = tostring(open_error or ""):lower()
  return text:find("no such file", 1, true) ~= nil or text == "missing"
end

local function shared_password()
  local path, path_error = password_path()
  if not path then return nil, path_error end
  local handle, open_error, open_code = M._open(path, "rb")
  if not handle then
    if open_error == "file access is unavailable" then return nil, open_error end
    if file_is_missing(open_error, open_code) then return nil, "shared password is not configured" end
    return nil, "cannot read shared password file: " .. tostring(open_error)
  end
  local value = handle:read("*a") or ""
  handle:close()
  value = value:gsub("^\239\187\191", ""):gsub("[\r\n]+$", "")
  if value == "" or value:find("[\r\n]") then return nil, "shared password file is empty or malformed" end
  return value
end
M._shared_password = shared_password

function M.password()
  local configured = Vago.config.profile and Vago.config.profile.password
  if configured ~= nil and tostring(configured) ~= "" then return tostring(configured) end
  return M._shared_password()
end

function M.password_source()
  local configured = Vago.config.profile and Vago.config.profile.password
  if configured ~= nil and tostring(configured) ~= "" then return "profile" end
  local value, reason = M._shared_password()
  if value then return "shared" end
  return nil, reason
end

function M.set_shared_password(value)
  value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if value == "" or value:find("[\r\n]") then return false, "password must be a non-empty single line" end
  local path, path_error = password_path()
  if not path then return false, path_error end
  local handle, open_error = M._open(path, "wb")
  if not handle then return false, "cannot open shared password file: " .. tostring(open_error) end
  local written, write_error = handle:write(value)
  if not written then
    handle:close()
    return false, "cannot write shared password file: " .. tostring(write_error)
  end
  local closed, close_error = handle:close()
  if not closed then return false, "cannot finish shared password file: " .. tostring(close_error) end
  return true
end

function M.clear_shared_password()
  local path, path_error = password_path()
  if not path then return false, path_error end
  local handle, open_error, open_code = M._open(path, "rb")
  if not handle and open_error == "file access is unavailable" then return false, open_error end
  if not handle and file_is_missing(open_error, open_code) then return true, "already missing" end
  if not handle then return false, "cannot read shared password file: " .. tostring(open_error) end
  handle:close()
  local removed, remove_error = M._remove(path)
  if not removed then return false, "cannot remove shared password file: " .. tostring(remove_error) end
  return true, "removed"
end

function M.reconnect()
  local address = rune.store and rune.store.get and rune.store.get("last_address")
  if type(address) ~= "string" or address == "" then address = Vago.config.server end
  rune.connect(address)
  return address
end

function M.request_state()
  local accepted = 0
  local connected = Vago.state.session.connected or (rune.state and rune.state.connected == true)
  local reported_enabled = rune.gmcp.is_enabled and rune.gmcp.is_enabled() or false
  if connected and not reported_enabled then
    -- Core.Supports.Add is additive, so this repairs the lost Lua subscription
    -- state in older Rune builds without replacing other scripts' packages.
    rune.gmcp.send("Core.Supports.Add", { "Char 1", "Room 1" })
  end
  -- List is the snapshot request. Add and Remove are server-pushed deltas and
  -- have handlers, but requesting them as if they were snapshots is invalid.
  for _, package in ipairs({ "Char.Status", "Char.Vitals", "Char.Group.List", "Room.Info", "Room.Players",
      "Char.Items.Inv" }) do
    local ok = rune.gmcp.send(package)
    if ok then accepted = accepted + 1 end
  end
  -- Older Rune builds report GMCP as disabled after /reload even though the
  -- connection still accepts GMCP traffic. A successful request is stronger
  -- evidence than that stale VM-local flag.
  if accepted > 0 then
    Vago.state.update("session", { connected = true, gmcp = true })
    if rune.session and rune.session.set then rune.session.set("vago.connected", "true") end
  end
  return accepted > 0, accepted
end

function M.setup()
  rune.hooks.on("echo", function(text)
    local argument = type(text) == "string" and text:match("^pwd%s+(.+)$") or nil
    if argument then
      argument = argument:gsub("^%s+", ""):gsub("%s+$", "")
      if argument ~= "" and argument:lower() ~= "clear" then return false end
    end
    return text
  end, { name = "vago-password-echo", group = "vago", priority = 10 })

  rune.hooks.on("connected", function(address)
    if rune.session and rune.session.set then rune.session.set("vago.connected", "true") end
    Vago.state.update("session", { connected = true, address = address })
    Vago.events.emit("session.connected", address)
  end, { name = "vago-connected", group = "vago" })
  rune.hooks.on("disconnected", function()
    if rune.session and rune.session.delete then rune.session.delete("vago.connected") end
    if Vago.gmcp and Vago.gmcp.character then Vago.gmcp.character.clear_cache() end
    Vago.state.update("session", { connected = false, gmcp = false })
    Vago.state.set_combat(false, "", "disconnect")
    Vago.actions.reset()
    Vago.events.emit("session.disconnected")
  end, { name = "vago-disconnected", group = "vago" })
  rune.hooks.on("gmcp_enabled", function()
    Vago.state.update("session", { gmcp = true })
    M.request_state()
  end, { name = "vago-gmcp-enabled", group = "vago", priority = 110 })
  rune.hooks.on("ready", function()
    if Vago.config.session.auto_connect and not Vago.state.session.connected then rune.connect(Vago.config.server) end
  end, { name = "vago-auto-connect", group = "vago" })
  rune.bind("ctrl+r", M.reconnect, { name = "vago-reconnect", group = "vago" })

  rune.trigger.starts("By what name do you wish to be known?", function()
    if Vago.config.session.auto_login and Vago.config.profile.character ~= "" then rune.send_raw(Vago.config.profile.character) end
  end, { name = "vago-login-name", group = "vago-session" })
  rune.trigger.starts("Your Password:", function()
    if not Vago.config.session.auto_login then return end
    local password = M.password()
    if password then rune.send_raw(password)
    else rune.echo(rune.style.red("Vago login:") ..
      " no password configured; set profile.password or profiles/password.txt") end
  end, { name = "vago-login-password", group = "vago-session" })
  rune.trigger.starts("Do you wish to reconnect? (Y/n)?", function()
    if Vago.config.session.reconnect then rune.send_raw("y") end
  end, { name = "vago-login-reconnect", group = "vago-session" })

  -- Connection and GMCP may predate this Lua VM after /reload. Hooks are edge
  -- notifications, so initialize from Rune's live client-owned state as well.
  local remembered_connected = rune.session and rune.session.get and rune.session.get("vago.connected") == "true"
  local restored_identity = Vago.state.character.name ~= "" and Vago.state.character.class_key ~= ""
  local connected = (rune.state and rune.state.connected == true) or remembered_connected or restored_identity
  local gmcp_enabled = connected and rune.gmcp.is_enabled and rune.gmcp.is_enabled() or false
  Vago.state.update("session", {
    connected = connected,
    gmcp = gmcp_enabled,
    address = connected and rune.state.address or nil,
  })
  -- On /reload the connected socket survives but older Rune builds lose their
  -- Lua-side GMCP-enabled flag. Sending snapshot requests is still valid and
  -- repopulates the fresh Vago state without requiring a reconnect.
  if connected then M.request_state() end
end

return M
