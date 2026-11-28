Target = {}

local T = Config.Text
local D = Config.Distance.Interact

local function stationOf(entity)
    return Stations.own[entity]
end

local function officerHere(id)
    local o = Session.officer
    return o and o.station == id
end

local function free(id)
    local live = Stations.live[id]
    return live and not live.session and not Session.officer and not Session.victim
end

local function chairOptions(id)
    return {
        {
            name = 'kd_tortur_seat', icon = 'fa-solid fa-chair', label = T.Seat, distance = D,
            canInteract = function() return free(id) end,
            onSelect = function() CreateThread(function() Session.seat(id) end) end,
        },
        {
            name = 'kd_tortur_tools', icon = 'fa-solid fa-toolbox', label = T.Tools, distance = D,
            canInteract = function() return officerHere(id) and not Session.officer.tool and not Session.officer.busy end,
            onSelect = function() Session.toolMenu() end,
        },
        {
            name = 'kd_tortur_release', icon = 'fa-solid fa-person-walking', label = T.Release, distance = D,
            canInteract = function() return officerHere(id) and not Session.officer.tool and not Session.officer.busy end,
            onSelect = function() CreateThread(Session.release) end,
        },
    }
end

local function trolleyOptions(id)
    local options = {}
    for _, tool in ipairs(Config.Tools) do
        options[#options + 1] = {
            name = 'kd_tortur_take_' .. tool.id, icon = tool.icon, label = T.Take:format(tool.label), distance = D + 0.5,
            canInteract = function()
                local o = Session.officer
                return o and o.station == id and not o.tool and not o.busy and Shared.allowed(tool, o.sess.flat)
            end,
            onSelect = function() CreateThread(function() Session.selectTool(tool) end) end,
        }
    end
    return options
end

function Target.station(live)
    if live.chair then
        if live.worldChair then
            -- map chairs already have the model options below
        else
            exports.ox_target:addLocalEntity(live.chair, chairOptions(live.id))
        end
    end
    local trolley = live.bench.trolley
    if trolley then
        exports.ox_target:addLocalEntity(trolley, trolleyOptions(live.id))
    end
end

function Target.removeStation(live)
    if live.chair and not live.worldChair and DoesEntityExist(live.chair) then
        exports.ox_target:removeLocalEntity(live.chair)
    end
    if live.bench.trolley and DoesEntityExist(live.bench.trolley) then
        exports.ox_target:removeLocalEntity(live.bench.trolley)
    end
end

-- chairs that are part of the map (MLOs etc.)
local function worldStationFor(entity)
    local id = stationOf(entity)
    if id then return { id = id } end
    local pos = GetEntityCoords(entity)
    return lib.callback.await('kd_tortur:world', false, { x = pos.x, y = pos.y, z = pos.z }, GetEntityHeading(entity))
end

local function worldId(entity)
    local id = stationOf(entity)
    local st = id and Stations.list[id]
    return st and st.world and id or nil
end

local function officerFree(id)
    local o = Session.officer
    return o and o.station == id and not o.tool and not o.busy
end

CreateThread(function()
    if not Config.WorldChairs.Enabled then return end
    exports.ox_target:addModel(Config.WorldChairs.Models, {
        {
            name = 'kd_tortur_world_seat', icon = 'fa-solid fa-chair', label = T.Seat, distance = D,
            canInteract = function(entity)
                local own = stationOf(entity)
                local st = own and Stations.list[own]
                if st and not st.world then return false end -- placed chairs have their own options
                if own then return free(own) end
                return not Session.officer and not Session.victim
            end,
            onSelect = function(data)
                CreateThread(function()
                    if not Session.findVictim({ coords = GetEntityCoords(data.entity) }) then
                        return Util.notify(Config.Text.NoTarget, 'error')
                    end
                    local res = worldStationFor(data.entity)
                    if not res or not res.id then return Session.error(res and res.err or 'denied') end
                    local id = res.id
                    local st = Stations.list[id]
                    local deadline = GetGameTimer() + 3000
                    while not st and GetGameTimer() < deadline do Wait(50); st = Stations.list[id] end
                    if st then
                        Stations.ensure(id)
                        Session.seat(id)
                    end
                end)
            end,
        },
        {
            name = 'kd_tortur_world_tools', icon = 'fa-solid fa-toolbox', label = T.Tools, distance = D,
            canInteract = function(entity)
                local id = worldId(entity)
                return id ~= nil and officerFree(id)
            end,
            onSelect = function() Session.toolMenu() end,
        },
        {
            name = 'kd_tortur_world_release', icon = 'fa-solid fa-person-walking', label = T.Release, distance = D,
            canInteract = function(entity)
                local id = worldId(entity)
                return id ~= nil and officerFree(id)
            end,
            onSelect = function() CreateThread(Session.release) end,
        },
    })
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if Config.WorldChairs.Enabled then
        exports.ox_target:removeModel(Config.WorldChairs.Models, { 'kd_tortur_world_seat', 'kd_tortur_world_tools', 'kd_tortur_world_release' })
    end
end)
