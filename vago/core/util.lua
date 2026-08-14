local M = {}

function M.trim(value)
  if value == nil then return "" end
  return tostring(value):gsub("^%s+", ""):gsub("%s+$", "")
end

function M.lower(value) return M.trim(value):lower() end

function M.name(value)
  local text = M.trim(value):gsub("|%a+|", "")
  if text == "" then return "" end
  return text:sub(1, 1):upper() .. text:sub(2):lower()
end

function M.number(value, fallback)
  if type(value) == "string" then value = value:gsub(",", "") end
  local result = tonumber(value)
  if result == nil then return fallback end
  return result
end

function M.boolean(value, fallback)
  if type(value) == "boolean" then return value end
  if type(value) == "number" then return value ~= 0 end
  local text = M.lower(value)
  if text == "true" or text == "yes" or text == "on" or text == "1" then return true end
  if text == "false" or text == "no" or text == "off" or text == "0" then return false end
  return fallback
end

function M.percent(current, maximum)
  current, maximum = M.number(current, 0), M.number(maximum, 0)
  if maximum <= 0 then return 0 end
  return current / maximum
end

function M.copy(value, seen)
  if type(value) ~= "table" then return value end
  seen = seen or {}
  if seen[value] then return seen[value] end
  local result = {}
  seen[value] = result
  for key, item in pairs(value) do result[M.copy(key, seen)] = M.copy(item, seen) end
  return result
end

function M.is_array(value)
  if type(value) ~= "table" then return false end
  if next(value) == nil then return false end
  local count, maximum = 0, 0
  for key in pairs(value) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
    count, maximum = count + 1, math.max(maximum, key)
  end
  return count == maximum
end

function M.merge(base, overlay)
  if M.is_array(overlay) then return M.copy(overlay) end
  local result = M.copy(base or {})
  for key, value in pairs(overlay or {}) do
    if type(value) == "table" and type(result[key]) == "table" then
      result[key] = M.merge(result[key], value)
    else
      result[key] = M.copy(value)
    end
  end
  return result
end

function M.keys(value)
  local result = {}
  for key in pairs(value or {}) do result[#result + 1] = key end
  table.sort(result, function(a, b) return tostring(a) < tostring(b) end)
  return result
end

function M.contains(list, value)
  for _, item in ipairs(list or {}) do if item == value then return true end end
  return false
end

function M.starts_with(text, prefix) return tostring(text or ""):sub(1, #prefix) == prefix end

function M.split_words(text)
  local result = {}
  for word in M.trim(text):gmatch("%S+") do result[#result + 1] = word end
  return result
end

function M.command_arg(command, argument)
  argument = M.trim(argument)
  if argument == "" then return command end
  return command .. " " .. argument
end

return M
