--[[
    KD-Tortur · Koma Development · komadev.dk
    Free and open source (MIT, see LICENSE).

    Everything you can change is in this file and in locales/*.lua.
    The Discord webhook is NOT here (clients can read this file). Set it in server.cfg:
        set kd_tortur_webhook "https://discord.com/api/webhooks/..."
]]

Config = {}

Config.Debug = false

-- 'da' or 'en' (add your own in locales/)
Config.Locale = 'da'

-- 'auto' | 'esx' | 'qb' | 'qbx'
Config.Framework = 'auto'

---------------------------------------------------------------------
-- Access
---------------------------------------------------------------------
-- Who may use a chair. nil = everyone. Otherwise job -> minimum grade, e.g. { police = 0, sheriff = 2 }
-- Each placed chair can have its own jobs (set when an admin places it).
Config.Jobs = nil

-- Admins: framework groups below (ESX group / QB permission), or the ace 'kd_tortur.admin'
Config.AdminGroups = { admin = true, superadmin = true, god = true }

Config.Commands = {
    Admin   = 'torturadmin',  -- admin menu (place, list, teleport, edit, delete, test, props)
    Place   = 'torturplace',  -- place a new chair with trolley
    Delete  = 'torturdelete', -- delete the nearest chair
    Test    = 'torturtest',   -- spawn chair + trolley + a tied NPC in front of you (run again to remove)
    Props   = 'torturprops',  -- move the trolley and its tools in-game and save the layout for every chair
    ZipTune = 'torturzip',    -- tune the zip ties on the test NPC live (test mode only)
}

---------------------------------------------------------------------
-- Distances and times
---------------------------------------------------------------------
Config.Distance = {
    Stream   = 50.0, -- chair and trolley are spawned locally within this distance
    Interact = 2.0,  -- ox_target distance
    Target   = 3.0,  -- the restrained person must be this close to the chair
    Leave    = 10.0, -- the session stops if the interrogator walks further away
}

Config.MaxSession = 20 * 60 -- seconds before a session stops by itself

-- Where the person stands when released (relative to the chair)
Config.ReleaseOffset = vec3(0.0, 1.0, 0.0)

-- The interrogator walks to the trolley and picks up the tool, like Trevor does in the mission
Config.WalkToTool = true

-- Anim flags for TaskPlayAnimAdvanced (scene-positioned, replicated to other players)
-- 1/2 loop/hold + 8 + 512 no collision + 1024 override physics + 2048 no gravity + 4096 initial offset
Config.AnimFlags = { loop = 7689, once = 7690 }

---------------------------------------------------------------------
-- Chair and trolley
---------------------------------------------------------------------
-- A model can be a list: the first one that exists in the game is used.
Config.Chair = { model = { 'prop_torture_ch_01' } }

-- Also use chairs that are already on the map (MLOs etc). A trolley is spawned next to them.
Config.WorldChairs = {
    Enabled = true,
    Models = { `prop_torture_ch_01` },
    Trolley = true,
}

--[[
    The trolley with battery, croc clips, jerry can, rag, pliers, syringe and wrench.

    Mode:
      'auto'    = mission layout from the game's own animation, and the fallback for anything it doesn't have (recommended)
      'mission' = mission layout only (props the animation doesn't place are left out)
      'custom'  = only the fallback layout below

    The keys are the role names the mission clips use (e.g. wrench_attack_mid_wrench), so the right
    prop is picked up from the trolley, animated in the hand and put back afterwards.

    Use /torturprops in-game to move any prop. The layout is saved on the server for every chair
    and overrides what's here. You don't have to edit this by hand.
]]
Config.Trolley = {
    Enabled = true,  -- default for new chairs (can be turned off per chair)
    Mode = 'auto',
    Dict = 'missfbi3_weapon_select_trolley',
    Layout = 'weapon_bench_wrench', -- clip set that holds the trolley's resting position

    Props = {
        trolley  = { model = { 'p_cs_trolley_01_s', 'prop_cs_trolley_01' }, collision = true },
        battery  = { model = { 'prop_car_battery_01' } },
        jerrycan = { model = { 'w_am_jerrycan', 'prop_jerrycan_01a' }, clips = { 'jerrycan', 'can' } },
        rag      = { model = { 'p_loose_rag_01_s', 'prop_rag_01' } },
        l_clip   = { model = { 'p_ld_crocclips01_s' }, clips = { 'l_clip', 'clip1' } },
        r_clip   = { model = { 'p_ld_crocclips02_s', 'p_ld_crocclips01_s' }, clips = { 'r_clip', 'clip2' } },
        pliers   = { model = { 'p_pliers_01_s' } },
        syringe  = { model = { 'p_syringe_01_s' } },
        wrench   = { model = { 'prop_cs_wrench', 'prop_tool_wrench' } },
    },

    --[[
        Fallback layout (used by 'custom', and by 'auto' for props the animation doesn't place).
        trolley = x, y, z, heading relative to the chair (x = right, y = forward).
        items   = x, y on the trolley's top (relative to the trolley), heading, optional z lift.
                  The height is worked out from the models so they lie ON the trolley, not in it.
    ]]
    Fallback = {
        trolley = vec4(1.15, 0.45, 0.0, 90.0),
        items = {
            battery  = { x = -0.22, y = 0.10, h = 0.0 },
            jerrycan = { x = 0.24,  y = 0.08, h = 90.0 },
            rag      = { x = 0.24,  y = -0.16, h = 20.0 },
            l_clip   = { x = -0.30, y = -0.12, h = 0.0 },
            r_clip   = { x = -0.16, y = -0.12, h = 0.0 },
            pliers   = { x = 0.02,  y = -0.16, h = 60.0 },
            syringe  = { x = 0.00,  y = 0.12, h = 90.0 },
            wrench   = { x = 0.04,  y = -0.02, h = 10.0 },
        },
    },
}

---------------------------------------------------------------------
-- Zip ties / cuffs
---------------------------------------------------------------------
-- Wrist binds while the person is in the chair.
--   'scene' = the mission's own arm binds (p_arm_bind_cut_s). Every mission clip moves them (the
--             _hand_l / _hand_r clips), so they sit on the wrists exactly like in the mission. Recommended.
--   'bone'  = zip ties attached to the wrist bones (Model / Left / Right below, tune with /torturzip
--             in test mode). Used automatically if the scene model doesn't exist.
Config.ZipTies = {
    Enabled = true,
    Mode = 'scene',
    SceneModel = { 'p_arm_bind_cut_s' },
    Model = { 'hei_prop_zip_tie_positioned', 'hei_prop_zip_tie_straight' },
    Left  = { bone = 18905, pos = vec3(-0.02, 0.0, 0.0), rot = vec3(0.0, 90.0, 0.0) },
    Right = { bone = 57005, pos = vec3(-0.02, 0.0, 0.0), rot = vec3(0.0, 90.0, 0.0) },
}

Config.Restraint = {
    Required = true, -- the person must be cuffed / zip-tied to be put in the chair (checked on the person's own client)

    -- State bags that count as "restrained" (if your cuff script sets one)
    StateBags = { 'isHandcuffed', 'handcuffed', 'cuffed', 'ziptied', 'isCuffed', 'ishandcuffed' },

    -- Animations that count as "restrained" (esx_policejob and qb-policejob use mp_arresting idle)
    Anims = {
        { 'mp_arresting', 'idle' },
        { 'anim@move_m@prisoner_cuffed', 'idle' },
    },

    -- Runs on the person when they are seated. Return whether they were cuffed.
    -- Default: takes the esx_policejob / qb-policejob cuffs off (the chair's zip ties take over),
    -- otherwise the cuff script would keep forcing its own animation.
    OnSeat = function()
        local ped = PlayerPedId()
        local playing = IsEntityPlayingAnim(ped, 'mp_arresting', 'idle', 3)
        local cuffed = playing == true or playing == 1
        if not cuffed then return false end
        if GetResourceState('esx_policejob') == 'started' then
            TriggerEvent('esx_policejob:unrestrain')
        elseif GetResourceState('qb-policejob') == 'started' then
            TriggerEvent('police:client:GetCuffed') -- toggles: uncuffs
        end
        return true
    end,

    -- Runs on the person when they are released. Default: the cuffs go back on.
    OnRelease = function(wasCuffed)
        if not wasCuffed then return end
        if GetResourceState('esx_policejob') == 'started' then
            TriggerEvent('esx_policejob:handcuff')
        elseif GetResourceState('qb-policejob') == 'started' then
            TriggerEvent('police:client:GetCuffed', GetPlayerServerId(PlayerId())) -- toggles: cuffs
        end
    end,
}

---------------------------------------------------------------------
-- Pulse / flatline (like the mission: too much and you need the adrenaline)
---------------------------------------------------------------------
Config.Vitals = {
    Enabled = true,
    Max = 100,
    Regen = 0.5,          -- per second when nothing happens
    RegenDelay = 4,       -- seconds after the last hit before regen
    FlatlineDelay = 2500, -- ms after a lethal hit before the heart stops (so the animation can play)
    ReviveTime = 45,      -- seconds to give adrenaline
    ReviveTo = 35,        -- pulse after adrenaline
    SyringeHeal = 25,     -- if the syringe may be used without a flatline
    OnFail = 'kill',      -- 'kill' (the person dies) | 'revive' (wakes up by themselves) | 'release' (session stops)
    Flatline = { dict = 'missfbi3_syringe', intro = 'flatline_intro', loop = 'flatline_loop' },
}

---------------------------------------------------------------------
-- Mission camera
---------------------------------------------------------------------
Config.Cinematic = {
    Enabled = true,
    Default = true,  -- on by default (toggle with the key)
    Key = 'C',       -- keybind (can be changed in FiveM keybinds)
    Loops = false,   -- also during idle loops (can feel locked)
}

---------------------------------------------------------------------
-- Animations
---------------------------------------------------------------------
-- The person sits in the chair between sequences
Config.Idle = { dict = 'missfbi3_wrench', anim = 'wrench_idle' }

-- Keys: control ID + label. https://docs.fivem.net/docs/game-references/controls/
Config.Keys = {
    Exit = { control = 73, label = 'X' },
    ExitAlt = { control = 177, label = 'BACKSPACE' },
}

--[[
    Tools. Every clip is the game's own from missfbi3_*.
    A clip name like 'wrench_attack_mid' becomes:
      _player (interrogator), _victim (person), _chair (the chair), _cam (mission camera),
      _<role> for trolley props (see Config.Trolley.Props), _facial for facial expressions.

    Labels come from the locale files (tool_<id> and move_<tool>_<move>). Set label = '...' here to override.

    props  = the trolley props this tool picks up (Config.Trolley.Props keys). Only these leave the
             trolley while the tool is in use, everything else stays where it lies.
    select = picking the tool up from the trolley
    idle   = loop with the tool in hand
    exit   = (optional) clip when putting the tool back
    moves  = actions. 'anim' plays once. 'hold' = intro -> loop while the key is held -> outro
             (-> 'after': the loop the tool waits in afterwards, default the tool's idle)
    fx     = particle effects (asset, name, on = role/'victim'/'player'/'chair', at = ms, every = ms)
]]
Config.Tools = {
    {
        id = 'wrench',
        icon = 'fa-solid fa-wrench',
        props = { 'wrench' },
        select = { dict = 'missfbi3_weapon_select', anim = 'weapon_select_wrench' },
        idle = { dict = 'missfbi3_wrench', anim = 'wrench_idle' },
        moves = {
            { id = 'mid',   key = 'E', control = 38, anim = 'wrench_attack_mid',   damage = 14,
              fx = { { asset = 'scr_fbi3', name = 'scr_fbi3_blood_mouth', on = 'victim', bone = 31086, offset = vec3(0.05, 0.08, 0.0), at = 1200, scale = 1.0 } } },
            { id = 'left',  key = 'A', control = 34, anim = 'wrench_attack_left',  damage = 10 },
            { id = 'right', key = 'D', control = 35, anim = 'wrench_attack_right', damage = 10 },
        },
    },
    {
        id = 'water',
        icon = 'fa-solid fa-droplet',
        props = { 'jerrycan', 'rag' },
        select = { dict = 'missfbi3_weapon_select', anim = 'weapon_select_waterboard' },
        idle = { dict = 'missfbi3_waterboard', anim = 'waterboard_idle' },
        exit = { dict = 'missfbi3_waterboard', anim = 'waterboard_outro' },
        moves = {
            { id = 'pour', key = 'E', control = 38, damagePerSecond = 5,
              hold = { intro = 'waterboard_ready_to_loop', loop = 'waterboard_loop', outro = 'waterboard_loop_to_ready', after = 'waterboard_ready_loop', min = 1500, max = 12000 },
              loopFx = { { asset = 'scr_fbi3', name = 'scr_fbi3_dirty_water_pour', on = 'jerrycan', offset = vec3(0.0, 0.0, 0.25), every = 450, scale = 1.0 } } },
            { id = 'kick', key = 'G', control = 47, anim = 'waterboard_kick', damage = 6 },
        },
    },
    {
        id = 'electro',
        icon = 'fa-solid fa-bolt',
        props = { 'l_clip', 'r_clip' },
        select = { dict = 'missfbi3_weapon_select', anim = 'weapon_select_electrocute' },
        idle = { dict = 'missfbi3_electrocute', anim = 'clamp_wait_loop' },
        moves = {
            { id = 'both', key = 'E', control = 38, damagePerSecond = 7,
              hold = { intro = 'electrocute_both_intro', loop = 'electrocute_both_loop', outro = 'electrocute_both_outro', min = 1500, max = 10000 },
              loopFx = {
                  { asset = 'scr_fbi3', name = 'scr_fbi3_elec_sparks', on = 'l_clip', every = 350, scale = 1.0 },
                  { asset = 'scr_fbi3', name = 'scr_fbi3_elec_sparks', on = 'r_clip', every = 350, scale = 1.0 },
              } },
            { id = 'left',  key = 'A', control = 34, anim = 'electrocute_left_intro',  damage = 9,
              fx = { { asset = 'scr_fbi3', name = 'scr_fbi3_elec_sparks', on = 'l_clip', at = 900, scale = 1.0 } } },
            { id = 'right', key = 'D', control = 35, anim = 'electrocute_right_intro', damage = 9,
              fx = { { asset = 'scr_fbi3', name = 'scr_fbi3_elec_sparks', on = 'r_clip', at = 900, scale = 1.0 } } },
            { id = 'spark', key = 'G', control = 47, anim = 'electrocute_spark',       damage = 0,
              fx = { { asset = 'scr_fbi3', name = 'scr_fbi3_elec_sparks', on = 'l_clip', at = 700, scale = 1.2 } } },
        },
    },
    {
        id = 'pliers',
        icon = 'fa-solid fa-tooth',
        props = { 'pliers' },
        select = { dict = 'missfbi3_weapon_select', anim = 'weapon_select_pliers' },
        idle = { dict = 'missfbi3_toothpull', anim = 'pull_tooth_idle' },
        moves = {
            { id = 'pull', key = 'E', control = 38, damagePerSecond = 4, damage = 12,
              hold = { intro = 'pull_tooth_intro', loop = 'pull_tooth_loop', outro = 'pull_tooth_outro', min = 2500, max = 10000 },
              outroFx = { { asset = 'scr_fbi3', name = 'scr_fbi3_blood_mouth', on = 'victim', bone = 31086, offset = vec3(0.05, 0.08, 0.0), at = 600, scale = 1.0 } } },
            { id = 'wiggle', key = 'G', control = 47, damagePerSecond = 2, damage = 4,
              hold = { intro = 'pull_tooth_intro', loop = 'pull_tooth_loop_weak', outro = 'pull_tooth_outro_b', min = 1500, max = 8000 } },
        },
    },
    {
        id = 'syringe',
        icon = 'fa-solid fa-syringe',
        props = {},               -- no scene clips: the syringe is attached to the hand (see attach)
        flatline = true,          -- can be used during a flatline
        requiresFlatline = true,  -- can ONLY be used during a flatline (like the mission)
        select = { dict = 'missfbi3_syringe', anim = 'weapon_select_syringe' },
        idle = { dict = 'missfbi3_syringe', anim = 'syringe_idle' },
        -- the syringe has no scene clips, so it sits in the hand (and is hidden on the trolley meanwhile)
        attach = { model = { 'p_syringe_01_s' }, bone = 57005, pos = vec3(0.12, 0.02, -0.03), rot = vec3(-80.0, 0.0, 0.0), hide = { 'syringe' } },
        moves = {
            { id = 'use', key = 'E', control = 38, anim = 'syringe_use', revive = true },
        },
    },
}

---------------------------------------------------------------------
-- Test mode
---------------------------------------------------------------------
Config.Test = {
    Enabled = true,          -- admins only. Turn off on live if you don't want it at all
    Model = `a_m_m_soucent_02`,
    Distance = 2.2,          -- how far in front of you the chair is spawned
    Coords = nil,            -- vec4(...) for a fixed spot, otherwise in front of you
}
