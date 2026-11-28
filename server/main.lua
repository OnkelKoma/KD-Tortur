--[[
    KD Tortur server · Koma Development · komadev.dk

    Stations = placed chairs (database), test chairs (temporary) and map chairs (temporary).
    Sessions = one officer + one victim (player or test NPC) on a station.
    The server builds every scene payload from the config and sends it to players nearby.
]]

local T = Config.Text
local V = Config.Vitals

local Stations = {}   -- [id] = station
local Sessions = {}   -- [id] = session
local ByStation = {}  -- [stationId] = sessionId
local Tests = {}      -- [src] = { station, net }
local nextSession, nextTemp = 0, 0
local lastStep = {}   -- [src] = ms
local lastWorld = {}  -- [src] = ms
local Saved = {}      -- trolley layout saved with /torturprops (chair-relative)
local ready = false

local function debug(...)
    if Config.Debug then print('[kd_tortur]', ...) end
end

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = T.Title, description = msg, type = kind or 'inform' })
end

local function now() return os.time() end

local function isAdmin(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, 'kd_tortur.admin') then return true end
    return Bridge.isAdmin(src)
end

local function playerName(src)
    local p = Bridge.player(src)
    local name = p and p.name
    return ('%s (%s)'):format((name and name ~= '') and name or GetPlayerName(src) or '?', src)
end

-- the webhook lives in server.cfg so clients can never read it
local webhook = GetConvar('kd_tortur_webhook', '')

