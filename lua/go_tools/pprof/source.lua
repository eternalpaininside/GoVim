local M = {}

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Pprof Source",
	})
end

local function parse(output)
	local routines = {}
	local current = nil

	for _, line in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local name, file = line:match(
			"^ROUTINE%s+========================%s+"
			.. "(.-)%s+in%s+(.+)$"
		)

		if name then
			current = {
				name = name,
				file = vim.trim(file),
				rows = {},
			}

			table.insert(routines, current)
		elseif current then
			local flat, cumulative, number, source =
				line:match(
					"^%s*(%S+)%s+"
					.. "(%S+)%s+"
					.. "(%d+): ?(.*)$"
				)

			if number then
				table.insert(current.rows, {
					flat = flat,
					cumulative = cumulative,
					number = tonumber(number),
					source = source,
				})
			else
				local self, total = line:match(
					"^%s*(%S+)%s+(%S+)%s+of"
				)

				if self then
					current.flat = self
					current.cumulative = total
				end
			end
		end
	end

	return routines
end

local units = {
	ns = 1e-9,
	us = 1e-6,
	["µs"] = 1e-6,
	["μs"] = 1e-6,
	ms = 1e-3,
	s = 1,
	min = 60,
	hrs = 3600,

	B = 1,
	kB = 1024,
	KB = 1024,
	MB = 1024 ^ 2,
	GB = 1024 ^ 3,
	TB = 1024 ^ 4,

	k = 1e3,
	M = 1e6,
	G = 1e9,
	T = 1e12,
}

local function parse_value(value)
	if not value or value == "." then
		return 0
	end

	local number, unit = value:match(
		"^([%d%.]+)(.*)$"
	)

	number = tonumber(number)

	if not number then
		return 0
	end

	if unit == "" then
		return number
	end

	if not units[unit] then
		return 0
	end

	return number * units[unit]
end

local function jump_to_source(location, context)
	local file = location.file

	if vim.fn.filereadable(file) ~= 1 then
		file = vim.fs.joinpath(
			context.cwd,
			file
		)
	end

	if vim.fn.filereadable(file) ~= 1 then
		notify(
			"Source file not found:\n" .. file,
			vim.log.levels.ERROR
		)

		return
	end

	local target = nil

	for _, winid in ipairs(
		vim.api.nvim_tabpage_list_wins(0)
	) do
		local config =
			vim.api.nvim_win_get_config(winid)

		local buf =
			vim.api.nvim_win_get_buf(winid)

		if config.relative == ""
			and vim.bo[buf].buftype == ""
			and vim.bo[buf].filetype == "go"
		then
			target = winid
			break
		end
	end

	if not target then
		notify(
			"Editor window not found",
			vim.log.levels.WARN
		)

		return
	end

	vim.api.nvim_set_current_win(target)

	vim.cmd.edit(vim.fn.fnameescape(file))

	local count = vim.api.nvim_buf_line_count(0)

	vim.api.nvim_win_set_cursor(target, {
		math.min(location.number, count),
		0,
	})

	vim.cmd("normal! zz")
	return target
end

function M.load(context, item, callback)
    local name = item.name:gsub(
        "%s+%(inline%)$", ""
    )

    local pattern = name:gsub(
        "([\\%.%+%*%?%(%)%|%[%]%{%}%^%$])",
        "\\%1"
    )

    local args = {
        "go",
        "tool",
        "pprof",
        "-list=^" .. pattern .. "$",
        "-sample_index=" .. context.kind.sample,
        context.binary,
        context.profile,
    }

    return vim.system(args, {
        cwd = context.cwd,
        text = true,
    }, function(result)
        vim.schedule(function()
            if result.code ~= 0 then
                callback(nil, result.stderr)
                return
            end

            local output = result.stdout or ""

            callback({
                item = item,
                routines = parse(output),
                output = output,
            })
        end)
    end)
end

M.parse_value = parse_value
M.jump = jump_to_source

return M
