--[[
    Stations: placed chairs (from the database), test chairs and map chairs.
    Each client spawns the chair + trolley locally when it gets close.
]]

Stations = { list = {}, live = {}, own = {} } -- own[entity] = station id

local function toStation(st)
    st.coords = Util.vec(st.coords)
    st.heading = (st.heading or 0.0) + 0.0
    return st
end

local function spawnProp(model, pos, rot, collision)
    model = Util.model(model)
    if not model then return nil end
    local obj = CreateObjectNoOffset(model, pos.x, pos.y, pos.z, false, false, false)
    SetEntityRotation(obj, rot.x, rot.y, rot.z, 2, false)
    FreezeEntityPosition(obj, true)
    if not collision then SetEntityCollision(obj, false, false) end
    SetModelAsNoLongerNeeded(model)
    return obj
end

local function place(ent, r)
    if r then
        SetEntityCoordsNoOffset(ent, r.pos.x, r.pos.y, r.pos.z, false, false, false)
        SetEntityRotation(ent, r.rot.x, r.rot.y, r.rot.z, 2, false)
    end
    SetEntityVelocity(ent, 0.0, 0.0, 0.0)
    FreezeEntityPosition(ent, true)
end

local function benchKey(live, ent)
    for key, obj in pairs(live.bench) do
        if obj == ent then return key end
    end
end

