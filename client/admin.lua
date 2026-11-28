--[[
    Admin: placement tool, admin menu and the test mode with an NPC.
]]

Admin = { placing = false }

local T = Config.Text
local testPed = nil

function Admin.testPed()
    if testPed and DoesEntityExist(testPed) then return testPed end
end

---------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------
local PLACE_BLOCK = { 14, 15, 16, 17, 24, 25, 37, 38, 44, 45, 140, 141, 142, 172, 173, 177, 257, 263 }

local function camDir()
    local r = GetGameplayCamRot(2)
    local z, x = math.rad(r.z), math.rad(r.x)
    local n = math.abs(math.cos(x))
    return vec3(-math.sin(z) * n, math.cos(z) * n, math.sin(x))
end

local function raycast()
    local cam = GetGameplayCamCoord()
    local dest = cam + camDir() * 15.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, dest.x, dest.y, dest.z, 1 | 16, cache.ped, 4)
    local _, hit, pos, normal = GetShapeTestResult(ray)
    return hit == 1 or hit == true, pos, normal
end

local function ghost(model)
    model = Util.model(model)
    if not model then return nil end
    local c = GetEntityCoords(cache.ped)
    local obj = CreateObjectNoOffset(model, c.x, c.y, c.z - 10.0, false, false, false)
    SetEntityCollision(obj, false, false)
    SetEntityAlpha(obj, 170, false)
    FreezeEntityPosition(obj, true)
    SetModelAsNoLongerNeeded(model)
    return obj
end

-- how far above the floor the chair's pivot is (0 when the model's pivot is at its feet)
function Admin.chairLift()
    local hash = Util.pick(Config.Chair.model)
    if not hash then return 0.0 end
    local mn = Util.dims(hash)
    return mn.z < -0.05 and -mn.z or 0.0
end

local function askDetails(def)
    def = def or {}
    local jobs = {}
    for name, grade in pairs(def.jobs or {}) do jobs[#jobs + 1] = ('%s:%d'):format(name, grade) end
    local input = lib.inputDialog(T.Admin, {
        { type = 'input', label = T.FieldLabel, default = def.label or T.Title, required = true, max = 48 },
        { type = 'input', label = T.FieldJobs, default = table.concat(jobs, ', ') },
        { type = 'checkbox', label = T.FieldTrolley, checked = def.trolley ~= false },
    })
    if not input then return nil end
    return { label = input[1], jobs = input[2], trolley = input[3] == true }
end

function Admin.place()
    if Admin.placing then return end
    Admin.placing = true

    local chair = ghost(Config.Chair.model)
    local bench = {}
    for key, prop in pairs(Config.Trolley.Props) do bench[key] = ghost(prop.model) end
    local lift = Admin.chairLift()

    local heading = GetEntityHeading(cache.ped) + 180.0
    local zOff = 0.0
    local result
    lib.showTextUI(T.PlaceHelp, { position = 'left-center', icon = 'fa-solid fa-chair' })

    while Admin.placing do
        Wait(0)
        for i = 1, #PLACE_BLOCK do DisableControlAction(0, PLACE_BLOCK[i], true) end

        local step = IsControlPressed(0, 21) and 1.0 or 7.5
        if IsDisabledControlJustPressed(0, 15) then heading = heading + step end
        if IsDisabledControlJustPressed(0, 14) then heading = heading - step end
        if IsDisabledControlPressed(0, 172) then zOff = zOff + 0.005 end
        if IsDisabledControlPressed(0, 173) then zOff = zOff - 0.005 end

        local hit, pos = raycast()
        if hit and chair then
            local p = vec3(pos.x, pos.y, pos.z + zOff + lift)
            SetEntityCoordsNoOffset(chair, p.x, p.y, p.z, false, false, false)
            SetEntityHeading(chair, heading)
            local _, _, poses = Layout.compute(p, heading)
            for key, obj in pairs(bench) do
                local pose = poses[key]
                if obj and pose then
                    SetEntityCoordsNoOffset(obj, pose.pos.x, pose.pos.y, pose.pos.z, false, false, false)
                    SetEntityRotation(obj, pose.rot.x, pose.rot.y, pose.rot.z, 2, false)
                end
            end
            if IsDisabledControlJustPressed(0, 38) then
                result = { coords = p, heading = heading % 360.0 }
                break
            end
        end
        if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 25) then break end
    end

    lib.hideTextUI()
    if chair then DeleteEntity(chair) end
    for _, obj in pairs(bench) do if obj then DeleteEntity(obj) end end
    Admin.placing = false
    if not result then return end

    local details = askDetails()
    if not details then return end
    local res = lib.callback.await('kd_tortur:create', false, {
        coords = { x = result.coords.x, y = result.coords.y, z = result.coords.z },
        heading = result.heading,
        label = details.label,
        jobs = details.jobs,
        trolley = details.trolley,
    })
    if res == 'ok' then Util.notify(T.Placed, 'success') else Session.error(res) end
