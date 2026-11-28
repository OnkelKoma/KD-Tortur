--[[
    The local player's part in a session: officer (uses the tools) or victim (in the chair).
]]

Session = { officer = nil, victim = nil }

local T = Config.Text
local Errors = {
    busy = T.Busy, far = T.TooFar, job = T.Job, denied = T.Denied, dead = T.Dead,
    cuffs = T.NeedCuffs, none = T.NoTarget, tool = T.ToolBusy, slow = T.Slow, perm = T.NoPerm,
}

function Session.error(code)
    if code and code ~= 'ok' then Util.notify(Errors[code] or T.Denied, 'error') end
end

---------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------
local hudText

local function pulseBar(v)
    local max = Config.Vitals.Max
    local pct = math.max(0, math.min(100, math.floor((v or max) / max * 100 + 0.5)))
    local filled = math.floor(pct / 10 + 0.5)
    return ('%s %s %d%%'):format(T.Pulse, ('▮'):rep(filled) .. ('▯'):rep(10 - filled), pct)
end

local function vitalsLine(s)
    if not Config.Vitals.Enabled or not s then return nil end
    if s.flat then
        local left = math.max(0, math.ceil(((s.flatEnd or 0) - GetGameTimer()) / 1000))
        return T.Flatline:format(left)
    end
    return pulseBar(s.vitals)
end

