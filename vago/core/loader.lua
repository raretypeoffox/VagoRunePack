local M = { root = nil }

function M.configure(root)
  assert(type(root) == 'string' and root ~= '', 'Vago package root is required')
  M.root = root:gsub([[\]], '/'):gsub('/$', '')
  return M
end

function M.require(module_name)
  assert(type(module_name) == 'string' and module_name:match('^vago%.[%w_%.]+$'), 'invalid Vago module name')
  if package.loaded[module_name] ~= nil then return package.loaded[module_name] end

  local path = M.root .. '/' .. module_name:gsub('%.', '/') .. '.lua'
  local chunk, load_error = loadfile(path)
  if not chunk then error('cannot load module ' .. module_name .. ' from ' .. path .. ': ' .. tostring(load_error), 2) end

  -- Match require's cycle protection and nil-return convention.
  package.loaded[module_name] = true
  local ok, result = pcall(chunk)
  if not ok then package.loaded[module_name] = nil; error(result, 2) end
  if result ~= nil then package.loaded[module_name] = result end
  return package.loaded[module_name]
end

return M
