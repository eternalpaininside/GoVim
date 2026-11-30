
local M = {}

local history = require("coverage.history")

local function compare_stats(old, new)
    local result = {
        old = old,
        new = new,

        delta = nil,
        statements_delta = nil,
        covered_delta = nil,
        uncovered_delta = nil,
    }

    if old and new then
        result.statements_delta =
            new.statements - old.statements

        result.covered_delta =
            new.covered - old.covered

        result.uncovered_delta =
            new.uncovered - old.uncovered

        if old.statements > 0
            and new.statements > 0 then

            result.delta =
                new.percent - old.percent
        end
    end

    return result
end

local function get_status(old, new, stats)
    if not old then
        return "added"
    end

    if not new then
        return "removed"
    end

    if stats.delta == nil then
        return "unavailable"
    end

    if stats.delta > 0.000001 then
        return "improved"
    elseif stats.delta < -0.000001 then
        return "regressed"
    end

    if stats.statements_delta ~= 0
        or stats.covered_delta ~= 0
        or stats.uncovered_delta ~= 0 then

        return "changed"
    end

    return "unchanged"
end

local function get_children(node)
    if not node then
        return {}
    end

    if node.kind == "project" then
        return node.packages or {}

    elseif node.kind == "package" then
        return node.files or {}

    elseif node.kind == "file" then
        return node.functions or {}
    end

    return {}
end

local function get_key(node)
    if node.kind == "package" then
        return node.path or node.name

    elseif node.kind == "file" then
        return node.profile_path or node.name
    end

    return node.kind .. ":" .. node.name
end

local function index_children(node)
    local indexed = {}

    for _, child in ipairs(get_children(node)) do
        local key = get_key(child)

        if not indexed[key] then
            indexed[key] = {}
        end

        table.insert(indexed[key], child)
    end

    return indexed
end

local function can_compare_functions(node)
    if not node or node.kind ~= "file" then
        return true
    end

    return not node.stale
        and not node.error
end

local function compare_node(old, new)
    local source = new or old

    local stats = compare_stats(
        old and old.stats,
        new and new.stats
    )

    local node = {
        name = source.name,
        kind = source.kind,

        key = get_key(source),

        old = old,
        new = new,

        stats = stats,

        status = get_status(
            old,
            new,
            stats
        ),

        children = {},
    }

    if not can_compare_functions(old)
        or not can_compare_functions(new) then

        node.children_unavailable = true

        return node
    end

    local old_children = index_children(old)
    local new_children = index_children(new)

    local keys = {}

    for key in pairs(old_children) do
        keys[key] = true
    end

    for key in pairs(new_children) do
        keys[key] = true
    end

    for key in pairs(keys) do
        local old_items =
            old_children[key] or {}

        local new_items =
            new_children[key] or {}

        local count = math.max(
            #old_items,
            #new_items
        )

        for i = 1, count do
            local child = compare_node(
                old_items[i],
                new_items[i]
            )

            child.ambiguous =
                #old_items > 1
                or #new_items > 1

            table.insert(
                node.children,
                child
            )
        end
    end

    table.sort(node.children, function(a, b)
        if a.name == b.name then
            return a.key < b.key
        end

        return a.name < b.name
    end)

    return node
end

local function new_counts()
    return {
        improved = 0,
        regressed = 0,
        unchanged = 0,
        changed = 0,
        added = 0,
        removed = 0,
        unavailable = 0,
    }
end

local function collect_counts(node, counts)
    local kind = node.kind

    if counts[kind] then
        local target = counts[kind]

        target[node.status] =
            target[node.status] + 1
    end

    for _, child in ipairs(node.children) do
        collect_counts(child, counts)
    end
end

function M.compatible(baseline, candidate)
    if not baseline or not candidate then
        return false, "Missing coverage snapshot"
    end

    if baseline.id == candidate.id then
        return false, "Select different snapshots"
    end

    if baseline.root ~= candidate.root then
        return false, "Different projects"
    end

    if baseline.module ~= candidate.module then
        return false, "Different Go modules"
    end

    if baseline.scope ~= candidate.scope then
        return false, "Different coverage scopes"
    end

    if baseline.scope == "package"
        and baseline.cwd ~= candidate.cwd then

        return false, "Different Go packages"
    end

    return true
end