function Session.hud()
    local lines = {}
    local o, v = Session.officer, Session.victim
    if o then
        local s = o.sess
        if o.tool then
            lines[#lines + 1] = ('**%s**'):format(o.tool.label)
            for _, m in ipairs(o.tool.moves or {}) do
                lines[#lines + 1] = ('[%s] %s'):format(m.key, m.label)
            end
            lines[#lines + 1] = ('[%s] %s'):format(Config.Keys.Exit.label, T.PutBack)
        else
            lines[#lines + 1] = ('**%s**'):format(T.Title)
            lines[#lines + 1] = T.Tools
        end
        lines[#lines + 1] = vitalsLine(s)
    elseif v then
        lines[#lines + 1] = ('**%s**'):format(T.Victim)
        lines[#lines + 1] = vitalsLine(v.sess)
    end
    local text = #lines > 0 and table.concat(lines, '  \n') or nil
    if text == hudText then return end
    hudText = text
    if text then
        lib.showTextUI(text, { position = 'right-center', icon = 'fa-solid fa-chair' })
    else
        lib.hideTextUI()
    end
end

-- flatline countdown
CreateThread(function()
    while true do
        local s = (Session.officer and Session.officer.sess) or (Session.victim and Session.victim.sess)
        if s and s.flat then Session.hud() end
        Wait(s and 500 or 1500)
    end
end)

---------------------------------------------------------------------
-- Officer
---------------------------------------------------------------------
local function live()
    return Session.officer and Stations.live[Session.officer.station]
end

local function still(o, tool)
    return Session.officer == o and o.tool == tool
end

local function waitFor(ms, o, tool)
    local deadline = GetGameTimer() + ms
    while GetGameTimer() < deadline do
        if not still(o, tool) then return false end
        Wait(50)
    end
    return still(o, tool)
end

local function step(o, toolId, stepId, moveId, phase)
    local res = lib.callback.await('kd_tortur:step', false, o.id, toolId, stepId, moveId, phase)
    if res ~= 'ok' then Session.error(res) end
    return res == 'ok'
end

local function walkTo(o, tool)
    local l = live()
    if not Config.WalkToTool or not l then return end
    local dict, clip = tool.select.dict, tool.select.anim .. '_player'
    if not Util.hasClip(dict, clip) then return end
    local pos = GetAnimInitialOffsetPosition(dict, clip, l.origin.x, l.origin.y, l.origin.z, 0.0, 0.0, l.heading, 0.0, 2)
    local rot = GetAnimInitialOffsetRotation(dict, clip, l.origin.x, l.origin.y, l.origin.z, 0.0, 0.0, l.heading, 0.0, 2)
    local ped = cache.ped
    if #(GetEntityCoords(ped) - pos) < 0.4 then return end
    TaskGoStraightToCoord(ped, pos.x, pos.y, pos.z, 1.0, 5000, rot.z, 0.1)
    local deadline = GetGameTimer() + 5000
    while GetGameTimer() < deadline and Session.officer == o do
        if #(GetEntityCoords(ped).xy - pos.xy) < 0.35 then break end
        Wait(50)
    end
end

function Session.selectTool(tool)
    local o = Session.officer
    if not o or o.busy then return end
    if o.tool then return Util.notify(T.ToolBusy, 'error') end
    if not Shared.allowed(tool, o.sess.flat) then return Util.notify(T.Denied, 'error') end
    o.busy = true
    lib.hideContext()
    walkTo(o, tool)
    if Session.officer ~= o then return end
    if not step(o, tool.id, 'select') then o.busy = false return end
    o.tool = tool
    Session.hud()
    waitFor(Util.duration(tool.select.dict, tool.select.anim), o, tool)
    o.busy = false
end

local function doMove(o, tool, move)
    o.busy = true
    if move.hold then
        local h = move.hold
        if not step(o, tool.id, 'move', move.id, 'intro') then o.busy = false return end
        local started = GetGameTimer()
        local intro = h.intro and Util.duration(move.dict, h.intro) or 0
        if not waitFor(intro, o, tool) then return end
        local lastTick = GetGameTimer()
        while still(o, tool) do
            local now = GetGameTimer()
            local held = IsDisabledControlPressed(0, move.control)
            local elapsed = now - started - intro
            if (not held and elapsed >= (h.min or 0)) or (h.max and elapsed >= h.max) then break end
            if now - lastTick >= 1000 then
                lastTick = now
                TriggerServerEvent('kd_tortur:tick', o.id)
            end
            Wait(0)
        end
        if not still(o, tool) then return end
        if not step(o, tool.id, 'move', move.id, 'outro') then o.busy = false return end
        if h.outro then waitFor(Util.duration(move.dict, h.outro), o, tool) end
    else
        if not step(o, tool.id, 'move', move.id) then o.busy = false return end
        waitFor(Util.duration(move.dict, move.anim), o, tool)
    end
    if still(o, tool) then o.busy = false end
end

local function putBack(o)
    local tool = o.tool
    if not tool or o.busy then return end
    o.busy = true
    if not step(o, tool.id, 'exit') then o.busy = false return end
    if tool.exit then waitFor(Util.duration(tool.exit.dict, tool.exit.anim), o, tool) end
    if Session.officer ~= o then return end
    o.tool = nil
    o.busy = false
    Session.hud()
end

-- server cleared our tool (flatline, revive ...)
function Session.toolCleared()
    local o = Session.officer
    if not o or not o.tool then return end
    o.tool = nil
    o.busy = false
    Session.hud()
end

function Session.release()
    local o = Session.officer
    if not o then return end
    if o.tool then return Util.notify(T.ToolBusy, 'error') end
    Session.error(lib.callback.await('kd_tortur:release', false, o.id))
end

function Session.toolMenu()
    local o = Session.officer
    if not o then return end
    local options = {}
    for _, tool in ipairs(Config.Tools) do
        local ok = Shared.allowed(tool, o.sess.flat)
        options[#options + 1] = {
            title = tool.label,
            icon = tool.icon,
            disabled = not ok or o.tool ~= nil,
            onSelect = function() CreateThread(function() Session.selectTool(tool) end) end,
        }
    end
    options[#options + 1] = {
        title = T.Release, icon = 'fa-solid fa-person-walking',
        disabled = o.tool ~= nil,
        onSelect = Session.release,
    }
    lib.registerContext({ id = 'kd_tortur_tools', title = T.Title, options = options })
    lib.showContext('kd_tortur_tools')
end

local function officerLoop(o)
    local nextKeep = 0
    while Session.officer == o do
        local l = live()
        if o.tool then
            Util.blockControls()
            if not o.busy then
                for _, move in ipairs(o.tool.moves or {}) do
                    if IsDisabledControlJustPressed(0, move.control) then
                        local tool = o.tool
                        CreateThread(function() doMove(o, tool, move) end)
                        break
                    end
                end
                if not o.busy and (IsDisabledControlJustPressed(0, Config.Keys.Exit.control) or IsDisabledControlJustPressed(0, Config.Keys.ExitAlt.control)) then
                    CreateThread(function() putBack(o) end)
                end
            end
        end
        -- keep the officer's and the test NPC's loops alive
        if l and GetGameTimer() > nextKeep then
            nextKeep = GetGameTimer() + 1000
            if o.tool and not o.busy then Scene.keep(l, cache.ped, 'player') end
            local ped, mine = Util.victimPed(o.sess)
            if ped and mine and o.sess.victim.net then Scene.keep(l, ped, 'victim') end
        end
        Wait(o.tool and 0 or 250)
    end
end

function Session.beginOfficer(stationId, sess)
    local o = { station = stationId, id = sess.id, sess = sess, tool = nil, busy = false }
    Session.officer = o
    Util.preload()
    Util.notify(T.Started, 'success')
    Session.hud()
    CreateThread(function() officerLoop(o) end)
end

local function releasePed(ped, stationId, kill)
    if not ped or not DoesEntityExist(ped) then return end
    ClearPedTasksImmediately(ped)
    SetEntityCollision(ped, true, true)
    FreezeEntityPosition(ped, false)
    local l = Stations.live[stationId]
    local st = Stations.list[stationId]
    local base = (l and l.chair and DoesEntityExist(l.chair)) and l.chair or nil
    local pos
    if base then
        local r = Config.ReleaseOffset
        pos = GetOffsetFromEntityInWorldCoords(base, r.x, r.y, r.z)
    elseif st then
        pos = st.coords + Util.rotate(Config.ReleaseOffset, st.heading)
    end
    if pos then
        SetEntityCoords(ped, pos.x, pos.y, pos.z + 0.5, false, false, false, false)
        if st then SetEntityHeading(ped, st.heading) end
    end
    if kill then SetEntityHealth(ped, 0) end
end

function Session.endOfficer(info)
    local o = Session.officer
    if not o then return end
    Session.officer = nil
    local ped, mine = Util.victimPed(o.sess)
    if ped and mine and o.sess.victim.net then
        releasePed(ped, o.station, info and info.kill)
    end
    ClearPedTasks(cache.ped)
    SetEntityCollision(cache.ped, true, true)
    lib.hideContext()
    Session.hud()
    if info and info.kill then
        Util.notify(T.Died, 'error')
    elseif info and info.reason == 'released' then
        Util.notify(T.ReleasedOfficer, 'inform')
    else
        Util.notify(T.Ended, 'inform')
    end
    Session.idle()
end

-- nothing left to animate here: free the anim dicts
function Session.idle()
    if Session.officer or Session.victim then return end
    for _, l in pairs(Stations.live) do
        if l.session then return end
    end
    Util.release()
end

---------------------------------------------------------------------
-- Victim
---------------------------------------------------------------------
local function victimLoop(v)
    local nextKeep = 0
    while Session.victim == v do
        Util.blockControls()
        DisableControlAction(0, 0, true)
        DisableControlAction(0, 26, true)
        if GetGameTimer() > nextKeep then
            nextKeep = GetGameTimer() + 1000
            local l = Stations.live[v.station]
            if l then Scene.keep(l, cache.ped, 'victim') end
        end
        Wait(0)
    end
end

function Session.beginVictim(stationId, sess)
    local ped = cache.ped
    local wasCuffed = false
    if Config.Restraint.OnSeat then
        local ok, res = pcall(Config.Restraint.OnSeat)
        wasCuffed = ok and res == true
    end
    if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
    FreezeEntityPosition(ped, false)
    local v = { station = stationId, id = sess.id, sess = sess, wasCuffed = wasCuffed }
    Session.victim = v
    Util.preload()
    Util.notify(T.Victim, 'warning')
    Session.hud()
    CreateThread(function() victimLoop(v) end)
end

function Session.endVictim(info)
    local v = Session.victim
    if not v then return end
    Session.victim = nil
    local kill = info and info.kill
    releasePed(cache.ped, v.station, false)
    if not kill and Config.Restraint.OnRelease then
        pcall(Config.Restraint.OnRelease, v.wasCuffed)
    end
    Session.hud()
    if kill then
        SetEntityHealth(cache.ped, 0)
        Util.notify(T.Died, 'error')
    else
        Util.notify(T.Released, 'inform')
    end
    Session.idle()
end

-- the server asks the person themselves whether they are restrained (a cheating officer can't skip it)
lib.callback.register('kd_tortur:checkRestrained', function()
    local ped = cache.ped
    if IsPedDeadOrDying(ped, true) then return 'dead' end
    if IsPedInAnyVehicle(ped, false) then return 'far' end
    if Session.victim then return 'busy' end
    if not Util.restrained(ped, cache.serverId) then return 'cuffs' end
    return 'ok'
end)

---------------------------------------------------------------------
-- Seating (officer side)
---------------------------------------------------------------------
-- nearest restrained player (or our test NPC) next to the chair
function Session.findVictim(st)
    local best, bestDist, victim = nil, Config.Distance.Target, nil
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= cache.playerId then
            local ped = GetPlayerPed(player)
            local d = #(GetEntityCoords(ped) - st.coords)
            local sid = GetPlayerServerId(player)
            if d < bestDist and not IsPedDeadOrDying(ped, true) and Util.restrained(ped, sid) then
                best, bestDist, victim = ped, d, { src = sid }
            end
        end
    end
    local npc = Admin and Admin.testPed and Admin.testPed()
    if npc then
        local d = #(GetEntityCoords(npc) - st.coords)
        if d < bestDist + 2.0 then victim = { net = PedToNet(npc) } end
    end
    return victim
end

function Session.seat(stationId)
    local st = Stations.list[stationId]
    if not st or Session.officer then return end
    local victim = Session.findVictim(st)
    if not victim then return Util.notify(T.NoTarget, 'error') end
    local res = lib.callback.await('kd_tortur:seat', false, stationId, victim)
    Session.error(res)
end
