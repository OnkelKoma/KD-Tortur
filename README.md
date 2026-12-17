<div align="center">

# 🪑 KD-Tortur

**The torture chair from the GTA V mission "By the Book", for FiveM.**

Strap someone to the chair, walk to the trolley and pick up the wrench, the jerry can, the croc clips or the pliers. Everyone nearby sees the same scene the mission uses. Push it too far and the heart stops, and you have seconds to grab the adrenaline.

![FiveM](https://img.shields.io/badge/FiveM-cerulean-f40552?style=flat-square)
![Lua](https://img.shields.io/badge/Lua-5.4-2C2D72?style=flat-square&logo=lua)
![OneSync](https://img.shields.io/badge/OneSync-required-1e1e1e?style=flat-square)
![QBox](https://img.shields.io/badge/QBox-supported-6c5ce7?style=flat-square)
![QBCore](https://img.shields.io/badge/QBCore-supported-d63031?style=flat-square)
![ESX](https://img.shields.io/badge/ESX-supported-0984e3?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)

</div>

---

## ✨ Features

- **The mission, 1:1.** Every animation, camera and particle effect is the game's own `missfbi3_*` content. The interrogator walks to the trolley, picks up the tool, uses it and puts it back, and the chair tips back during waterboarding.
- **The trolley** holds a car battery, croc clips, a jerry can, a rag, pliers, a syringe and a wrench. Their positions come from the mission's own animation. Only props the animation doesn't place use a fallback, with heights taken from the models so they lie on the trolley.
- **Only the tool in use moves.** The other tools stay where they lie on the trolley, and a tool put back is snapped to its spot.
- **Five tools:** wrench (three swings), waterboarding (hold to pour, kick), electricity (hold for both clamps, one clamp, spark), pliers (hold to pull a tooth, twist), and adrenaline.
- **Pulse and flatline** like the mission. Too much and the heart stops. Give adrenaline from the trolley before the timer runs out, or the person dies (configurable: `kill`, `revive` or `release`).
- **The mission's arm binds** on the wrists. Every clip moves them with the person, exactly like in the mission (or classic zip ties on the wrist bones). Police cuffs (`esx_policejob` / `qb-policejob`) come off in the chair and go back on afterwards.
- **Safe by design.** The server builds every scene from the config, so a client can only ask for steps that exist. The restraint check runs on the restrained person's own client, so a modded officer client can't skip it.
- **Mission camera** for the interrogator and the person in the chair (toggle with `C`).
- **Everyone nearby sees it**: the chair, the props in the hand and the animations, also players who walk in mid-scene.
- **Admin tools:** a placement preview with the trolley, a chair list (teleport, edit, delete), a **test mode** with a tied NPC, and an **in-game prop tuner**.
- **Map chairs** (`prop_torture_ch_01` in MLOs) work too and get a trolley next to them.
- **Per-chair jobs**, a Discord log, exports and events for other scripts.
- **Locales:** English and Danish included.

---

## 📦 Requirements

| Resource | |
|---|---|
| [ox_lib](https://github.com/overextended/ox_lib) | required |
| [ox_target](https://github.com/overextended/ox_target) | required |
| [oxmysql](https://github.com/overextended/oxmysql) | required |
| OneSync | required |
| `es_extended` / `qb-core` / `qbx_core` | one of them, detected automatically |
| `esx_policejob` / `qb-policejob` | optional (cuffs come off in the chair and go back on) |

---

## 🔧 Installation

1. Download the latest release and put the folder in your resources as `kd_tortur`.
2. Add it to `server.cfg` **after** its dependencies:
   ```cfg
   ensure ox_lib
   ensure ox_target
   ensure oxmysql
   ensure kd_tortur
   ```
3. Start the server. The `kd_tortur_stations` table is created automatically.
4. *(optional)* Discord log:
   ```cfg
   set kd_tortur_webhook "https://discord.com/api/webhooks/..."
   ```
5. *(optional)* Admins are the groups in `Config.AdminGroups` (ESX group, QB permission or ace), or anyone with the ace:
   ```cfg
   add_ace group.admin kd_tortur.admin allow
   ```

Chairs from the old `rrp-tortur` (`rrp_tortur_stations`) are imported on the first start.

---

## 🎮 How to use it

1. Cuff or zip-tie the person.
2. Go to the chair and choose **Put the person in the chair** (ox_target).
3. Go to the **trolley** and pick a tool, or use **Choose a tool** on the chair.
4. The keys are shown on the right side of the screen:

| Tool | Keys |
|---|---|
| Wrench | `E` hit · `A` left · `D` right |
| Water | hold `E` pour · `G` kick |
| Electricity | hold `E` both clamps · `A` / `D` one clamp · `G` spark |
| Pliers | hold `E` pull tooth · hold `G` twist |
| Adrenaline | `E` give adrenaline (flatline only) |

`X` or `Backspace` puts the tool back. **Release the person** on the chair ends the session.

The session stops if the interrogator walks more than `Config.Distance.Leave` away, if someone dies or disconnects, or after `Config.MaxSession`.

---

## 🛠️ Admin commands

| Command | What it does |
|---|---|
| `/torturadmin` | Menu: place a chair, list of chairs (teleport, edit, delete), test mode, prop tuner |
| `/torturplace` | Place a chair with a live preview of the chair **and** trolley. Scroll = rotate, ↑/↓ = height, `E` = place |
| `/torturdelete` | Delete the nearest chair |
| `/torturtest` | **Test mode:** a chair, trolley and tied NPC in front of you, ready to use. Run it again to remove it all |
| `/torturprops` | **Prop tuner:** move the trolley or any tool at a chair. Arrows = move, PgUp/PgDn = height, scroll = rotate (CTRL = pitch, ALT = roll), SHIFT = fine, `E` = done. **Save layout** applies it to every chair right away |
| `/torturzip` | *(test mode, `Config.ZipTies.Mode = 'bone'`)* tune the zip ties live. The config line is printed in F8 |

Each chair can have its own jobs (e.g. `police:0, sheriff:2`), otherwise `Config.Jobs` is used.

---

## ⚙️ Configuration

Everything is in [`config.lua`](config.lua), and all text is in [`locales/`](locales).

| Section | What it covers |
|---|---|
| `Tools` | Tools, keys, damage, effects, and which trolley props each tool picks up (`props`). Add new moves with any clip from the game |
| `Trolley` | Props, layout mode (`auto` / `mission` / `custom`) and the fallback layout |
| `ZipTies` | `'scene'` = the mission's arm binds (default), `'bone'` = zip ties on the wrist bones |
| `Restraint` | What counts as restrained, and `OnSeat` / `OnRelease` for other cuff scripts |
| `Vitals` | Pulse, flatline, time to give adrenaline, and what happens if it runs out |
| `Cinematic` | The mission camera |
| `WorldChairs` | Use chairs that are already on the map |

The layout saved with `/torturprops` is stored on the server (resource KVP), so updating the script never overwrites it. **Reset to default** in the tuner removes it.

---

## 🧩 For developers

```lua
-- server
exports.kd_tortur:IsInChair(src)          -- true while the player is in a chair
exports.kd_tortur:IsInterrogating(src)    -- true while the player is using the tools
exports.kd_tortur:GetSession(src)         -- { id, station, officer, victim, vitals, flat, tool } or nil
exports.kd_tortur:EndSession(src, reason) -- ends the player's session

AddEventHandler('kd_tortur:server:sessionStarted', function(sessionId, stationId, officerSrc, victimSrc) end)
AddEventHandler('kd_tortur:server:sessionEnded', function(sessionId, stationId, officerSrc, victimSrc, reason, died) end)
```

`victimSrc` is `nil` for the test NPC.

<details>
<summary>📁 File overview</summary>

```
config.lua          everything you can change
locales/            texts (da, en)
shared/shared.lua   builds the scenes from the config (server and client)
client/layout.lua   mission layout (chair -> scene origin -> trolley and tools) + fallback + saved layout
client/scene.lua    plays the scenes: chair, props, peds, camera, effects, zip ties
client/stations.lua spawns chairs and trolleys locally when you're close
client/session.lua  interrogator and person in the chair, HUD
client/target.lua   ox_target on chair and trolley
client/admin.lua    placement, admin menu, test mode
client/tuner.lua    in-game prop tuner
server/bridge.lua   ESX / QBCore / Qbox
server/main.lua     database, sessions, validation, commands
```
</details>

---

## What's new in 3.2.1

- Built-in update check: the server console and admins are told when a new version is out

## 📜 Changelog

**3.2.0**
- The wrist binds are now the mission's own arm binds (`p_arm_bind_cut_s`), moved by every scene's `_hand_l` / `_hand_r` clips. They no longer float above the wrists. The old bone zip ties are still there as `Config.ZipTies.Mode = 'bone'`.
- Fixed: a tool you put back could stay in the person's hand. The animated copy is now swapped for a fresh prop on the trolley.
- Fixed: pliers "twist" jumped straight into a mid-pull pose. It's now a hold move: intro, weak pull, and the no-tooth ending.
- Fixed: after waterboarding, the scene jumped from the "ready" pose back to idle. It now waits in `waterboard_ready_loop`, like the mission (new `after` option on hold moves).
- Every clip in the config was checked against the game's animation list.

**3.1.0**
- Fixed: a tool you put down could stay floating in the air when you picked up the next one. Only the props of the tool in use are animated now, and a returned tool is snapped back onto the trolley.
- Each tool lists the trolley props it uses (`props` in `Config.Tools`). This replaces `Config.Trolley.Animated`.
- Released for free under the MIT license.

---

## 📄 License

[MIT](LICENSE). Free to use, change and share. A link back is appreciated.

The game's own animations, models and particle effects belong to Rockstar Games. ox_lib, ox_target, oxmysql and the frameworks belong to their authors.

<div align="center">

Made by **Koma Development** · [komadev.dk](https://komadev.dk)

</div>
