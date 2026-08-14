local util = require("vago.core.util")
local M = {}

local function inventory_location(location)
  location = util.lower(location)
  return location == "inv" or location == "inventory" or location == "char"
end

local function normalize(item, ordinal)
  if type(item) ~= "table" then return nil end
  local name = util.trim(item.name or item.item or item.description)
  if name == "" then return nil end
  local quantity = tonumber(item.count or item.quantity or item.qty) or 1
  quantity = math.max(1, math.floor(quantity))
  local id = item.id or item.itemid or item.item_id
  return {
    id = id ~= nil and tostring(id) or nil,
    name = name,
    quantity = quantity,
    attrib = item.attrib or item.attributes or "",
    ordinal = ordinal,
    raw = util.copy(item),
  }
end

local function rebuild(items)
  local by_id, counts = {}, {}
  for _, item in ipairs(items) do
    if item.id then by_id[item.id] = item end
    local key = util.lower(item.name)
    counts[key] = (counts[key] or 0) + item.quantity
  end
  Vago.state.inventory.items = items
  Vago.state.inventory.by_id = by_id
  Vago.state.inventory.counts = counts
  Vago.state.inventory.location = "inv"
  Vago.state.inventory.revision = (Vago.state.inventory.revision or 0) + 1
end

local function emit(kind, item)
  if Vago.events then
    Vago.events.emit("inventory." .. kind, Vago.state.inventory, item)
    Vago.events.emit("inventory.changed", Vago.state.inventory, kind, item)
  end
end

local function remove_one(data)
  local raw = type(data) == "table" and data.item or nil
  local id = type(raw) == "table" and (raw.id or raw.itemid or raw.item_id) or nil
  local name = type(raw) == "table" and util.lower(raw.name or raw.item or raw.description) or ""
  local quantity = type(raw) == "table" and tonumber(raw.count or raw.quantity or raw.qty) or 1
  quantity = math.max(1, math.floor(quantity or 1))
  local items, removed = {}, nil
  for _, current in ipairs(Vago.state.inventory.items or {}) do
    local matches = not removed and ((id ~= nil and current.id == tostring(id)) or
      (id == nil and name ~= "" and util.lower(current.name) == name))
    if matches then
      removed = current
      if current.quantity > quantity then
        local copy = util.copy(current)
        copy.quantity = current.quantity - quantity
        items[#items + 1] = copy
      end
    else
      items[#items + 1] = current
    end
  end
  if removed then rebuild(items) end
  return removed
end

local function is_thunderhead(item)
  return type(item) == "table" and util.lower(item.name) == "a thunderhead"
end

local function set_thunderhead(value)
  Vago.state.update("room", { thunderhead = value == true }, "room.thunderhead")
end

function M.handle_list(data)
  if type(data) ~= "table" then return end
  if inventory_location(data.location) then
    local items = {}
    for _, raw in ipairs(type(data.items) == "table" and data.items or {}) do
      local item = normalize(raw, #items + 1)
      if item then items[#items + 1] = item end
    end
    rebuild(items)
    emit("snapshot")
    return
  elseif util.lower(data.location) == "room" then
    local found = false
    for _, item in pairs(type(data.items) == "table" and data.items or {}) do
      if is_thunderhead(item) then found = true; break end
    end
    set_thunderhead(found)
  end
end

function M.handle_add(data)
  if type(data) ~= "table" then return end
  if inventory_location(data.location) then
    local item = normalize(data.item, #(Vago.state.inventory.items or {}) + 1)
    if not item then return end
    local items = util.copy(Vago.state.inventory.items or {})
    items[#items + 1] = item
    rebuild(items)
    emit("added", item)
  elseif util.lower(data.location) == "room" and is_thunderhead(data.item) then
    set_thunderhead(true)
  end
end

function M.handle_remove(data)
  if type(data) ~= "table" then return end
  if inventory_location(data.location) then
    local item = remove_one(data)
    if item then emit("removed", item) end
  elseif util.lower(data.location) == "room" and is_thunderhead(data.item) then
    set_thunderhead(false)
  end
end

return M
