-- Builds Config.Text from the chosen locale (English fills anything missing) and names the tools.

local base = Locales.en or {}
local chosen = Locales[Config.Locale] or base

Config.Text = setmetatable({}, {
    __index = function(_, key)
        local v = chosen[key]
        if v == nil then v = base[key] end
        return v or key
    end,
})

local T = Config.Text
for _, tool in ipairs(Config.Tools) do
    tool.label = tool.label or T['tool_' .. tool.id]
    for _, move in ipairs(tool.moves or {}) do
        move.label = move.label or T[('move_%s_%s'):format(tool.id, move.id)]
    end
end
