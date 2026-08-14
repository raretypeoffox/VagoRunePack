local M = { listeners = {}, next_id = 0 }

local function report(message)
  if rune and rune.echo then rune.echo("[Vago events] " .. message) end
end

function M.on(name, callback, opts)
  assert(type(name) == "string" and name ~= "", "event name is required")
  assert(type(callback) == "function", "event callback must be a function")
  opts = opts or {}
  M.next_id = M.next_id + 1
  local listener = { id = M.next_id, callback = callback, priority = tonumber(opts.priority) or 50,
    once = opts.once == true, label = opts.name or (name .. ":" .. M.next_id) }
  local bucket = M.listeners[name] or {}
  bucket[#bucket + 1] = listener
  table.sort(bucket, function(a, b)
    if a.priority == b.priority then return a.id < b.id end
    return a.priority < b.priority
  end)
  M.listeners[name] = bucket
  return listener.id
end

function M.off(name, id)
  local bucket = M.listeners[name]
  if not bucket then return false end
  for index, listener in ipairs(bucket) do
    if listener.id == id or listener.label == id then table.remove(bucket, index); return true end
  end
  return false
end


function M.emit(name, ...)
  local bucket = M.listeners[name]
  if not bucket then return end
  local remove = {}
  for _, listener in ipairs(bucket) do
    local ok, err = pcall(listener.callback, ...)
    if not ok then report(listener.label .. ": " .. tostring(err)) end
    if listener.once then remove[listener.id] = true end
  end
  if next(remove) then
    local kept = {}
    for _, listener in ipairs(bucket) do if not remove[listener.id] then kept[#kept + 1] = listener end end
    M.listeners[name] = kept
  end
end

function M.clear(name) if name then M.listeners[name] = nil else M.listeners = {} end end

return M
