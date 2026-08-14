local util = require("vago.core.util")
local M = {}

function M.handle(args)
  local words = util.split_words(args)
  local command = util.lower(words[1])
  if command == "" or command == "status" then Vago.commands.aliases.status()
  elseif command == "queue" then
    local status = Vago.actions.status()
    rune.echo(rune.style.cyan("VagoRunePack:") .. " queued=" .. status.queued ..
      " inflight=" .. (status.inflight and rune.style.yellow(status.inflight.command) or rune.style.gray("none")))
  elseif command == "pump" then Vago.actions.pump()
  elseif command == "refresh" then
    local ok, count = Vago.session.request_state()
    rune.echo((ok and rune.style.green("GMCP refresh:") or rune.style.red("GMCP refresh:")) ..
      (ok and (" requested " .. count .. " state packages; waiting for AVATAR replies") or
        " no requests were accepted"))
  elseif command == "recovery" then
    Vago.commands.aliases.handle_recovery(table.concat(words, " ", 2))
  elseif command == "version" then rune.echo(rune.style.cyan("VagoRunePack:") .. " " .. Vago.version)
  else rune.echo(rune.style.yellow("Usage:") .. " /vago status|queue|pump|refresh|recovery|version") end
end

function M.setup()
  rune.command.add("vago", M.handle, "VagoRunePack diagnostics", { group = "vago" })
  rune.command.add("affects", function(args)
    Vago.commands.aliases.handle_affects(args)
  end, "Show class/race-aware affects", { group = "vago" })
end

return M
