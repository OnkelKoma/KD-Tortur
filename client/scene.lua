--[[
    Scene playback, run by every client near a station.

    - Chair and trolley props are local objects, animated with a local synchronized scene
      at the mission origin. Every client plays the same scene, so everyone sees it.
    - Peds are animated by the client that owns them with TaskPlayAnimAdvanced at the same
      origin. That is a normal anim task, so it replicates to other players.
]]

Scene = { cine = Config.Cinematic.Enabled and Config.Cinematic.Default }

local FLAGS = Config.AnimFlags

local function stopFx(live)
    for _, handle in ipairs(live.loopFx or {}) do
        StopParticleFxLooped(handle, false)
    end
    live.loopFx = {}
end

local function roleEntity(live, role)
    if role == 'chair' then return live.chair end
    if role == 'victim' then return (Util.victimPed(live.session)) end
    if role == 'player' then return live.session and Util.playerPed(live.session.officer) end
    return live.bench and live.bench[role]
end

local function spawnFx(live, fx)
    local ent = roleEntity(live, fx.on)
    if not ent or not DoesEntityExist(ent) then return end
    if not Util.ptfx(fx.asset) then return end
    local o = fx.offset or vec3(0.0, 0.0, 0.0)
    local r = fx.rot or vec3(0.0, 0.0, 0.0)
    UseParticleFxAsset(fx.asset)
    if fx.bone and IsEntityAPed(ent) then
        StartParticleFxNonLoopedOnPedBone(fx.name, ent, o.x, o.y, o.z, r.x, r.y, r.z, fx.bone, fx.scale or 1.0, false, false, false)
    else
        StartParticleFxNonLoopedOnEntity(fx.name, ent, o.x, o.y, o.z, r.x, r.y, r.z, fx.scale or 1.0, false, false, false)
    end
end

local function runFx(live, list, token)
    for _, fx in ipairs(list or {}) do
        CreateThread(function()
            if fx.at then Wait(fx.at) end
            while live.token == token do
                spawnFx(live, fx)
                if not fx.every then break end
                Wait(fx.every)
            end
        end)
    end
end

-- tools without scene clips (the syringe) sit in the officer's hand
local function attachTool(live, toolId)
    local tool = toolId and Shared.tool(toolId)
    local want = tool and tool.attach and toolId or nil
    if live.attachedTool == want then return end

    if live.attachedObj and DoesEntityExist(live.attachedObj) then DeleteEntity(live.attachedObj) end
    if live.attachedHide then
        for _, key in ipairs(live.attachedHide) do
            local ent = live.bench and live.bench[key]
            if ent and DoesEntityExist(ent) then SetEntityVisible(ent, true, false) end
        end
    end
    live.attachedObj, live.attachedHide, live.attachedTool = nil, nil, nil
    if not want then return end

    local ped = live.session and Util.playerPed(live.session.officer)
    if not ped then return end
    local a = tool.attach
    local model = Util.model(a.model)
    if not model then return end
    local c = GetEntityCoords(ped)
    local obj = CreateObject(model, c.x, c.y, c.z, false, false, false)
    SetEntityCollision(obj, false, false)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, a.bone), a.pos.x, a.pos.y, a.pos.z, a.rot.x, a.rot.y, a.rot.z, true, true, false, false, 2, true)
    SetModelAsNoLongerNeeded(model)
    for _, key in ipairs(a.hide or {}) do
        local ent = live.bench and live.bench[key]
        if ent and DoesEntityExist(ent) then SetEntityVisible(ent, false, false) end
    end
    live.attachedObj, live.attachedHide, live.attachedTool = obj, a.hide, want
end

local function involved(live)
    local s = live.session
    if not s then return false end
    if s.officer == cache.serverId then return true end
    return s.victim and s.victim.src == cache.serverId
end

local function camOff(live)
    if live.camOn then
        RenderScriptCams(false, true, 500, true, false)
        live.camOn = false
    end
    if live.cam then
        SetCamActive(live.cam, false)
    end
end

local function camera(live, scene, p)
    local clip = p.anim .. '_cam'
    local want = Config.Cinematic.Enabled and Scene.cine and involved(live)
        and (not p.loop or Config.Cinematic.Loops) and Util.hasClip(p.dict, clip)
    if not want then return camOff(live) end
    if not live.cam or not DoesCamExist(live.cam) then
        live.cam = CreateCam('DEFAULT_ANIMATED_CAMERA', false)
    end
    PlaySynchronizedCamAnim(live.cam, scene, clip, p.dict)
    SetCamActive(live.cam, true)
    if not live.camOn then
        RenderScriptCams(true, true, 400, true, false)
        live.camOn = true
    end