end

---------------------------------------------------------------------
-- Admin menu
---------------------------------------------------------------------
local function stationMenu(st)
    lib.registerContext({
        id = 'kd_tortur_station',
        title = ('%s #%s'):format(st.label or T.Title, st.id),
        menu = 'kd_tortur_admin',
        options = {
            {
                title = T.AdminTeleport, icon = 'fa-solid fa-location-arrow',
                onSelect = function()
                    local c = Util.vec(st.coords) + Util.rotate(vec3(0.0, 1.6, 0.0), st.heading)
                    SetEntityCoords(cache.ped, c.x, c.y, c.z + 0.5, false, false, false, false)
                end,
            },
            {
                title = T.AdminEdit, icon = 'fa-solid fa-pen', disabled = st.temp or st.world,
                onSelect = function()
                    local details = askDetails(st)
                    if not details then return end
                    local res = lib.callback.await('kd_tortur:update', false, st.id, details)
                    if res == 'ok' then Util.notify(T.Updated, 'success') else Session.error(res) end
                end,
            },
            {
                title = T.AdminDelete, icon = 'fa-solid fa-trash',
                onSelect = function()
                    local ok = lib.alertDialog({ header = T.AdminDelete, content = T.AdminDeleteConfirm, centered = true, cancel = true })
                    if ok ~= 'confirm' then return end
                    local res = lib.callback.await('kd_tortur:delete', false, st.id)
                    if res == 'ok' then Util.notify(T.Deleted, 'success') else Session.error(res) end
                end,
            },
        },
    })
    lib.showContext('kd_tortur_station')
end

