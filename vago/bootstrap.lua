local M = {}

function M.start(profile, package_root)
  if rawget(_G, "Vago") and Vago._started then return Vago end
  local namespace = { version = "v0.1.0-beta.1", _started = false }
  rawset(_G, "Vago", namespace)

  namespace.package_root = package_root or (profile and profile.package_root)
  namespace.util = require("vago.core.util")
  namespace.loader = require("vago.core.loader").configure(namespace.package_root)
  namespace.events = require("vago.core.events")
  namespace.state = require("vago.core.state")
  namespace.state.reset()
  namespace.state.bind(namespace.events)
  namespace.config = require("vago.core.config").load(profile)
  namespace.actions = require("vago.core.actions")
  namespace.actions.reset()

  namespace.gmcp = require("vago.gmcp.init")
  namespace.gmcp.setup()

  namespace.commands = {}
  namespace.commands.aliases = require("vago.commands.aliases")
  namespace.commands.slash = require("vago.commands.slash")
  namespace.commands.leader = require("vago.commands.leader")
  namespace.commands.rescue = require("vago.commands.rescue")
  namespace.commands.special = require("vago.commands.special")
  namespace.commands.aliases.setup()
  namespace.commands.slash.setup()
  namespace.commands.leader.setup()
  namespace.commands.rescue.setup()
  namespace.commands.special.setup()

  namespace.session = require("vago.core.session")
  namespace.session.setup()
  namespace.automation = require("vago.automation.init")
  namespace.automation.setup()

  namespace.triggers = { combat = require("vago.triggers.combat"), feedback = require("vago.triggers.feedback"),
    follow = require("vago.triggers.follow"), recovery = require("vago.triggers.recovery") }
  namespace.triggers.combat.setup()
  namespace.triggers.feedback.setup()
  namespace.triggers.follow.setup()
  namespace.triggers.recovery.setup()
  -- Travel intentionally registers after fallback triggers so its correlated
  -- LORD INFO handler owns the shared named plane-follow registration.
  namespace.automation.travel.setup()

  namespace.ui = { chat = require("vago.ui.chat"), status = require("vago.ui.status"),
    affect_status = require("vago.ui.affect_status") }
  namespace.ui.chat.setup()
  namespace.ui.status.setup()
  namespace._started = true
  rune.echo(rune.style.cyan("VagoRunePack:") .. " version " .. namespace.version .. " loaded")
  return namespace
end

return M
