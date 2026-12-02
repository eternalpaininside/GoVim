local screen = require("core.ui_v2.screen")
local renderer = require("core.ui_v2.renderer")

local M = {}

M.open = screen.open
M.register = renderer.register

function M.application(options)
	return require(
		"core.ui_v2.application"
	).open(options)
end

function M.settings(options)
	return require(
		"core.ui_v2.settings"
	).open(options)
end

function M.split(options)
	return require(
		"core.ui_v2.layout.split"
	).open(options)
end

return M