function Admin.menu()
    local list = lib.callback.await('kd_tortur:list', false)
    if not list then return Util.notify(T.NoPerm, 'error') end

    local options = {
        { title = T.AdminPlace, description = T.AdminPlaceDesc, icon = 'fa-solid fa-plus', onSelect = function() CreateThread(Admin.place) end },
        { title = T.AdminTest, description = T.AdminTestDesc, icon = 'fa-solid fa-user-secret', onSelect = function() ExecuteCommand(Config.Commands.Test) end },
    }
    options[#options + 1] = { title = T.AdminProps, description = T.AdminPropsDesc, icon = 'fa-solid fa-up-down-left-right', onSelect = function() ExecuteCommand(Config.Commands.Props) end }
    if Admin.testPed() and Config.ZipTies.Mode == 'bone' then
        options[#options + 1] = { title = T.AdminZip, icon = 'fa-solid fa-link', onSelect = function() ExecuteCommand(Config.Commands.ZipTune) end }
    end

    local pos = GetEntityCoords(cache.ped)
    table.sort(list, function(a, b)
        return #(pos - Util.vec(a.coords)) < #(pos - Util.vec(b.coords))
    end)
    for _, st in ipairs(list) do
        local dist = #(pos - Util.vec(st.coords))
        local jobs = {}
        for name in pairs(st.jobs or {}) do jobs[#jobs + 1] = name end
        options[#options + 1] = {
            title = ('%s #%s'):format(st.label or T.Title, st.id),
            description = ('%.0fm%s%s'):format(dist, #jobs > 0 and (' · ' .. table.concat(jobs, ', ')) or '', st.temp and ' · test' or (st.world and ' · map' or '')),
            icon = 'fa-solid fa-chair',
            arrow = true,
            onSelect = function() stationMenu(st) end,
        }
    end

    lib.registerContext({ id = 'kd_tortur_admin', title = T.Admin, options = options })
    lib.showContext('kd_tortur_admin')
end

RegisterNetEvent('kd_tortur:adminMenu', Admin.menu)
RegisterNetEvent('kd_tortur:place', function() CreateThread(Admin.place) end)

RegisterNetEvent('kd_tortur:deleteNearest', function()
    local st = Stations.nearest(5.0)
    if not st then return Util.notify(T.NoStation, 'error') end
    local ok = lib.alertDialog({ header = T.AdminDelete, content = T.AdminDeleteConfirm, centered = true, cancel = true })
    if ok ~= 'confirm' then return end
    local res = lib.callback.await('kd_tortur:delete', false, st.id)
    if res == 'ok' then Util.notify(T.Deleted, 'success') else Session.error(res) end
end)

---------------------------------------------------------------------
-- Test mode: chair + trolley + a zip-tied NPC in front of you
---------------------------------------------------------------------
local function deleteTestPed()
    if testPed and DoesEntityExist(testPed) then
        SetEntityAsMissionEntity(testPed, true, true)
        DeleteEntity(testPed)
    end
    testPed = nil
end

RegisterNetEvent('kd_tortur:testBegin', function()
    local pos, heading
    local c = Config.Test.Coords
    if c then
        pos, heading = vec3(c.x, c.y, c.z), c.w
    else
        local fwd = GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, Config.Test.Distance, 0.0)
        local found, gz = GetGroundZFor_3dCoord(fwd.x, fwd.y, fwd.z + 1.0, false)
        pos = vec3(fwd.x, fwd.y, (found and gz or (fwd.z - 1.0)) + Admin.chairLift())
        heading = (GetEntityHeading(cache.ped) + 180.0) % 360.0
    end

    local res = lib.callback.await('kd_tortur:testCreate', false, { x = pos.x, y = pos.y, z = pos.z }, heading)
    if not res or not res.id then return Session.error(res and res.err) end

    local deadline = GetGameTimer() + 5000
    while not Stations.list[res.id] and GetGameTimer() < deadline do Wait(50) end
    local live = Stations.ensure(res.id, 8000)
    if not live then return Util.notify(T.Denied, 'error') end

    local model = Util.model(Config.Test.Model)
    if not model then return Util.notify(T.Denied, 'error') end
    deleteTestPed()
    local spawn = pos + Util.rotate(Config.ReleaseOffset, heading)
    local ped = CreatePed(4, model, spawn.x, spawn.y, spawn.z, heading, true, true)
    SetModelAsNoLongerNeeded(model)
    deadline = GetGameTimer() + 3000
    while not NetworkGetEntityIsNetworked(ped) and GetGameTimer() < deadline do Wait(0) end
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetPedKeepTask(ped, true)
    local net = PedToNet(ped)
    SetNetworkIdCanMigrate(net, false)
    testPed = ped

    local seated = lib.callback.await('kd_tortur:testSeat', false, res.id, net)
    if seated ~= 'ok' then return Session.error(seated) end
    Util.notify(T.TestOn, 'success')
end)

RegisterNetEvent('kd_tortur:testEnd', function()
    deleteTestPed()
    Util.notify(T.TestOff, 'inform')
end)

---------------------------------------------------------------------
-- Zip tie tuning (test mode): change offsets live and print the config line
---------------------------------------------------------------------
RegisterCommand(Config.Commands.ZipTune, function()
    if not Admin.testPed() then return Util.notify(T.TestOnly, 'error') end
    if Config.ZipTies.Mode ~= 'bone' then
        return Util.notify(T.ZipSceneMode, 'inform')
    end
    local z = Config.ZipTies
    local input = lib.inputDialog(T.AdminZip, {
        { type = 'select', label = T.ZipHand, default = 'both', options = {
            { value = 'both', label = T.ZipBoth }, { value = 'left', label = T.ZipLeft }, { value = 'right', label = T.ZipRight },
        } },
        { type = 'number', label = 'pos x', default = z.Left.pos.x, step = 0.005, precision = 3 },
        { type = 'number', label = 'pos y', default = z.Left.pos.y, step = 0.005, precision = 3 },
        { type = 'number', label = 'pos z', default = z.Left.pos.z, step = 0.005, precision = 3 },
        { type = 'number', label = 'rot x', default = z.Left.rot.x, step = 5, precision = 1 },
        { type = 'number', label = 'rot y', default = z.Left.rot.y, step = 5, precision = 1 },
        { type = 'number', label = 'rot z', default = z.Left.rot.z, step = 5, precision = 1 },
    })
    if not input then return end
    local pos = vec3(input[2] or 0.0, input[3] or 0.0, input[4] or 0.0)
    local rot = vec3(input[5] or 0.0, input[6] or 0.0, input[7] or 0.0)
    if input[1] == 'both' or input[1] == 'left' then z.Left.pos, z.Left.rot = pos, rot end
    if input[1] == 'both' or input[1] == 'right' then z.Right.pos, z.Right.rot = pos, rot end
    for _, live in pairs(Stations.live) do
        if live.session then Scene.bind(live, true) end
    end
    local function fmt(s) return ('{ bone = %d, pos = vec3(%.3f, %.3f, %.3f), rot = vec3(%.1f, %.1f, %.1f) }'):format(s.bone, s.pos.x, s.pos.y, s.pos.z, s.rot.x, s.rot.y, s.rot.z) end
    print('^5[kd_tortur]^7 Paste into Config.ZipTies:')
    print('    Left  = ' .. fmt(z.Left) .. ',')
    print('    Right = ' .. fmt(z.Right) .. ',')
    Util.notify(T.ZipSaved, 'success')
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    deleteTestPed()
end)
