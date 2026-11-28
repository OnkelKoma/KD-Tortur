--[[
    In-game prop tuner (/torturprops, admins).

    Move the trolley and every tool on it at a real chair. The layout is saved on the server
    (relative to the chair) and used by every chair, so you only have to do it once.
]]

Tuner = { active = false }

local T = Config.Text
local ORDER = { 'trolley', 'battery', 'jerrycan', 'rag', 'l_clip', 'r_clip', 'pliers', 'syringe', 'wrench' }
local BLOCK = { 10, 11, 14, 15, 16, 17, 19, 24, 25, 27, 36, 37, 38, 44, 45, 99, 100, 140, 141, 142, 172, 173, 174, 175, 177, 199, 200, 257, 261, 262 }

local function propKeys()
    local list, seen = {}, {}
    for _, key in ipairs(ORDER) do
        if Config.Trolley.Props[key] then list[#list + 1] = key; seen[key] = true end
    end
    for key in pairs(Config.Trolley.Props) do
        if not seen[key] then list[#list + 1] = key end
    end
    return list
end

local function nearestLive()
    local pos = GetEntityCoords(cache.ped)
    local best, bestDist = nil, 8.0
    for _, live in pairs(Stations.live) do
        if live.bench.trolley and not live.loading then
            local d = #(pos - live.st.coords)
            if d < bestDist then best, bestDist = live, d end
        end
    end
    return best
end

local function pose(ent)
    return { pos = GetEntityCoords(ent), rot = GetEntityRotation(ent, 2) }
end

local function setPose(ent, p)
    SetEntityCoordsNoOffset(ent, p.pos.x, p.pos.y, p.pos.z, false, false, false)
    SetEntityRotation(ent, p.rot.x, p.rot.y, p.rot.z, 2, false)
end

local function camFlat()
    local h = math.rad(GetGameplayCamRot(2).z)
    return vec3(-math.sin(h), math.cos(h), 0.0), vec3(math.cos(h), math.sin(h), 0.0)
end

-- move one prop (the trolley takes the rest along). Returns false when cancelled.
local function edit(live, key)
    local ent = live.bench[key]
    if not ent or not DoesEntityExist(ent) then return false end

    local start = {}
    for k, e in pairs(live.bench) do start[k] = pose(e) end

    lib.showTextUI(T.PropsHelp, { position = 'left-center', icon = 'fa-solid fa-up-down-left-right' })
    local done = false
    while Tuner.active do
        Wait(0)
        for i = 1, #BLOCK do DisableControlAction(0, BLOCK[i], true) end

        local fine = IsDisabledControlPressed(0, 21) or IsControlPressed(0, 21)
        local step = fine and 0.001 or 0.006
        local rstep = fine and 1.0 or 5.0
        local fwd, right = camFlat()
        local move = vec3(0.0, 0.0, 0.0)
        if IsDisabledControlPressed(0, 172) then move = move + fwd * step end
        if IsDisabledControlPressed(0, 173) then move = move - fwd * step end
        if IsDisabledControlPressed(0, 175) then move = move + right * step end
        if IsDisabledControlPressed(0, 174) then move = move - right * step end
        if IsDisabledControlPressed(0, 10) then move = move + vec3(0.0, 0.0, step) end
        if IsDisabledControlPressed(0, 11) then move = move - vec3(0.0, 0.0, step) end

        local dr = 0.0
        if IsDisabledControlJustPressed(0, 15) then dr = rstep end
        if IsDisabledControlJustPressed(0, 14) then dr = -rstep end
        local axis = IsDisabledControlPressed(0, 36) and 'x' or (IsDisabledControlPressed(0, 19) and 'y' or 'z')

        if #move > 0.0 or dr ~= 0.0 then
            local p = pose(ent)
            local np = { pos = p.pos + move, rot = p.rot }
            if axis == 'x' then np.rot = vec3(p.rot.x + dr, p.rot.y, p.rot.z)
            elseif axis == 'y' then np.rot = vec3(p.rot.x, p.rot.y + dr, p.rot.z)
            else np.rot = vec3(p.rot.x, p.rot.y, p.rot.z + dr) end
            setPose(ent, np)

            -- the trolley carries everything on it
            if key == 'trolley' then
                local dh = axis == 'z' and dr or 0.0
                for k, e in pairs(live.bench) do
                    if k ~= 'trolley' and DoesEntityExist(e) then
                        local c = pose(e)
                        setPose(e, {
                            pos = np.pos + Util.rotate(c.pos - p.pos, dh),
                            rot = vec3(c.rot.x, c.rot.y, c.rot.z + dh),
                        })
                    end
                end
            end
        end

        local c = GetEntityCoords(ent)
        DrawMarker(2, c.x, c.y, c.z + 0.35, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.08, 0.08, 0.08, 220, 40, 40, 200, false, true, 2, false, nil, nil, false)

        if IsDisabledControlJustPressed(0, 38) then done = true break end
        if IsDisabledControlJustPressed(0, 177) then break end
    end
    lib.hideTextUI()

    if not done then
        for k, p in pairs(start) do
            local e = live.bench[k]
            if e and DoesEntityExist(e) then setPose(e, p) end
        end
    end
    return done
end

local function save(live)
    local data = {}
    for key, ent in pairs(live.bench) do
        if DoesEntityExist(ent) then
            data[key] = Layout.toRel(pose(ent), live.st.coords, live.st.heading)
        end
    end
    local res = lib.callback.await('kd_tortur:saveLayout', false, Layout.encode(data))
    if res == 'ok' then Util.notify(T.PropsSaved, 'success') else Session.error(res) end
    return res == 'ok'
end

local function menu(live, dirty)
    local options = {}
    for _, key in ipairs(propKeys()) do
        if live.bench[key] then
            options[#options + 1] = {
                title = T.PropsEdit:format(T['prop_' .. key]),
                description = key == 'trolley' and T.PropsEditDesc or nil,
                icon = key == 'trolley' and 'fa-solid fa-cart-flatbed' or 'fa-solid fa-screwdriver-wrench',
                onSelect = function()
                    CreateThread(function()
                        local changed = edit(live, key)
                        if Tuner.active then menu(live, dirty or changed) end
                    end)
                end,
            }
        end
    end
    options[#options + 1] = {
        title = T.PropsSave, description = T.PropsSaveDesc, icon = 'fa-solid fa-floppy-disk',
        onSelect = function()
            CreateThread(function()
                if save(live) then Tuner.stop(false) else menu(live, dirty) end
            end)
        end,
    }
    options[#options + 1] = {
        title = T.PropsReset, description = T.PropsResetDesc, icon = 'fa-solid fa-rotate-left',
        onSelect = function()
            CreateThread(function()
                local res = lib.callback.await('kd_tortur:saveLayout', false, nil)
                if res == 'ok' then Util.notify(T.PropsResetDone, 'success') else Session.error(res) end
                Tuner.stop(false)
            end)
        end,
    }

    lib.registerContext({
        id = 'kd_tortur_props', title = T.PropsTitle, options = options,
        onExit = function()
            if dirty then Util.notify(T.PropsUnsaved, 'warning') end
            Tuner.stop(dirty)
        end,
    })
    lib.showContext('kd_tortur_props')
end

-- restore = respawn the station so unsaved changes disappear
function Tuner.stop(restore)
    if not Tuner.active then return end
    local live = Tuner.live
    Tuner.active, Tuner.live = false, nil
    if restore and live and Stations.live[live.id] == live then Stations.despawn(live.id) end
end

function Tuner.start()
    if Tuner.active then return end
    local live = nearestLive()
    if not live then return Util.notify(T.PropsNoStation, 'error') end
    if live.session then return Util.notify(T.Busy, 'error') end
    Tuner.active, Tuner.live = true, live
    menu(live, false)
end

RegisterNetEvent('kd_tortur:props', function()
    if GetInvokingResource() then return end
    Tuner.start()
end)
