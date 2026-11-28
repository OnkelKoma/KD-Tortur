Util = {}

local T = Config.Text
local clipCache = {}

function Util.debug(...)
    if Config.Debug then print('^5[kd_tortur]^7', ...) end
end

function Util.notify(description, kind)
    lib.notify({ title = T.Title, description = description, type = kind or 'inform' })
end

function Util.me()
    return cache.serverId
end

-- ox_lib throws when a dict/model is missing, so wrap it
function Util.dict(dict)
    if not dict then return false end
    if HasAnimDictLoaded(dict) then return true end
    if not DoesAnimDictExist(dict) then
        Util.debug('anim dict missing:', dict)
        return false
    end
    local ok = pcall(lib.requestAnimDict, dict, 5000)
    return ok and HasAnimDictLoaded(dict)
end

-- first model of a name / hash / list that exists in the game (cached)
local modelCache = {}
function Util.pick(model)
    if type(model) ~= 'table' then model = { model } end
    for _, m in ipairs(model) do
        local hash = type(m) == 'string' and joaat(m) or m
        local ok = modelCache[hash]
        if ok == nil then
            ok = IsModelInCdimage(hash) and IsModelValid(hash)
            modelCache[hash] = ok
            if not ok then Util.debug('model missing:', m) end
        end
        if ok then return hash end
    end
    return nil
end

function Util.model(model)
    local hash = Util.pick(model)
    if not hash then return nil end
    if HasModelLoaded(hash) then return hash end
    local ok = pcall(lib.requestModel, hash, 5000)
    return ok and HasModelLoaded(hash) and hash or nil
end

-- model bounds (min, max), loads the model if needed
function Util.dims(hash)
    if not hash or not Util.model(hash) then return vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0) end
    local mn, mx = GetModelDimensions(hash)
    return mn, mx
end

function Util.ptfx(asset)
    if HasNamedPtfxAssetLoaded(asset) then return true end
    local ok = pcall(lib.requestNamedPtfxAsset, asset, 5000)
    return ok and HasNamedPtfxAssetLoaded(asset)
end

-- true when the clip exists in a loaded dict
function Util.hasClip(dict, clip)
    local key = dict .. '/' .. clip
    local hit = clipCache[key]
    if hit ~= nil then return hit end
    if not Util.dict(dict) then return false end
    hit = GetAnimDuration(dict, clip) > 0.0
    clipCache[key] = hit
    return hit
end

-- length in ms of a scene clip (any actor works, they're the same length)
function Util.duration(dict, anim)
    if not Util.dict(dict) then return 0 end
    for _, suffix in ipairs({ '_victim', '_player', '_chair', '_cam' }) do
        local clip = anim .. suffix
        if Util.hasClip(dict, clip) then
            return math.floor(GetAnimDuration(dict, clip) * 1000)
        end
    end
    return 0
end

function Util.preload()
    CreateThread(function()
        for _, d in ipairs(Shared.dicts()) do Util.dict(d) end
    end)
end

-- free the anim dicts again once nothing here uses them
function Util.release()
    for _, d in ipairs(Shared.dicts()) do
        if HasAnimDictLoaded(d) then RemoveAnimDict(d) end
    end
end

function Util.rotate(v, deg)
    local r = math.rad(deg)
    local c, s = math.cos(r), math.sin(r)
    return vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z)
end

function Util.vec(t)
    if not t then return nil end
    return vec3((t.x or 0) + 0.0, (t.y or 0) + 0.0, (t.z or 0) + 0.0)
end

-- ped of a server id, if it's in scope
function Util.playerPed(serverId)
    if not serverId then return nil end
    if serverId == cache.serverId then return cache.ped end
    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    return ped ~= 0 and ped or nil
end

-- ped of the session victim (player or test NPC), and whether this client controls it
function Util.victimPed(sess)
    if not sess or not sess.victim then return nil, false end
    if sess.victim.src then
        local ped = Util.playerPed(sess.victim.src)
        return ped, sess.victim.src == cache.serverId
    end
    local net = sess.victim.net
    if net and NetworkDoesNetworkIdExist(net) then
        local ped = NetToPed(net)
        if ped and ped ~= 0 and DoesEntityExist(ped) then
            return ped, NetworkGetEntityOwner(ped) == cache.playerId
        end
    end
    return nil, false
end

function Util.isPlaying(ped, dict, clip)
    local r = IsEntityPlayingAnim(ped, dict, clip, 3)
    return r == true or r == 1
end

-- is this ped cuffed / zip-tied?
function Util.restrained(ped, serverId)
    local cfg = Config.Restraint
    if not cfg.Required then return true end
    if serverId then
        local state = Player(serverId).state
        for _, key in ipairs(cfg.StateBags or {}) do
            if state[key] then return true end
        end
    end
    for _, a in ipairs(cfg.Anims or {}) do
        if Util.isPlaying(ped, a[1], a[2]) then return true end
    end
    return IsPedCuffed(ped) == true or IsPedCuffed(ped) == 1
end

-- disable everything except camera look
local BLOCKED = { 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 36, 37, 38, 44, 45, 47, 73, 140, 141, 142, 143, 257, 263, 264 }
function Util.blockControls()
    for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end
    DisablePlayerFiring(cache.playerId, true)
end
