return {
  character = "__CHARACTER__",
  password = __PASSWORD__,
  package_root = "__PACKAGE_ROOT__",
  overrides = {
    -- Artemis-compatible MDAY date detection subtracts this many hours from
    -- local time to obtain the AVATAR server date.
    -- mday = { timezone_difference = 0 },
    automation = { autocast = true, autoskill = true, autoheal = false },
    -- loot = { autojunk = true, autoalleg = true, alleg_bag = "alleg", pace = 0.1 },
    -- recovery = { heal_bots = { "MyHealBot" }, routes = {} },
    -- class = {
    --   bladedancer = { pattern = "default", min_opponent_hp = 0.30 },
    --   monk = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
    --   shadowfist = { qi_enabled = true, min_inner_qi = 7, min_outer_qi = 10, outer_opponent_level = 180 },
    -- },
    -- maintenance = { wake_when_recovered = true, alignment_warning = true,
    --   alignment_threshold = 750, warning_cooldown = 600, high_magick_spell = "" },
    -- support = { auto_gurney = false, salvation = false, soul_cleanse = false,
    --   threnody = false, remove_curse = false, poison = false,
    --   ordering = false, trace_actions = false },
    -- preachup = {
    --   prayer = "", intervention_target = "", paladin_oath = "",
    --   cleric_spell = "", stratums = {},
    --   custom = { Mychar = { "cast 'personal buff'" } },
    -- },
    ui = { chat = false },
  },
}