function M.build(baseline, candidate)
    local compatible, reason = M.compatible(
        baseline,
        candidate
    )

    if not compatible then
        return nil, reason
    end

    local old, old_error =
        history.load_statistics(baseline)

    if not old then
        return nil, old_error
    end

    local new, new_error =
        history.load_statistics(candidate)

    if not new then
        return nil, new_error
    end

    local root = compare_node(old, new)

    local counts = {
        package = new_counts(),
        file = new_counts(),
        ["function"] = new_counts(),
        method = new_counts(),
    }

    collect_counts(root, counts)

    return {
        name = new.name,

        root = candidate.root,
        scope = candidate.scope,

        baseline = baseline,
        candidate = candidate,

        tree = root,
        stats = root.stats,

        counts = counts,
    }
end

function M.swap(comparison)
    return M.build(
        comparison.candidate,
        comparison.baseline
    )
end


-- Pure report projections shared by screen specifications.
local function report_get_value(stats, metric)
	if not stats then
		return nil
	end

	if metric == "percent"
		and stats.statements == 0 then
		return nil
	end

	return stats[metric]
end


local function report_get_delta(node, metric)
	local old = report_get_value(
		node.stats.old,
		metric
	)

	local new = report_get_value(
		node.stats.new,
		metric
	)

	if old == nil or new == nil then
		return nil
	end

	return new - old
end


local function report_metric_change(node, metric)
	local delta = report_get_delta(node, metric)

	if delta == nil then
		return nil
	end

	if metric == "uncovered" then
		return -delta
	end

	return delta
end


local function report_matches_filter(node, state)
	local filter = state.filter

	if filter == "all" then
		return true
	end

	if filter == "added"
		or filter == "removed" then
		return node.status == filter
	end

	if filter == "changed" then
		return node.status ~= "unchanged"
			and node.status ~= "unavailable"
	end

	if filter == "unchanged" then
		return node.status == "unchanged"
	end

	if filter == "unavailable" then
		return node.status == "unavailable"
			or node.children_unavailable
	end

	if node.ambiguous then
		return false
	end

	local delta = report_metric_change(
		node,
		state.metric
	)

	if delta == nil then
		return false
	end

	if state.metric == "statements" then
		return false
	end

	if filter == "improved" then
		return delta > 0.000001
	elseif filter == "regressed" then
		return delta < -0.000001
	end

	return false
end


local function report_get_entries(state)
	local entries = {}

	for _, node in ipairs(state.node.children) do
		if report_matches_filter(node, state) then
			table.insert(entries, node)
		end
	end

	table.sort(entries, function(a, b)
		local ad = report_metric_change(
			a, state.metric
		)

		local bd = report_metric_change(
			b, state.metric
		)

		local av = report_get_value(
			a.stats.new,
			state.metric
		)

		local bv = report_get_value(
			b.stats.new,
			state.metric
		)

		local x, y

		if state.sort == "improved" then
			x = ad or -math.huge
			y = bd or -math.huge
		elseif state.sort == "regressed" then
			x = ad and -ad or -math.huge
			y = bd and -bd or -math.huge
		elseif state.sort == "absolute" then
			x = ad and math.abs(ad)
				or -math.huge

			y = bd and math.abs(bd)
				or -math.huge
		elseif state.sort == "highest" then
			x = av or -math.huge
			y = bv or -math.huge
		elseif state.sort == "lowest" then
			x = av and -av or -math.huge
			y = bv and -bv or -math.huge
		end

		if x ~= nil and x ~= y then
			return x > y
		end

		if a.name ~= b.name then
			return a.name < b.name
		end

		return a.key < b.key
	end)

	return entries
end


M.value = report_get_value
M.delta = report_get_delta
M.metric_change = report_metric_change
M.matches_filter = report_matches_filter
M.select_entries = report_get_entries

function M.source_location(current, node, item)
	if not item then
		return
	end

	if not item.new then
		return nil, "Source is absent from candidate"
	end

	local source = item.new

	local file
	local profile_path

	if item.kind == "file" then
		file = source.path
		profile_path = source.profile_path
	elseif item.kind == "function"
		or item.kind == "method" then
		file = source.file

		local parent = node.new

		if parent
			and parent.kind == "file" then
			profile_path = parent.profile_path
		end
	else
		return
	end

	if not file
		or vim.fn.filereadable(file) ~= 1 then
		return nil, "Source unavailable"
	end

	if item.kind == "function"
		or item.kind == "method" then
		local entry = current.candidate

		local result = {
			root = entry.root,
			module = entry.module,
			hashes = entry.hashes,
		}

		if item.ambiguous
			or source.stale
			or source.error
			or not profile_path
			or not history.is_fresh(
				result,
				profile_path
			) then
			return nil, "Coverage positions are outdated"
				.. " or ambiguous"
		end
	end

    return { path = file, row = source.row, col = source.col }
end


return M
