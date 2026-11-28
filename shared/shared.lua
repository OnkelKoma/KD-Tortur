--[[
    Shared helpers. The server builds every scene "payload" from the config, so a client
    can only ask for steps that exist. The officer's client uses the same builder to know
    how long each step lasts.

    payload = { dict, anim, loop, officer, tool, fx, chain }
      officer = the officer's ped takes part (the victim and chair always do)
      chain   = payload that starts when this one finishes
]]

Shared = {}

local toolsById = {}
for _, tool in ipairs(Config.Tools) do
    toolsById[tool.id] = tool
    for _, move in ipairs(tool.moves or {}) do
        move.dict = move.dict or tool.idle.dict
    end
end

function Shared.tool(id)
    return toolsById[id]
end

-- trolley props a tool picks up (only these are animated while the tool is in use)
local NONE = {}
function Shared.props(toolId)
    local tool = toolId and toolsById[toolId]
    return tool and tool.props or NONE
end

function Shared.move(tool, id)
    if not tool then return end
    for _, move in ipairs(tool.moves or {}) do
        if move.id == id then return move end
    end
end

-- During a flatline only tools marked `flatline` may be used. Some tools only work then.
function Shared.allowed(tool, flat)
    if not tool then return false end
    if flat then return tool.flatline == true end
    return tool.requiresFlatline ~= true
end

local function clip(dict, anim, loop, officer, tool, fx)
    return { dict = dict, anim = anim, loop = loop == true, officer = officer == true, tool = tool, fx = fx }
end

function Shared.base()
    return clip(Config.Idle.dict, Config.Idle.anim, true, false, nil)
end

function Shared.flatLoop()
    local f = Config.Vitals.Flatline
    return clip(f.dict, f.loop, true, false, nil)
end

function Shared.flatline()
    local f = Config.Vitals.Flatline
    local p = clip(f.dict, f.intro, false, false, nil)
    p.chain = Shared.flatLoop()
    return p
end

-- step: 'select' | 'exit' | 'move'   phase (hold moves): 'intro' | 'outro'
function Shared.payload(toolId, step, moveId, phase, flat)
    local tool = toolsById[toolId]
    if not tool then return end
    local idle = clip(tool.idle.dict, tool.idle.anim, true, true, tool.id)

    if step == 'select' then
        local p = clip(tool.select.dict, tool.select.anim, false, true, tool.id)
        p.chain = idle
        return p
    end

    if step == 'exit' then
        local after = flat and Shared.flatLoop() or Shared.base()
        if not tool.exit then return after end
        local p = clip(tool.exit.dict, tool.exit.anim, false, true, tool.id)
        p.chain = after
        return p
    end

    if step == 'move' then
        local move = Shared.move(tool, moveId)
        if not move then return end
        if move.hold then
            local h = move.hold
            if phase == 'intro' then
                local loop = clip(move.dict, h.loop, true, true, tool.id, move.loopFx)
                if not h.intro then return loop end
                local p = clip(move.dict, h.intro, false, true, tool.id)
                p.chain = loop
                return p
            elseif phase == 'outro' then
                -- some sequences end in another pose than the tool's idle (waterboard: 'ready')
                local rest = h.after and clip(move.dict, h.after, true, true, tool.id) or idle
                if not h.outro then return rest end
                local p = clip(move.dict, h.outro, false, true, tool.id, move.outroFx)
                p.chain = rest
                return p
            end
            return
        end
        local p = clip(move.dict, move.anim, false, true, tool.id, move.fx)
        p.chain = idle
        return p
    end
end

-- The looping payload a payload ends up in (for players who stream in mid-scene)
function Shared.settled(p)
    local guard = 0
    while p and not p.loop and p.chain and guard < 8 do
        p = p.chain
        guard = guard + 1
    end
    return p
end

-- Every anim dict the resource uses (preloaded when a session starts)
function Shared.dicts()
    local seen, list = {}, {}
    local function add(d)
        if d and not seen[d] then seen[d] = true; list[#list + 1] = d end
    end
    add(Config.Idle.dict)
    add(Config.Trolley.Dict)
    add(Config.Vitals.Flatline.dict)
    for _, tool in ipairs(Config.Tools) do
        add(tool.select.dict)
        add(tool.idle.dict)
        if tool.exit then add(tool.exit.dict) end
        for _, move in ipairs(tool.moves or {}) do add(move.dict) end
    end
    return list
end

function Shared.jobOk(jobs, name, grade)
    if type(jobs) ~= 'table' or next(jobs) == nil then return true end
    local min = jobs[name]
    return min ~= nil and (grade or 0) >= min
end
