local profile = require('profile')
VAGO_PROFILE = profile
local root = assert(profile.package_root, 'profile.package_root is required'):gsub([[\]], '/')
package.path = root .. '/?.lua;' .. root .. '/?/init.lua;' .. package.path
return require('vago.bootstrap').start(profile, root)
