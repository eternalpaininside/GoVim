local Hierarchy = {}
Hierarchy.__index = Hierarchy

function Hierarchy:reset(root)
    self.root = root
    self.current = root
    self.stack = {}
end

function Hierarchy:children()
    return self.provider:children(self.current)
end

function Hierarchy:depth()
    return #self.stack
end

function Hierarchy:can_back()
    return #self.stack > 0
end

function Hierarchy:can_enter(node)
    if node == nil then
        return false
    end

    local resolver = self.provider.definition.can_enter

    if resolver then
        return resolver(node)
    end

    return #self.provider:children(node) > 0
end

function Hierarchy:enter(node, position)
    if not self:can_enter(node) then
        return false
    end

    self.stack[#self.stack + 1] = {
        node = self.current,
        position = position,
    }

    self.current = node

    return true
end

function Hierarchy:back()
    local frame = table.remove(self.stack)

    if not frame then
        return false
    end

    self.current = frame.node

    return true, frame.position
end

function Hierarchy:path()
    local result = {}

    for _, frame in ipairs(self.stack) do
        result[#result + 1] = frame.node
    end

    if self.current ~= nil then
        result[#result + 1] = self.current
    end

    return result
end

function Hierarchy:breadcrumb(formatter)
    formatter = formatter or function(node)
        if type(node) == "table" then
            return tostring(
                node.name
                or self.provider:identity(node)
                or "Unknown"
            )
        end

        return tostring(node)
    end

    local parts = {}

    for _, node in ipairs(self:path()) do
        parts[#parts + 1] = formatter(node)
    end

    return table.concat(parts, " / ")
end

function Hierarchy:replace(root)
    local identities = {}

    for _, node in ipairs(self:path()) do
        identities[#identities + 1] = {
            id = self.provider:identity(node),
        }
    end

    self:reset(root)

    for index = 2, #identities do
        local identity = identities[index].id

        if identity == nil then
            break
        end

        local found

        for _, child in ipairs(self:children()) do
            if self.provider:identity(child) == identity then
                found = child
                break
            end
        end

        if not found or not self:enter(found) then
            break
        end
    end
end

local M = {}

function M.new(provider, root)
    return setmetatable({
        provider = provider,
        root = root,
        current = root,
        stack = {},
    }, Hierarchy)
end

return M
