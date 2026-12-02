local Parser = {}
Parser.__index = Parser

function Parser.new()
	return setmetatable({
		metadata = {},
		results = {},
		messages = {},
		repetitions = {},
	}, Parser)
end

function Parser:parse(line)
	local key, value = line:match(
		"^(%w+):%s*(.+)$"
	)

	if key and (
			key == "goos"
			or key == "goarch"
			or key == "pkg"
			or key == "cpu"
		) then
		self.metadata[key] = value
		return "metadata"
	end

	local name, iterations, metrics = line:match(
		"^(Benchmark%S+)%s+(%d+)%s+(.+)$"
	)

	if name then
		local result = {
			id = #self.results + 1,
			name = name,
			iterations = tonumber(iterations),
			metrics = {},
		}

		for number, unit in metrics:gmatch(
			"(%S+)%s+(%S+)"
		) do
			local parsed = tonumber(number)

			if parsed then
				result.metrics[unit] = parsed
			end
		end

		if next(result.metrics) then
			local benchmark, cpu = name:match(
				"^(.-)%-(%d+)$"
			)

			result.benchmark = benchmark or name
			result.cpu = tonumber(cpu) or 1

			self.repetitions[name] =
				(self.repetitions[name] or 0) + 1

			result.repetition = self.repetitions[name]

			self.results[#self.results + 1] = result

			return "result", result
		end
	end

	if line ~= "" then
		self.messages[#self.messages + 1] = line
	end

	return "message"
end

return Parser