end

function Scene.ped(live, ped, p, who)
    local clip = p.anim .. '_' .. who
    if not Util.hasClip(p.dict, clip) then return false end
    local o, h = live.origin, live.heading
    TaskPlayAnimAdvanced(ped, p.dict, clip, o.x, o.y, o.z, 0.0, 0.0, h, 8.0, -8.0, -1, p.loop and FLAGS.loop or FLAGS.once, 0.0, 2, 0)
    local facial = clip .. '_facial'
    if Util.hasClip(p.dict, facial) then PlayFacialAnim(ped, facial, p.dict) end
    return true
end

function Scene.play(live, p)
    if not live or not p or not live.origin then return end
    live.token = (live.token or 0) + 1
    local token = live.token
    live.payload = p
    stopFx(live)
    if not Util.dict(p.dict) then return end

    local o, h = live.origin, live.heading
    local scene = CreateSynchronizedScene(o.x, o.y, o.z, 0.0, 0.0, h, 2)
    SetSynchronizedSceneLooped(scene, p.loop)
    SetSynchronizedSceneHoldLastFrame(scene, not p.loop)

    -- objects
    local used = {}
    local function anim(ent, role)
        if not ent or not DoesEntityExist(ent) then return end
        local clip = p.anim .. '_' .. role
        if not Util.hasClip(p.dict, clip) then return end
        FreezeEntityPosition(ent, false)
        PlaySynchronizedEntityAnim(ent, scene, clip, p.dict, 4.0, -4.0, 0, 1000.0)
        used[ent] = true
    end
    anim(live.chair, 'chair')
    -- the mission's arm binds: every clip has _hand_l / _hand_r. Hidden in a clip without them.
    for role, ent in pairs(live.binds or {}) do
        if DoesEntityExist(ent) then
            local has = Util.hasClip(p.dict, p.anim .. '_' .. role)
            SetEntityVisible(ent, has, false)
            if has then anim(ent, role) end
        end
    end
    -- only the props of the tool in use leave the trolley. The mission clips also move the other
    -- tools (to where they lie on the MISSION trolley), which left them floating next to ours.
    if p.officer then
        for _, role in ipairs(Shared.props(p.tool)) do
            anim(live.bench and live.bench[role], role)
        end
    end
    for ent in pairs(live.animated or {}) do
        if not used[ent] then Stations.rest(live, ent) end
    end
    live.animated = used
    if live.scene then DisposeSynchronizedScene(live.scene) end
    live.scene = scene

    -- peds
    local s = live.session
    if s then
        if s.officer == cache.serverId then
            if p.officer then
                live.officerAnimated = Scene.ped(live, cache.ped, p, 'player') or live.officerAnimated
            elseif live.officerAnimated then
                live.officerAnimated = false
                ClearPedTasks(cache.ped)
                SetEntityCollision(cache.ped, true, true)
            end
        end
        local vped, mine = Util.victimPed(s)
        if vped and mine then Scene.ped(live, vped, p, 'victim') end
    end

    attachTool(live, p.tool)
    camera(live, scene, p)

    if p.loop then
        for _, fx in ipairs(p.fx or {}) do
            if fx.looped then
                local ent = roleEntity(live, fx.on)
                if ent and Util.ptfx(fx.asset) then
                    local fo = fx.offset or vec3(0.0, 0.0, 0.0)
                    UseParticleFxAsset(fx.asset)
                    live.loopFx[#live.loopFx + 1] = StartParticleFxLoopedOnEntity(fx.name, ent, fo.x, fo.y, fo.z, 0.0, 0.0, 0.0, fx.scale or 1.0, false, false, false)
                end
            end
        end
    end
    runFx(live, p.fx, token)

    if p.chain then
        local ms = Util.duration(p.dict, p.anim)
        SetTimeout(math.max(0, ms - 100), function()
            if live.token == token and Stations.live[live.id] == live then
                Scene.play(live, p.chain)
            end
        end)
    end
end

-- put everything back to rest (session over)
function Scene.reset(live)
    live.token = (live.token or 0) + 1
    stopFx(live)
    camOff(live)
    attachTool(live, nil)
    if live.scene then DisposeSynchronizedScene(live.scene); live.scene = nil end
    for ent in pairs(live.animated or {}) do Stations.rest(live, ent) end
    live.animated = {}
    live.payload = nil
    if live.officerAnimated then
        live.officerAnimated = false
        ClearPedTasks(cache.ped)
        SetEntityCollision(cache.ped, true, true)
    end
end

function Scene.destroyCam(live)
    camOff(live)
    if live.cam and DoesCamExist(live.cam) then DestroyCam(live.cam, false) end
    live.cam = nil
end

-- keep a looping ped clip running (after ragdoll, cuff scripts etc.)
function Scene.keep(live, ped, who)
    local p = live.payload
    if not p or not p.loop then return end
    if who == 'player' and not p.officer then return end
    local clip = p.anim .. '_' .. who
    if Util.hasClip(p.dict, clip) and not Util.isPlaying(ped, p.dict, clip) then
        Scene.ped(live, ped, p, who)
    end
end

---------------------------------------------------------------------
-- Zip ties on the victim's wrists
---------------------------------------------------------------------
function Scene.unbind(live)
    for _, obj in ipairs(live.zips or {}) do
        if DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    live.zips, live.zipPed = nil, nil
    for _, obj in pairs(live.binds or {}) do
        if live.animated then live.animated[obj] = nil end
        if DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    live.binds = nil
end

-- 'scene' mode: two local arm binds that every mission clip moves (like the chair).
-- Returns false when the model doesn't exist (then the bone zip ties are used).
local function sceneBinds(live)
    if live.binds then
        local ok = true
        for _, obj in pairs(live.binds) do if not DoesEntityExist(obj) then ok = false end end
        if ok then return true end
        Scene.unbind(live)
    end
    local model = Util.model(Config.ZipTies.SceneModel)
    if not model or not live.origin then return false end
    local o, binds = live.origin, {}
    for _, role in ipairs({ 'hand_l', 'hand_r' }) do
        local obj = CreateObjectNoOffset(model, o.x, o.y, o.z, false, false, false)
        SetEntityCollision(obj, false, false)
        SetEntityVisible(obj, false, false)
        binds[role] = obj
    end
    SetModelAsNoLongerNeeded(model)
    live.binds = binds
    -- join the scene that is already running
    local p = live.payload
    if live.scene and p then
        for role, obj in pairs(binds) do
            local clip = p.anim .. '_' .. role
            if Util.hasClip(p.dict, clip) then
                FreezeEntityPosition(obj, false)
                PlaySynchronizedEntityAnim(obj, live.scene, clip, p.dict, 1000.0, -4.0, 0, 1000.0)
                SetEntityVisible(obj, true, false)
                live.animated = live.animated or {}
                live.animated[obj] = true
            end
        end
    end
    return true
end

function Scene.bind(live, force)
    local cfg = Config.ZipTies
    if not cfg.Enabled or not live.session then return end
    if cfg.Mode ~= 'bone' and sceneBinds(live) then return end
    local ped = Util.victimPed(live.session)
    if not ped then return Scene.unbind(live) end
    if live.zipPed == ped and not force then
        local ok = true
        for _, obj in ipairs(live.zips or {}) do
            if not DoesEntityExist(obj) or not IsEntityAttachedToEntity(obj, ped) then ok = false end
        end
        if ok then return end
    end
    Scene.unbind(live)
    local model = Util.model(cfg.Model)
    if not model then return end
    local zips = {}
    for _, side in ipairs({ cfg.Left, cfg.Right }) do
        local c = GetEntityCoords(ped)
        local obj = CreateObject(model, c.x, c.y, c.z, false, false, false)
        SetEntityCollision(obj, false, false)
        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, side.bone), side.pos.x, side.pos.y, side.pos.z, side.rot.x, side.rot.y, side.rot.z, true, true, false, false, 2, true)
        zips[#zips + 1] = obj
    end
    SetModelAsNoLongerNeeded(model)
    live.zips, live.zipPed = zips, ped
end

function Scene.toggleCinematic()
    Scene.cine = not Scene.cine
    Util.notify(Scene.cine and Config.Text.CamOn or Config.Text.CamOff, 'inform')
    if not Scene.cine then
        for _, live in pairs(Stations.live) do camOff(live) end
    end
end