-- A trolley tool that was in a synchronized scene can keep the scene's last pose no matter
-- what we set (the pliers stayed in the victim's hand after "put back"). So the animated copy
-- is hidden at once and swapped for a fresh, never-animated prop at its resting spot.
local function swapTool(live, key, old, r)
    SetEntityVisible(old, false, false)
    CreateThread(function()
        local prop = Config.Trolley.Props[key]
        local obj = prop and spawnProp(prop.model, r.pos, r.rot, prop.collision == true)
        -- a newer scene picked the old one up again, or the station is gone: keep the old one
        local stale = Stations.live[live.id] ~= live or live.bench[key] ~= old
            or (live.animated and live.animated[old]) or not DoesEntityExist(old)
        if stale or not obj then
            if obj then DeleteEntity(obj) end
            if DoesEntityExist(old) and live.bench[key] == old then SetEntityVisible(old, true, false) end
            return
        end
        live.bench[key] = obj
        live.rest[obj], live.rest[old] = r, nil
        Stations.own[obj], Stations.own[old] = live.id, nil
        DeleteEntity(old)
    end)
end

-- put an entity back where it rests on the station
function Stations.rest(live, ent)
    if not DoesEntityExist(ent) then return end
    local r = live.rest[ent]
    StopSynchronizedEntityAnim(ent, -1000.0, true)
    place(ent, r)
    local key = r and benchKey(live, ent)
    if key and key ~= 'trolley' then return swapTool(live, key, ent, r) end
    -- the chair (may be a map object, so it can't be swapped): apply the pose a few more frames
    CreateThread(function()
        for _ = 1, 4 do
            Wait(0)
            -- animated again by a newer scene, or the station is gone: leave it alone
            if not DoesEntityExist(ent) or (live.animated and live.animated[ent]) or Stations.live[live.id] ~= live then return end
            place(ent, r)
        end
    end)
end

local function findWorldChair(st)
    for _, model in ipairs(Config.WorldChairs.Models) do
        local obj = GetClosestObjectOfType(st.coords.x, st.coords.y, st.coords.z, 0.6, model, false, false, false)
        if obj ~= 0 then return obj end
    end
end

function Stations.spawn(st)
    if Stations.live[st.id] then return Stations.live[st.id] end
    local live = { id = st.id, st = st, bench = {}, rest = {}, animated = {}, loopFx = {}, token = 0, loading = true }
    Stations.live[st.id] = live

    local origin, h, poses = Layout.compute(st.coords, st.heading)
    live.origin, live.heading = origin, h

    if st.world then
        local obj = findWorldChair(st)
        if obj then
            live.chair, live.worldChair = obj, true
        end
    else
        live.chair = spawnProp(Config.Chair.model, st.coords, vec3(0.0, 0.0, st.heading), true)
    end
    if live.chair then
        live.rest[live.chair] = { pos = GetEntityCoords(live.chair), rot = GetEntityRotation(live.chair, 2) }
        Stations.own[live.chair] = st.id
    end

    if st.trolley then
        for key, pose in pairs(poses) do
            local prop = Config.Trolley.Props[key]
            local obj = prop and spawnProp(prop.model, pose.pos, pose.rot, prop.collision == true)
            if obj then
                live.bench[key] = obj
                live.rest[obj] = { pos = pose.pos, rot = pose.rot }
                Stations.own[obj] = st.id
            end
        end
    end

    -- the station could have been removed while we were loading
    if Stations.live[st.id] ~= live then
        Stations.cleanup(live)
        return nil
    end

    Target.station(live)
    live.loading = false

    local state = lib.callback.await('kd_tortur:state', false, st.id)
    if state and state.session and Stations.live[st.id] == live then
        live.session = state.session
        Scene.bind(live)
        if state.payload then Scene.play(live, state.payload) end
    end
    return live
end

function Stations.cleanup(live)
    Scene.reset(live)
    Scene.unbind(live)
    Scene.destroyCam(live)
    Target.removeStation(live)
    if live.chair then
        Stations.own[live.chair] = nil
        if not live.worldChair and DoesEntityExist(live.chair) then DeleteEntity(live.chair) end
    end
    for _, obj in pairs(live.bench) do
        Stations.own[obj] = nil
        if DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    live.bench = {}
end

function Stations.despawn(id)
    local live = Stations.live[id]
    if not live then return end
    Stations.live[id] = nil
    Stations.cleanup(live)
end

-- spawn right now if we're close (used by the test mode and late events)
function Stations.ensure(id, timeout)
    local st = Stations.list[id]
    if not st then return nil end
    local live = Stations.live[id] or Stations.spawn(st)
    local deadline = GetGameTimer() + (timeout or 5000)
    while live and live.loading and GetGameTimer() < deadline do Wait(50) end
    return live
end

-- the saved trolley layout changed: rebuild every spawned station that isn't in use
function Stations.relayout()
    for id, live in pairs(Stations.live) do
        if not live.session and not live.loading then Stations.despawn(id) end
    end
end

function Stations.set(st)
    st = toStation(st)
    local old = Stations.list[st.id]
    Stations.list[st.id] = st
    -- moved or trolley changed: respawn
    if old and Stations.live[st.id] and (#(old.coords - st.coords) > 0.01 or old.heading ~= st.heading or old.trolley ~= st.trolley) then
        Stations.despawn(st.id)
    end
end

function Stations.remove(id)
    Stations.despawn(id)
    Stations.list[id] = nil
end

function Stations.setAll(list)
    for id in pairs(Stations.live) do Stations.despawn(id) end
    Stations.list = {}
    for _, st in ipairs(list or {}) do
        st = toStation(st)
        Stations.list[st.id] = st
    end
end

function Stations.nearest(maxDist)
    local pos = GetEntityCoords(cache.ped)
    local best, bestDist = nil, maxDist or 5.0
    for id, st in pairs(Stations.list) do
        local d = #(pos - st.coords)
        if d < bestDist then best, bestDist = st, d end
    end
    return best, bestDist
end

-- streaming loop
CreateThread(function()
    while true do
        local pos = GetEntityCoords(cache.ped)
        -- snapshot: spawning yields and events can change the tables meanwhile
        local list = {}
        for id, st in pairs(Stations.list) do list[#list + 1] = st end
        for _, st in ipairs(list) do
            if Stations.list[st.id] == st then
                local d = #(pos - st.coords)
                local live = Stations.live[st.id]
                if not live and d < Config.Distance.Stream then
                    Stations.spawn(st)
                elseif live and not live.loading and d > Config.Distance.Stream + 15.0 then
                    Stations.despawn(st.id)
                end
            end
        end
        local lives = {}
        for _, live in pairs(Stations.live) do lives[#lives + 1] = live end
        for _, live in ipairs(lives) do
            if live.session and not live.loading and Stations.live[live.id] == live then Scene.bind(live) end
        end
        Wait(next(Stations.list) and 1000 or 3000)
    end
end)
