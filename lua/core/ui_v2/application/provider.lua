local binding = require("core.ui_v2.application.binding")

local Provider = {}
Provider.__index = Provider

function Provider:cancel()
    self.generation = self.generation + 1

    local cancel = self.cancel_callback

    self.cancel_callback = nil
    self.loading = false

    if cancel then
        pcall(cancel)
    end
end

function Provider:request(context, callback, refresh)
    if self.closed then
        return
    end

    self:cancel()

    self.loading = true
    self.error = nil

    local generation = self.generation

    local handler = refresh
        and self.definition.refresh
        or self.definition.load

    local completed = false

    local function finish(data, err)
        if completed
            or self.closed
            or generation ~= self.generation then
            return
        end

        completed = true

        self.loading = false
        self.cancel_callback = nil

        if err ~= nil then
            self.error = tostring(err)
        else
            self.data = data
            self.loaded = true
            self.error = nil
        end

        if callback then
            callback(self.data, self.error)
        end
    end

    if self.definition.async then
        local function done(data, err)
            vim.schedule(function()
                finish(data, err)
            end)
        end

        local ok, cancel = pcall(
            handler,
            context,
            done
        )

        if not ok then
            finish(nil, cancel)
            return
        end

        if type(cancel) == "function"
            and not completed
            and generation == self.generation then
            self.cancel_callback = cancel
        end
    else
        local ok, data, err = pcall(
            handler,
            context
        )

        if not ok then
            finish(nil, data)
            return
        end

        finish(data, err)
    end
end

function Provider:load(context, callback)
    return self:request(context, callback, false)
end

function Provider:refresh(context, callback)
    return self:request(context, callback, true)
end

function Provider:children(node)
    if node == nil then
        return {}
    end

    local resolver = self.definition.children

    if type(resolver) == "function" then
        return resolver(node) or {}
    end

    if type(resolver) == "string" then
        return binding.get(node, resolver, {})
    end

    if type(resolver) == "table" then
        for _, path in ipairs(resolver) do
            local children = binding.get(node, path)

            if type(children) == "table" then
                return children
            end
        end
    end

    return {}
end

function Provider:identity(node)
    if node == nil then
        return nil
    end

    local resolver = self.definition.identity

    if type(resolver) == "function" then
        return resolver(node)
    end

    if type(resolver) == "string" then
        return binding.get(node, resolver)
    end

    if type(node) == "table" then
        return node.id or node.key
    end

    return node
end

function Provider:status()
    return {
        loading = self.loading,
        loaded = self.loaded,
        error = self.error,
    }
end

function Provider:close(context)
    if self.closed then
        return
    end

    self.closed = true

    self:cancel()

    if self.definition.dispose then
        pcall(self.definition.dispose, context)
    end
end

local M = {}

function M.new(definition)
    assert(
        type(definition) == "table"
            and type(definition.load) == "function",
        "Invalid data provider"
    )

    return setmetatable({
        definition = definition,

        data = nil,
        error = nil,

        loading = false,
        loaded = false,
        closed = false,

        generation = 0,
        cancel_callback = nil,
    }, Provider)
end

return M
