--[[
    Mission layout.

    All FBI 3 torture clips share one scene origin. We ask the game where the chair sits in
    that scene (wrench_idle_chair), then work back from the placed chair to the origin. The
    trolley and every tool on it come from missfbi3_weapon_select_trolley at that origin, so
    everything ends up exactly where it is in the mission.

    Anything the animation doesn't place falls back to Config.Trolley.Fallback, with heights
    worked out from the model bounds so props lie on the trolley instead of inside it.
    Finally the layout saved in-game with /torturprops (Layout.saved) overrides single props.

    Saved / override poses are relative to the chair: pos in chair space (x right, y forward),
    rot = world rotation minus the chair heading.
]]

Layout = { saved = {} }

local cfg = Config.Trolley

-- scene origin + heading for a chair standing at pos/heading
function Layout.origin(pos, heading)
    local dict, clip = Config.Idle.dict, Config.Idle.anim .. '_chair'
    if Util.hasClip(dict, clip) then
        local off = GetAnimInitialOffsetPosition(dict, clip, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
        local rot = GetAnimInitialOffsetRotation(dict, clip, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2)
        local h = heading - rot.z
        return pos - Util.rotate(off, h), h
    end
    return pos, heading
end

-- chair-relative <-> world
function Layout.toWorld(rel, chairPos, chairHeading)
    return {
        pos = chairPos + Util.rotate(rel.pos, chairHeading),
        rot = vec3(rel.rot.x, rel.rot.y, rel.rot.z + chairHeading),
    }
end

function Layout.toRel(pose, chairPos, chairHeading)
    return {
        pos = Util.rotate(pose.pos - chairPos, -chairHeading),
        rot = vec3(pose.rot.x, pose.rot.y, (pose.rot.z - chairHeading) % 360.0),
    }
end

local function missionPose(key, origin, h)
    local prop = cfg.Props[key]
    for _, role in ipairs(prop.clips or { key }) do
        local clip = cfg.Layout .. '_' .. role
        if Util.hasClip(cfg.Dict, clip) then
            return {
                pos = GetAnimInitialOffsetPosition(cfg.Dict, clip, origin.x, origin.y, origin.z, 0.0, 0.0, h, 0.0, 2),
                rot = GetAnimInitialOffsetRotation(cfg.Dict, clip, origin.x, origin.y, origin.z, 0.0, 0.0, h, 0.0, 2),
            }
        end
    end
end

-- top of the trolley in its own space (z), from the model bounds
local function trolleyTop()
    local hash = Util.pick(cfg.Props.trolley.model)
    if not hash then return 0.85 end
    local _, mx = Util.dims(hash)
    return mx.z > 0.1 and mx.z or 0.85
end

local function fallbackTrolley(chairPos, chairHeading)
    local t = cfg.Fallback.trolley
    return Layout.toWorld({ pos = vec3(t.x, t.y, t.z), rot = vec3(0.0, 0.0, t.w) }, chairPos, chairHeading)
end

local function fallbackItem(key, trolley)
    local item = cfg.Fallback.items[key]
    if not item or not trolley then return nil end
    local hash = Util.pick(cfg.Props[key].model)
    local mn, mx = Util.dims(hash)
    local z = trolleyTop() - mn.z + 0.005 + (item.z or 0.0)
    local th = trolley.rot.z

    -- keep the prop inside the trolley's top (half its own size from every edge)
    local x, y = item.x, item.y
    local tmn, tmx = Util.dims(Util.pick(cfg.Props.trolley.model))
    if tmx.x - tmn.x > 0.2 and tmx.y - tmn.y > 0.2 then
        local half = math.max(mx.x - mn.x, mx.y - mn.y) * 0.5
        local function clamp(v, lo, hi)
            if lo > hi then return (lo + hi) * 0.5 end
            return math.max(lo, math.min(hi, v))
        end
        x = clamp(x, tmn.x + half + 0.03, tmx.x - half - 0.03)
        y = clamp(y, tmn.y + half + 0.03, tmx.y - half - 0.03)
    end

    return {
        pos = trolley.pos + Util.rotate(vec3(x, y, z), th),
        rot = vec3(item.rx or 0.0, item.ry or 0.0, th + (item.h or 0.0)),
    }
end

-- does a pose put the prop on the trolley's top surface? (inside the footprint, resting on the top)
function Layout.onTrolley(key, p, trolley)
    local tmn, tmx = Util.dims(Util.pick(cfg.Props.trolley.model))
    local imn, imx = Util.dims(Util.pick(cfg.Props[key].model))
    if tmx.z <= 0.1 then return true end -- no bounds, nothing to compare with

    local rel = Util.rotate(p.pos - trolley.pos, -trolley.rot.z)
    local edge = 0.08
    if rel.x < tmn.x - edge or rel.x > tmx.x + edge or rel.y < tmn.y - edge or rel.y > tmx.y + edge then
        return false
    end

    local tilt = math.max(math.abs(p.rot.x % 360.0 - (p.rot.x % 360.0 > 180.0 and 360.0 or 0.0)),
                          math.abs(p.rot.y % 360.0 - (p.rot.y % 360.0 > 180.0 and 360.0 or 0.0)))
    local top = tmx.z
    if tilt < 30.0 then
        -- upright: the bottom of the model should touch the top
        return math.abs(rel.z + imn.z - top) <= 0.10
    end
    -- tilted / lying on its side: the centre must be within the model's size above the top
    local size = math.max(imx.x - imn.x, imx.y - imn.y, imx.z - imn.z)
    return rel.z >= top - 0.05 and rel.z <= top + size * 0.6 + 0.05
end

-- world pose of each trolley prop: { [key] = { pos = vec3, rot = vec3, source = 'mission'|'fallback'|'saved' } }
function Layout.bench(origin, h, chairPos, chairHeading)
    local poses = {}
    local mode = cfg.Mode
    local useMission = mode ~= 'custom' and Util.dict(cfg.Dict)

    if useMission then
        for key in pairs(cfg.Props) do
            local p = missionPose(key, origin, h)
            if p then p.source = 'mission'; poses[key] = p end
        end
    end

    if mode ~= 'mission' then
        if not poses.trolley then
            poses.trolley = fallbackTrolley(chairPos, chairHeading)
            poses.trolley.source = 'fallback'
        end
        -- 'auto': a mission pose only counts when the prop really lies on the trolley top.
        -- (Some props, like the weapon-model jerry can, have another pivot than the mission prop and float.)
        if mode == 'auto' then
            for key, p in pairs(poses) do
                if key ~= 'trolley' and p.source == 'mission' and not Layout.onTrolley(key, p, poses.trolley) then
                    Util.debug(('mission pose for %s is off the trolley, using fallback'):format(key))
                    poses[key] = nil
                end
            end
        end
        for key in pairs(cfg.Props) do
            if not poses[key] then
                local p = fallbackItem(key, poses.trolley)
                if p then p.source = 'fallback'; poses[key] = p end
            end
        end
    end

    -- saved in-game layout. Moving the trolley moves the props that weren't saved on their own.
    local saved = Layout.saved or {}
    local st = saved.trolley and poses.trolley
    if st then
        local from = poses.trolley
        local to = Layout.toWorld(saved.trolley, chairPos, chairHeading)
        local dh = to.rot.z - from.rot.z
        for key, p in pairs(poses) do
            if key ~= 'trolley' and not saved[key] then
                p.pos = to.pos + Util.rotate(p.pos - from.pos, dh)
                p.rot = vec3(p.rot.x, p.rot.y, p.rot.z + dh)
            end
        end
        to.source = 'saved'
        poses.trolley = to
    end
    for key, rel in pairs(saved) do
        if key ~= 'trolley' and cfg.Props[key] then
            local p = Layout.toWorld(rel, chairPos, chairHeading)
            p.source = 'saved'
            poses[key] = p
        end
    end

    return poses
end

-- everything at once, used by stations and the placement preview
function Layout.compute(pos, heading)
    local origin, h = Layout.origin(pos, heading)
    return origin, h, Layout.bench(origin, h, pos, heading)
end

-- keep stored layouts as plain tables (vectors don't survive json)
function Layout.decode(data)
    local out = {}
    for key, rel in pairs(type(data) == 'table' and data or {}) do
        if type(rel) == 'table' and rel.pos and rel.rot then
            out[key] = { pos = Util.vec(rel.pos), rot = Util.vec(rel.rot) }
        end
    end
    return out
end

function Layout.encode(data)
    local out = {}
    for key, rel in pairs(data) do
        out[key] = {
            pos = { x = rel.pos.x, y = rel.pos.y, z = rel.pos.z },
            rot = { x = rel.rot.x, y = rel.rot.y, z = rel.rot.z },
        }
    end
    return out
end