local function log(title, msg)
    debug(title, msg)
    if webhook == '' then return end
    PerformHttpRequest(webhook, function() end, 'POST', json.encode({
        username = 'KD Tortur',
        embeds = { { title = title, description = msg, color = 10038562, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
    }), { ['Content-Type'] = 'application/json' })
end

local function pedOf(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and ped or nil
end

local function coordsOf(src)
    local ped = pedOf(src)
    return ped and GetEntityCoords(ped)
end

local function near(src, coords, dist)
    local c = coordsOf(src)
    return c ~= nil and #(c - coords) <= dist
end

local function online(src)
    return src and GetPlayerPing(src) > 0
end

local function parseJobs(text)
    if type(text) == 'table' then return text end
    local jobs = {}
    for part in tostring(text or ''):gmatch('[^,%s]+') do
        local name, grade = part:match('^([%w_%-]+):?(%d*)$')
        if name then jobs[name] = tonumber(grade) or 0 end
    end
    return next(jobs) and jobs or nil
end

local function jobOk(src, st)
    local jobs = st.jobs or Config.Jobs
    if type(jobs) ~= 'table' or next(jobs) == nil then return true end
    local p = Bridge.player(src)
    if not p or not p.job then return false end
    return Shared.jobOk(jobs, p.job, p.grade)
end

---------------------------------------------------------------------
-- Stations
---------------------------------------------------------------------
local function publicStation(st)
    return {
        id = st.id, label = st.label,
        coords = { x = st.coords.x, y = st.coords.y, z = st.coords.z },
        heading = st.heading, trolley = st.trolley, jobs = st.jobs,
        temp = st.temp, world = st.world,
    }
end

local function stationList()
    local list = {}
    for _, st in pairs(Stations) do list[#list + 1] = publicStation(st) end
    return list
end

local function addStation(st)
    Stations[st.id] = st
    TriggerClientEvent('kd_tortur:station', -1, publicStation(st))
end

local function removeStation(id)
    if not Stations[id] then return end
    Stations[id] = nil
    TriggerClientEvent('kd_tortur:station', -1, id, true)
end

local function tableExists(name)
    local row = MySQL.scalar.await('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ?', { name })
    return (tonumber(row) or 0) > 0
end

local function decodeLayout(raw)
    local ok, data = pcall(json.decode, raw or '')
    local out = {}
    if not ok or type(data) ~= 'table' then return out end
    for key, rel in pairs(data) do
        if Config.Trolley.Props[key] and type(rel) == 'table' and type(rel.pos) == 'table' and type(rel.rot) == 'table' then
            out[key] = rel
        end
    end
    return out
end

CreateThread(function()
    if not Bridge.init() then
        print('^1[kd_tortur] No framework found (es_extended, qb-core or qbx_core). Admin checks and jobs fall back to aces.^7')
    end
    Saved = decodeLayout(GetResourceKvpString('layout'))

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `kd_tortur_stations` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `label` VARCHAR(64) NOT NULL DEFAULT 'Tortur',
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `trolley` TINYINT(1) NOT NULL DEFAULT 1,
            `jobs` LONGTEXT NULL,
            `created_by` VARCHAR(64) NULL,
            PRIMARY KEY (`id`)
        )
    ]])
    -- chairs placed with the old rrp-tortur are moved over once
    local count = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `kd_tortur_stations`')) or 0
    if count == 0 and tableExists('rrp_tortur_stations') then
        MySQL.query.await('INSERT INTO `kd_tortur_stations` (label, x, y, z, heading, trolley, jobs, created_by) SELECT label, x, y, z, heading, trolley, jobs, created_by FROM `rrp_tortur_stations`')
        print('^5[kd_tortur]^7 Chairs imported from rrp_tortur_stations')
    end

    local rows = MySQL.query.await('SELECT * FROM `kd_tortur_stations`') or {}
    for _, row in ipairs(rows) do
        Stations[row.id] = {
            id = row.id, label = row.label,
            coords = vec3(row.x + 0.0, row.y + 0.0, row.z + 0.0),
            heading = row.heading + 0.0,
            trolley = row.trolley == 1 or row.trolley == true,
            jobs = row.jobs and json.decode(row.jobs) or nil,
        }
    end
    ready = true
    print(('^5[kd_tortur]^7 %s · %d chairs · trolley layout: %s'):format(Bridge.name(), #rows, next(Saved) and 'saved in-game' or Config.Trolley.Mode))
    TriggerClientEvent('kd_tortur:layout', -1, Saved)
    TriggerClientEvent('kd_tortur:stations', -1, stationList())
end)

---------------------------------------------------------------------
-- Broadcasting
---------------------------------------------------------------------
local function audience(st, s)
    local list, seen = {}, {}
    local range = Config.Distance.Stream + 20.0
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local c = coordsOf(id)
        if c and #(c - st.coords) <= range then
            list[#list + 1] = id
            seen[id] = true
        end
    end
    if s then
        for _, id in ipairs({ s.officer, s.victim.src }) do
            if id and not seen[id] and online(id) then list[#list + 1] = id end
        end
    end
    return list
end

local function emit(st, s, event, ...)
    for _, id in ipairs(audience(st, s)) do
        TriggerClientEvent(event, id, ...)
    end
end

local function publicSession(s)
    return { id = s.id, station = s.station, officer = s.officer, victim = s.victim, vitals = s.vitals, flat = s.flat, tool = s.tool }
end

local function play(s, payload)
    if not payload then return end
    s.payload = Shared.settled(payload)
    emit(Stations[s.station], s, 'kd_tortur:play', s.station, payload)
end

local function sendVitals(s, event)
    local left = s.flat and math.max(0, s.flatUntil - now()) or nil
    for _, id in ipairs({ s.officer, s.victim.src }) do
        if id and online(id) then
            TriggerClientEvent('kd_tortur:vitals', id, s.station, math.floor(s.vitals + 0.5), s.flat, left, event)
        end
    end
end

---------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------
local function sessionOf(src)
    for _, s in pairs(Sessions) do
        if s.officer == src or s.victim.src == src then return s end
    end
end

local function endSession(s, reason, kill)
    if not s or not Sessions[s.id] then return end
    Sessions[s.id] = nil
    ByStation[s.station] = nil
    local st = Stations[s.station]
    if st then
        emit(st, s, 'kd_tortur:session', s.station, nil, { kill = kill == true, reason = reason })
        -- map chairs only exist while in use
        if st.world then removeStation(st.id) end
    end
    TriggerEvent('kd_tortur:server:sessionEnded', s.id, s.station, s.officer, s.victim.src, reason, kill == true)
    log('Session ended', ('Interrogator: %s\nReason: %s%s'):format(online(s.officer) and playerName(s.officer) or s.officer, reason or '?', kill and ' (died)' or ''))
end

local function startSession(officer, st, victim)
    nextSession = nextSession + 1
    local s = {
        id = nextSession, station = st.id, officer = officer, victim = victim,
        vitals = V.Max, flat = false, flatUntil = 0, tool = nil, holding = nil,
        started = now(), lastHit = 0, lastTick = 0, payload = nil,
    }
    Sessions[s.id] = s
    ByStation[st.id] = s.id
    emit(st, s, 'kd_tortur:session', st.id, publicSession(s))
    play(s, Shared.base())
    sendVitals(s)
    TriggerEvent('kd_tortur:server:sessionStarted', s.id, st.id, officer, victim.src)
    log('Session started', ('Interrogator: %s\nPerson: %s\nChair: %s #%s'):format(playerName(officer), victim.src and playerName(victim.src) or 'Test NPC', st.label or '', st.id))
    return s
end

local function flatline(s)
    if s.flat or s.dying then return end
    s.dying = true
    SetTimeout(V.FlatlineDelay or 0, function()
        if not Sessions[s.id] then return end
        s.dying = false
        s.flat = true
        s.flatUntil = now() + V.ReviveTime
        s.tool, s.holding = nil, nil
        play(s, Shared.flatline())
        sendVitals(s)
    end)
end

local function damage(s, amount)
    if not V.Enabled or not amount or amount <= 0 or s.flat or s.dying then return end
    s.vitals = math.max(0, s.vitals - amount)
    s.lastHit = now()
    if s.vitals <= 0 then flatline(s) end
    sendVitals(s)
end

local function revive(s, event)
    s.flat = false
    s.vitals = V.ReviveTo
    s.lastHit = now()
    sendVitals(s, event)
end

---------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------
lib.callback.register('kd_tortur:init', function(src)
    return { stations = stationList(), admin = isAdmin(src), layout = Saved, ready = ready }
end)

lib.callback.register('kd_tortur:state', function(src, stationId)
    local sid = ByStation[stationId]
    local s = sid and Sessions[sid]
    if not s then return nil end
    return { session = publicSession(s), payload = s.payload }
end)

local function validVictim(src, st, victim)
    if type(victim) ~= 'table' then return nil, 'none' end
    if victim.net then
        local test = Tests[src]
        if not test or test.net ~= victim.net then return nil, 'denied' end
        local ent = NetworkGetEntityFromNetworkId(victim.net)
        if not ent or ent == 0 or not DoesEntityExist(ent) then return nil, 'none' end
        if #(GetEntityCoords(ent) - st.coords) > Config.Distance.Target + 3.0 then return nil, 'far' end
        return { net = victim.net }
    end
    local target = tonumber(victim.src)
    if not target or target == src or not online(target) then return nil, 'none' end
    local ped = pedOf(target)
    if not ped or GetEntityHealth(ped) <= 0 then return nil, 'dead' end
    if not near(target, st.coords, Config.Distance.Target + 1.0) then return nil, 'far' end
    if sessionOf(target) then return nil, 'busy' end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return nil, 'far' end
    return { src = target }
end

-- ask the person's own client (with a timeout, so a client that doesn't answer can't hang the officer)
local function askRestrained(target)
    local p, done = promise.new(), false
    local function finish(res)
        if done then return end
        done = true
        p:resolve(res)
    end
    lib.callback('kd_tortur:checkRestrained', target, finish)
    SetTimeout(4000, function() finish('none') end)
    return Citizen.Await(p)
end

lib.callback.register('kd_tortur:seat', function(src, stationId, victim)
    local st = Stations[stationId]
    if not st then return 'denied' end
    if ByStation[st.id] or sessionOf(src) then return 'busy' end
    if not near(src, st.coords, Config.Distance.Interact + 3.0) then return 'far' end
    if not jobOk(src, st) then return 'job' end
    local v, err = validVictim(src, st, victim)
    if not v then return err end
    if v.src then
        local res = askRestrained(v.src)
        if res ~= 'ok' then return type(res) == 'string' and res or 'cuffs' end
        -- things can change while we waited
        if ByStation[st.id] or sessionOf(src) or sessionOf(v.src) then return 'busy' end
        if not near(v.src, st.coords, Config.Distance.Target + 1.0) then return 'far' end
    end
    startSession(src, st, v)
    return 'ok'
end)

lib.callback.register('kd_tortur:step', function(src, sessionId, toolId, stepId, moveId, phase)
    local s = Sessions[sessionId]
    if not s or s.officer ~= src then return 'denied' end
    local st = Stations[s.station]
    if not st or not near(src, st.coords, Config.Distance.Leave) then return 'far' end
    local t = GetGameTimer()
    if lastStep[src] and t - lastStep[src] < 250 then return 'slow' end
    lastStep[src] = t

    local tool = Shared.tool(toolId)
    if not tool then return 'denied' end

    if stepId == 'select' then
        if s.tool then return 'tool' end
        if not Shared.allowed(tool, s.flat) then return 'denied' end
        s.tool = tool.id
        play(s, Shared.payload(tool.id, 'select'))
        return 'ok'
    end

    if s.tool ~= tool.id then return 'denied' end

    if stepId == 'exit' then
        s.tool, s.holding = nil, nil
        play(s, Shared.payload(tool.id, 'exit', nil, nil, s.flat))
        return 'ok'
    end

    if stepId ~= 'move' then return 'denied' end
    local move = Shared.move(tool, moveId)
    if not move then return 'denied' end
    local payload = Shared.payload(tool.id, 'move', move.id, phase, s.flat)
    if not payload then return 'denied' end

    if move.hold then
        if phase == 'intro' then
            s.holding = move.id
            s.lastTick = now()
        elseif phase == 'outro' then
            s.holding = nil
        end
    end

    play(s, payload)

    if move.revive then
        if s.flat then
            revive(s, 'revived')
        elseif V.Enabled then
            s.vitals = math.min(V.Max, s.vitals + (V.SyringeHeal or 0))
            sendVitals(s)
        end
    elseif not move.hold or phase == 'outro' then
        damage(s, move.damage)
    end
    return 'ok'
end)

-- damage while a hold move is running
RegisterNetEvent('kd_tortur:tick', function(sessionId)
    local src = source
    local s = Sessions[sessionId]
    if not s or s.officer ~= src or not s.holding or not s.tool then return end
    local t = now()
    if t - s.lastTick < 1 then return end
    s.lastTick = t
    local move = Shared.move(Shared.tool(s.tool), s.holding)
    if move then damage(s, move.damagePerSecond) end
end)

lib.callback.register('kd_tortur:release', function(src, sessionId)
    local s = Sessions[sessionId]
    if not s or s.officer ~= src then return 'denied' end
    if s.tool then return 'tool' end
    endSession(s, 'released')
    return 'ok'
end)

-- map chairs: create a temporary station when someone starts using one
lib.callback.register('kd_tortur:world', function(src, coords, heading)
    if not Config.WorldChairs.Enabled or type(coords) ~= 'table' then return { err = 'denied' } end
    local t = GetGameTimer()
    if lastWorld[src] and t - lastWorld[src] < 2000 then return { err = 'slow' } end
    lastWorld[src] = t
    local c = vec3((tonumber(coords.x) or 0) + 0.0, (tonumber(coords.y) or 0) + 0.0, (tonumber(coords.z) or 0) + 0.0)
    if not near(src, c, Config.Distance.Interact + 3.0) then return { err = 'far' } end
    if not jobOk(src, { jobs = nil }) then return { err = 'job' } end
    for id, st in pairs(Stations) do
        if #(st.coords - c) < 0.75 then return { id = id } end
    end
    nextTemp = nextTemp + 1
    local st = {
        id = 'w' .. nextTemp, label = T.Title, coords = c, heading = (tonumber(heading) or 0.0) + 0.0,
        trolley = Config.WorldChairs.Trolley, world = true, created = now(),
    }
    addStation(st)
    return { id = st.id }
end)

---------------------------------------------------------------------
-- Admin
---------------------------------------------------------------------
lib.callback.register('kd_tortur:list', function(src)
    if not isAdmin(src) then return nil end
    return stationList()
end)

lib.callback.register('kd_tortur:create', function(src, data)
    if not isAdmin(src) then return 'denied' end
    if type(data) ~= 'table' or type(data.coords) ~= 'table' then return 'denied' end
    local c = vec3((data.coords.x or 0) + 0.0, (data.coords.y or 0) + 0.0, (data.coords.z or 0) + 0.0)
    local label = tostring(data.label or T.Title):sub(1, 64)
    local jobs = parseJobs(data.jobs)
    local trolley = data.trolley ~= false
    local heading = (tonumber(data.heading) or 0.0) + 0.0
    local p = Bridge.player(src)
    local id = MySQL.insert.await('INSERT INTO `kd_tortur_stations` (label, x, y, z, heading, trolley, jobs, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
        label, c.x, c.y, c.z, heading, trolley and 1 or 0, jobs and json.encode(jobs) or nil, p and p.identifier or nil,
    })
    if not id then return 'denied' end
    addStation({ id = id, label = label, coords = c, heading = heading, trolley = trolley, jobs = jobs })
    log('Chair placed', ('%s placed "%s" #%s at %.2f, %.2f, %.2f'):format(playerName(src), label, id, c.x, c.y, c.z))
    return 'ok'
end)

lib.callback.register('kd_tortur:update', function(src, id, data)
    if not isAdmin(src) then return 'denied' end
    local st = Stations[id]
    if not st or st.temp or st.world or type(data) ~= 'table' then return 'denied' end
    st.label = tostring(data.label or st.label):sub(1, 64)
    st.jobs = parseJobs(data.jobs)
    st.trolley = data.trolley ~= false
    MySQL.update.await('UPDATE `kd_tortur_stations` SET label = ?, trolley = ?, jobs = ? WHERE id = ?', {
        st.label, st.trolley and 1 or 0, st.jobs and json.encode(st.jobs) or nil, st.id,
    })
    addStation(st)
    return 'ok'
end)

-- trolley layout from /torturprops (nil = reset)
local function num(v, lim)
    v = tonumber(v)
    if not v or v ~= v or math.abs(v) > lim then return nil end
    return v + 0.0
end

lib.callback.register('kd_tortur:saveLayout', function(src, data)
    if not isAdmin(src) then return 'perm' end
    local clean = {}
    if data ~= nil then
        if type(data) ~= 'table' then return 'denied' end
        for key, rel in pairs(data) do
            if not Config.Trolley.Props[key] or type(rel) ~= 'table' or type(rel.pos) ~= 'table' or type(rel.rot) ~= 'table' then return 'denied' end
            local px, py, pz = num(rel.pos.x, 6), num(rel.pos.y, 6), num(rel.pos.z, 3)
            local rx, ry, rz = num(rel.rot.x, 720), num(rel.rot.y, 720), num(rel.rot.z, 720)
            if not (px and py and pz and rx and ry and rz) then return 'denied' end
            clean[key] = { pos = { x = px, y = py, z = pz }, rot = { x = rx, y = ry, z = rz } }
        end
    end
    Saved = clean
    if next(clean) then
        SetResourceKvp('layout', json.encode(clean))
    else
        DeleteResourceKvp('layout')
    end
    TriggerClientEvent('kd_tortur:layout', -1, Saved)
    log('Trolley layout', ('%s %s the trolley layout'):format(playerName(src), next(clean) and 'saved' or 'reset'))
    return 'ok'
end)

local function deleteStation(id, by)
    local st = Stations[id]
    if not st then return false end
    local sid = ByStation[id]
    if sid then endSession(Sessions[sid], 'deleted') end
    if not st.temp and not st.world then
        MySQL.query.await('DELETE FROM `kd_tortur_stations` WHERE id = ?', { id })
    end
    removeStation(id)
    if by then log('Chair deleted', ('%s deleted "%s" #%s'):format(playerName(by), st.label or '', id)) end
    return true
end

lib.callback.register('kd_tortur:delete', function(src, id)
    if not isAdmin(src) then return 'denied' end
    return deleteStation(id, src) and 'ok' or 'denied'
end)

---------------------------------------------------------------------
-- Test mode
---------------------------------------------------------------------
local function endTest(src, silent)
    local test = Tests[src]
    if not test then return end
    Tests[src] = nil
    deleteStation(test.station)
    if test.net then
        local ent = NetworkGetEntityFromNetworkId(test.net)
        if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
    end
    if not silent and online(src) then TriggerClientEvent('kd_tortur:testEnd', src) end
end

lib.callback.register('kd_tortur:testCreate', function(src, coords, heading)
    if not Config.Test.Enabled or not isAdmin(src) then return { err = 'denied' } end
    if type(coords) ~= 'table' then return { err = 'denied' } end
    endTest(src, true)
    local s = sessionOf(src)
    if s then endSession(s, 'test') end
    nextTemp = nextTemp + 1
    local st = {
        id = 't' .. nextTemp, label = 'Test', temp = true, trolley = true,
        coords = vec3((coords.x or 0) + 0.0, (coords.y or 0) + 0.0, (coords.z or 0) + 0.0),
        heading = (tonumber(heading) or 0.0) + 0.0,
    }
    Tests[src] = { station = st.id }
    addStation(st)
    return { id = st.id }
end)

lib.callback.register('kd_tortur:testSeat', function(src, stationId, net)
    local test = Tests[src]
    if not test or test.station ~= stationId then return 'denied' end
    test.net = tonumber(net)
    local st = Stations[stationId]
    if not st then return 'denied' end
    -- the NPC can take a moment to show up on the server
    local deadline = GetGameTimer() + 3000
    while GetGameTimer() < deadline do
        local ent = NetworkGetEntityFromNetworkId(test.net)
        if ent and ent ~= 0 and DoesEntityExist(ent) then break end
        Wait(100)
    end
    local v, err = validVictim(src, st, { net = test.net })
    if not v then return err end
    startSession(src, st, v)
    return 'ok'
end)

---------------------------------------------------------------------
-- Watchdog
---------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(1000)
        local t = now()
        -- map chairs nobody ended up using
        for id, st in pairs(Stations) do
            if st.world and not ByStation[id] and t - (st.created or 0) > 30 then removeStation(id) end
        end
        for _, s in pairs(Sessions) do
            local st = Stations[s.station]
            local officerPed = online(s.officer) and pedOf(s.officer)
            local reason

            if not st then
                reason = 'station gone'
            elseif not officerPed then
                reason = 'interrogator gone'
            elseif GetEntityHealth(officerPed) <= 0 then
                reason = 'interrogator dead'
            elseif #(GetEntityCoords(officerPed) - st.coords) > Config.Distance.Leave then
                reason = 'too far'
            elseif t - s.started > Config.MaxSession then
                reason = 'time'
            elseif s.victim.src then
                local vped = online(s.victim.src) and pedOf(s.victim.src)
                if not vped then
                    reason = 'person gone'
                elseif GetEntityHealth(vped) <= 0 and not s.flat then
                    reason = 'person dead'
                end
            elseif s.victim.net then
                local ent = NetworkGetEntityFromNetworkId(s.victim.net)
                if not ent or ent == 0 or not DoesEntityExist(ent) then reason = 'npc gone' end
            end

            if reason then
                endSession(s, reason)
            elseif V.Enabled then
                if s.flat and t >= s.flatUntil then
                    if V.OnFail == 'revive' then
                        revive(s, 'selfrevive')
                        play(s, Shared.base())
                    elseif V.OnFail == 'release' then
                        endSession(s, 'flatline')
                    else
                        endSession(s, 'flatline', true)
                    end
                elseif not s.flat and not s.dying and not s.holding and s.vitals < V.Max and t - s.lastHit >= (V.RegenDelay or 0) then
                    local before = math.floor(s.vitals)
                    s.vitals = math.min(V.Max, s.vitals + V.Regen)
                    if math.floor(s.vitals) ~= before and math.floor(s.vitals) % 5 == 0 then sendVitals(s) end
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local s = sessionOf(src)
    if s then endSession(s, 'disconnect') end
    endTest(src, true)
    lastStep[src], lastWorld[src] = nil, nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(Tests) do endTest(src, true) end
end)

---------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------
local function adminCommand(name, fn)
    RegisterCommand(name, function(src, args)
        if src == 0 then return print('[kd_tortur] in-game only') end
        if not isAdmin(src) then return notify(src, T.NoPerm, 'error') end
        fn(src, args)
    end, false)
end

adminCommand(Config.Commands.Admin, function(src) TriggerClientEvent('kd_tortur:adminMenu', src) end)
adminCommand(Config.Commands.Place, function(src) TriggerClientEvent('kd_tortur:place', src) end)
adminCommand(Config.Commands.Props, function(src) TriggerClientEvent('kd_tortur:props', src) end)
adminCommand(Config.Commands.Delete, function(src) TriggerClientEvent('kd_tortur:deleteNearest', src) end)
adminCommand(Config.Commands.Test, function(src)
    if not Config.Test.Enabled then return notify(src, T.TestDisabled, 'error') end
    if Tests[src] then
        endTest(src)
        return
    end
    local s = sessionOf(src)
    if s then endSession(s, 'test') end
    TriggerClientEvent('kd_tortur:testBegin', src)
end)

---------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------
-- true when the player is in a chair or interrogating someone
exports('IsInChair', function(src)
    local s = sessionOf(tonumber(src))
    return s ~= nil and s.victim.src == tonumber(src)
end)

exports('IsInterrogating', function(src)
    local s = sessionOf(tonumber(src))
    return s ~= nil and s.officer == tonumber(src)
end)

-- { id, station, officer, victim, vitals, flat, tool } or nil
exports('GetSession', function(src)
    local s = sessionOf(tonumber(src))
    return s and publicSession(s) or nil
end)

-- ends the player's session (as interrogator or person in the chair)
exports('EndSession', function(src, reason)
    local s = sessionOf(tonumber(src))
    if not s then return false end
    endSession(s, reason or 'export')
    return true
end)
