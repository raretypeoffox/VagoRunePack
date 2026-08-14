-- Make the package self-contained when it is loaded from a parent directory
-- with require("VagoRunePack"). Lua does not automatically add the directory
-- of a required init.lua to package.path.
local source = debug.getinfo(1, "S").source
local package_root

if source:sub(1, 1) == "@" then
  local source_path = source:sub(2)
  package_root = source_path:match("^(.*)[/\\][^/\\]+$") or "."
end

if package_root then
  package.path = package_root .. "/?.lua;" .. package_root .. "/?/init.lua;" .. package.path
end

return require("vago.bootstrap").start(rawget(_G, "VAGO_PROFILE"), package_root)
