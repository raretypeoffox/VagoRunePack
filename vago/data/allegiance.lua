-- Artemis allegiance classification reduced to the item names and keyword
-- exceptions needed for unattended bagging. Clues, planes, progress, and
-- cross-character reporting deliberately do not belong in Rune.
local names = {
  "Havynne's Lantern", "Golden Bow", "Bloodletter Flail", "Sacrificial Knife",
  "Diamond Dagger", "Ring Of The White Flame", "Signet Of The Pure Flame",
  "Ram's Head staff", "Shard-Embedded Whip", "Heavy Shroud", "Sultan's Turban",
  "Sceptre Of Creation", "Exotic Robes", "Broken Blade Of Karnath", "Ice Collar",
  "Netherworld Dagger", "Black Sword Of The Keep", "Golden Sleeves", "Sun Staff",
  "Ice Hound's Tooth", "Ice Bow", "Vial Of Unfinished Portal Serum",
  "Seething Ball Of Blue Flame", "Stone Platemail", "Dark Purple Robe", "Lavabomb",
  "Dancing Katana", "Viper Fang", "Buckler Bracelet", "Small Steam Gun",
  "Pair Of Wind-Ravaged Boots", "Incantation Note", "Aurora Bow",
  "Earthen Mace Of Might", "Cape Of Angel Feathers", "Grim Bone Shield",
  "Ritual Purification Wand", "Staff Of The Lower Planes",
  "Decaying Vest Made From Cracked Leather", "Massive Slate-grey Sledgehammer",
  "Black Whip", "Green Web Veil", "Bloodstained Blindfold", "Obsidian Sledgehammer",
  "Crumpled Note", "Crystal Ball", "Storm-skin Cloak",
  "Black Wand With A Grinning Skull", "Ethereal Blade", "Dancing Rapier",
  "Omayra's Kit", "Blade of Discord", "Radiance Of Wickedness",
  "Suit Of Dress Plate", "Black Master's Hood", "Clear Psi-Blade", "Blue Psi-Blade",
  "Ring Of Minor Imagery", "Pair Of Kzinti Slaughter Gloves",
  'Whip, "Death-Tamer"', "Silver Dagger With A Golden Handle",
  "Blueish-White Stone", "Aura Of Domination", "Mark Of Madness",
  "Amulet With A Small Silver Sword Inscribed On It", "Panthrodrine-Skin Leggings",
  "Flaming Phoenix Feather", "Devilish Lance", "Show Of Loyalty",
  "Dress Of Silk And Velvet Rags", "Glowing Iron Skewer", "Shaleskin Arm Guard",
  "Baleflame", "Steel Broadsword", "Stone Disc", "Red Bracer", "Crude Spear",
  "Whirl Of Elusive Feathers", "Clasp Of Eternal Anguish",
  "Axe Of The Third Plane", "Iron Dha", "Green Psi-Blade", "Stone Hammer",
  "Rock Hammer", "Unicorn Horn", "Flametongue Called 'Firebrand'",
  "Dancing Dagger", "Side Of Venison", "Air Gun", "Yellow Psi-Blade",
  "Devilish Talisman", "Dagger Of Dark Rites", "Assassin's Armband",
  "Blood Red Robe", "Faerie Script", "Coarse Leather Boots", "Staff Of Prophecy",
  "Signet Of The Oblivious Defender",
}

local M = { names = {}, keywords = {
  ["amulet with a small silver sword inscribed on it"] = "amulet silver sword inscribed",
  ["dress of silk and velvet rags"] = "dress rags silk velvet red black",
  ["decaying vest made from cracked leather"] = "vest cracked leather",
  ["black etched tablet"] = "tablet scroll black",
  ["iron web shield"] = "iron web shield",
  ["axe of the third plane"] = "axe heavy third",
  ["massive slate-grey sledgehammer"] = "hammer sledge grey",
  ['whip, "death-tamer"'] = "whip death-tamer tamer lordgear",
} }

for _, name in ipairs(names) do M.names[name:lower()] = true end

function M.keyword(name)
  name = tostring(name or ""):lower()
  if M.keywords[name] then return M.keywords[name] end
  local item = " " .. name .. " "
  for _, word in ipairs({ " of ", " the ", " with ", " a ", " on ", " it ", " small ",
      " called ", " pair ", " portal " }) do item = item:gsub(word, " ") end
  item = item:gsub(" heavy ", " "):gsub("broadsword", "broad sword")
    :gsub("shard%-embedded", "shard"):gsub("devilish", "devil")
    :gsub("seething", "blaze"):gsub("blueish", "bluish")
    :gsub("eternal anguish", "anguish"):gsub("ram's head staff", "staff ram")
    :gsub("%'s", ""):gsub("'", "")
  return item:match("^%s*(.-)%s*$")
end

return M
