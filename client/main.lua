local T = Config.Text

local function init()
    local data = lib.callback.await('kd_tortur:init', false)
    if not data then return end
    Admin.isAdmin = data.admin == true
    Layout.saved = Layout.decode(data.layout)
    Stations.setAll(data.stations)
end

CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(250) end
    init()
end)

---------------------------------------------------------------------
-- Stations
---------------------------------------------------------------------
-- sent once the server has loaded the database
RegisterNetEvent('kd_tortur:stations', function(list)
    Stations.setAll(list)
end)

-- trolley layout saved / reset with /torturprops
RegisterNetEvent('kd_tortur:layout', function(data)
    Layout.saved = Layout.decode(data)
    Stations.relayout()
end)

RegisterNetEvent('kd_tortur:station', function(st, removed)
    if removed then
        Stations.remove(st)
    else
        Stations.set(st)
    end
end)

---------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------
-- sess = nil means the session on this station ended. info = { kill = bool }
RegisterNetEvent('kd_tortur:session', function(stationId, sess, info)
    local live = Stations.live[stationId]

    if not sess then
        if live then
            Scene.reset(live)
            Scene.unbind(live)
            live.session = nil
        end
        if Session.officer and Session.officer.station == stationId then Session.endOfficer(info) end
        if Session.victim and Session.victim.station == stationId then Session.endVictim(info) end
        return
    end

    if not live and (sess.officer == cache.serverId or (sess.victim and sess.victim.src == cache.serverId)) then
        live = Stations.ensure(stationId)
    end
    if live then
        live.session = sess
        Scene.bind(live)
    end
    if sess.officer == cache.serverId and not Session.officer then
        Session.beginOfficer(stationId, sess)
    end
    if sess.victim and sess.victim.src == cache.serverId and not Session.victim then
        Session.beginVictim(stationId, sess)
    end
end)

RegisterNetEvent('kd_tortur:play', function(stationId, payload)
    local live = Stations.live[stationId]
    local o = Session.officer
    if o and o.station == stationId and o.tool and payload.tool ~= o.tool.id then
        Session.toolCleared()
    end
    if live and live.session then
        live.session.tool = payload.tool
        Scene.play(live, payload)
    end
end)

RegisterNetEvent('kd_tortur:vitals', function(stationId, vitals, flat, left, event)
    local s
    if Session.officer and Session.officer.station == stationId then s = Session.officer.sess end
    if Session.victim and Session.victim.station == stationId then s = Session.victim.sess end
    if not s then return end
    local wasFlat = s.flat
    s.vitals, s.flat = vitals, flat
    s.flatEnd = flat and (GetGameTimer() + (left or 0) * 1000) or nil
    if flat and not wasFlat then
        Util.notify(T.FlatlineNotify, 'error')
    elseif event == 'revived' then
        Util.notify(T.Revived, 'success')
    elseif event == 'selfrevive' then
        Util.notify(T.SelfRevived, 'inform')
    end
    Session.hud()
end)

---------------------------------------------------------------------
-- Cinematic camera toggle
---------------------------------------------------------------------
if Config.Cinematic.Enabled then
    lib.addKeybind({
        name = 'kd_tortur_cam',
        description = T.CamKey,
        defaultKey = Config.Cinematic.Key,
        onPressed = function()
            if Session.officer or Session.victim then Scene.toggleCinematic() end
        end,
    })
end

---------------------------------------------------------------------
-- Cleanup
---------------------------------------------------------------------
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if Session.victim then
        ClearPedTasksImmediately(cache.ped)
        SetEntityCollision(cache.ped, true, true)
        FreezeEntityPosition(cache.ped, false)
    end
    if Session.officer then
        ClearPedTasks(cache.ped)
        SetEntityCollision(cache.ped, true, true)
    end
    lib.hideTextUI()
    if Tuner then Tuner.stop(false) end
    for id in pairs(Stations.live) do Stations.despawn(id) end
end)
