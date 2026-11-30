local M = {}

local memory_metrics = {
    {
        name = "Heap Space",
        description = "Retained memory size",
        sample = "inuse_space",
        unit = "Memory",
    },
    {
        name = "Heap Objects",
        description = "Live allocated objects",
        sample = "inuse_objects",
        unit = "Objects",
    },
    {
        name = "Alloc Space",
        description = "Total allocated memory",
        sample = "alloc_space",
        unit = "Memory",
    },
    {
        name = "Alloc Objects",
        description = "Total allocation count",
        sample = "alloc_objects",
        unit = "Objects",
    },
}

local function get_metrics(kind)
    if kind.flag == "memprofile" then
        return memory_metrics
    end

    if kind.flag == "mutexprofile"
        or kind.flag == "blockprofile"
    then
        local name = kind.flag == "mutexprofile"
            and "Mutex"
            or "Block"

        return {
            {
                name = name .. " Delay",
                description = "Total synchronization delay",
                sample = "delay",
                unit = "Delay",
            },
            {
                name = name .. " Contentions",
                description = "Number of contention events",
                sample = "contentions",
                unit = "Events",
            },
        }
    end

    return {}
end

function M.available(context)
    return #get_metrics(context.kind) > 1
end

function M.select(context, callback)
    local metrics = get_metrics(context.kind)

    if #metrics == 0 then
        vim.notify(
            "No alternative metrics for this profile",
            vim.log.levels.INFO,
            {
                title = "Go Profiling",
            }
        )

        return
    end

    local items = {}

    for i, metric in ipairs(metrics) do
        table.insert(items, {
            idx = i,

            text = metric.name
                .. " "
                .. metric.sample
                .. " "
                .. metric.description,

            metric = metric,

            active = metric.sample
                == context.kind.sample,
        })
    end

    require("core.ui").picker({
        title = "Select Profile Metric",

        items = items,

        layout = {
            preset = "select",
        },

        format = function(item)
            return {
                {
                    item.active and "●  " or "○  ",
                    item.active
                        and "DiagnosticOk"
                        or "Comment",
                },
                {
                    string.format(
                        "%-22s",
                        item.metric.name
                    ),
                    "Title",
                },
                {
                    item.metric.description,
                    "Comment",
                },
            }
        end,

        confirm = function(picker, item)
            picker:close()

            if not item or item.active then
                return
            end

            local updated = vim.deepcopy(context)

            updated.kind = vim.tbl_extend(
                "force",
                updated.kind,
                item.metric
            )

            callback(updated)
        end,
    })
end

return M
