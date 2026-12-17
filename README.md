<div align="center">

# 📸 KD-Camera

**Real photos for FiveM. Every picture you take lands in your inventory as its own item, with its own thumbnail.**

Carry the big white news camera on your shoulder or a DSLR in your hands. Look through the viewfinder, zoom in, fire the flash and take the shot. Then hand the photo to someone, write on the back of it, or show it as evidence.

![FiveM](https://img.shields.io/badge/FiveM-cerulean-f40552?style=flat-square)
![Lua](https://img.shields.io/badge/Lua-5.4-2C2D72?style=flat-square&logo=lua)
![ox_inventory](https://img.shields.io/badge/ox__inventory-required-1e1e1e?style=flat-square)
![QBox](https://img.shields.io/badge/QBox-supported-6c5ce7?style=flat-square)
![QBCore](https://img.shields.io/badge/QBCore-supported-d63031?style=flat-square)
![ESX](https://img.shields.io/badge/ESX-supported-0984e3?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)

<img src="docs/images/photo_en.jpg" alt="The DSLR viewfinder with grid, focus points and the 'saved to inventory' card" width="820">

<sub>The DSLR viewfinder. The photo you just took slides into your inventory.</sub>

</div>

---

## ✨ Features

- **Every photo is an item.** It shows a thumbnail of the actual picture in ox_inventory, and you can give, drop, store or sell it like any other item.
- **Real screenshots, no extra resources.** The camera captures the game frame directly. You don't need screenshot-basic, and the viewfinder overlay is never in the picture.
- **No upload service.** Photos are stored in your own database. No Fivemanage, Imgur or Discord webhooks, and no API keys.
- **Two cameras included:**
  - **News camera:** the big white `prop_v_cam_01` on your shoulder, up to 20× zoom, with a broadcast viewfinder (safe areas, timecode, W/T zoom rocker, iris and focus).
  - **DSLR:** `prop_pap_camera_01` in the paparazzi pose, up to 10× zoom, with a photo viewfinder (focus points that hunt and lock, focal length in mm, shot counter).
- **Flash** with Auto/On/Off. It really lights up the scene in the photo, and **players nearby see the flash go off**. Auto fires at night and indoors.
- **Smooth zoom** with the scroll wheel, a rule-of-thirds grid on **H**, a shutter sound and a flash recharge whine.
- **Photo viewer.** Use a photo to see it as a print. **Write on the back** (the caption shows up in the item's description), or **show it to the nearest player**.
- **Prop and animation.** Walk around with the camera, then right click to look through it. Your character turns where you aim, so others see what you're shooting.
- **For other scripts:** server event `kd_camera:photoTaken` (news jobs, police evidence, paparazzi missions) and the state bag `Player(src).state.camera`.
- **Locales:** English and Danish included.

<div align="center">
<img src="docs/images/broadcast_en.jpg" alt="The broadcast viewfinder of the news camera" width="49%"> <img src="docs/images/viewer_en.jpg" alt="A photo opened from the inventory, with a handwritten caption" width="49%">
<br><sub>Left: the news camera's broadcast viewfinder. Right: a photo opened from the inventory.</sub>
</div>

---

## 📦 Requirements

| | |
|---|---|
| **Required** | [ox_inventory](https://github.com/overextended/ox_inventory) · [oxmysql](https://github.com/overextended/oxmysql) |
| **Frameworks** | ESX, QBCore and Qbox through ox_inventory. The photographer's character name is used automatically. |
| **Optional** | [ox_lib](https://github.com/overextended/ox_lib) (notifications) |

---

## 🚀 Installation

1. **Download** the [latest release](../../releases/latest) and extract it.
2. Rename the folder to `kd_camera` if needed and drop it into your `resources` folder.
3. Add it to your `server.cfg` **after** `oxmysql` and `ox_inventory`:
   ```cfg
   ensure kd_camera
   ```
4. Add the items to `ox_inventory/data/items.lua` (below) and copy `install/images/*.png` to `ox_inventory/web/images/`.
5. Restart the server. The database table is created on first start.

> [!NOTE]
> The resource folder must be named `kd_camera`, because the items call `kd_camera.useCamera` and `kd_camera.usePhoto`.

```lua
['camera'] = {
    label = 'News Camera',
    weight = 3500,
    stack = false,
    close = true,
    consume = 0,
    client = { export = 'kd_camera.useCamera' },
},

['camera_dslr'] = {
    label = 'DSLR Camera',
    weight = 1200,
    stack = false,
    close = true,
    consume = 0,
    client = { export = 'kd_camera.useCamera' },
},

['photo'] = {
    label = 'Photo',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    client = { export = 'kd_camera.usePhoto' },
},
```

---

## 🎮 Controls

| Action | Key |
|---|---|
| Use the camera item | carry it on your shoulder / in your hands |
| Look through the viewfinder / lower it | **Right mouse button** |
| Take a photo | **Left mouse button** |
| Zoom | **Scroll wheel** |
| Flash Auto / On / Off | **G** |
| Grid | **H** |
| Put the camera away | **X**, or use the item again |
| Look at a photo | use the photo item |

---

## ⚙️ Configuration

Everything is in [`config.lua`](config.lua).

```lua
Config.Locale = 'en'                 -- 'en' | 'da'

Config.Cameras = {
    camera = {
        style = 'broadcast',         -- 'broadcast' | 'photo'
        zoom = { 1.0, 20.0 },
        flash = true,
        prop = { model = `prop_v_cam_01`, bone = 28422, offset = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
        anim = { dict = 'missfinale_c2mcs_1', name = 'fin_c2_mcs_1_camman', flag = 49 },
    },
    -- add your own: a phone camera, a police evidence camera …
}

Config.Photo = {
    width    = 1280,                 -- saved resolution
    quality  = 0.85,                 -- JPEG quality
    thumb    = 192,                  -- inventory thumbnail width
    maxBytes = 900000,
    cooldown = 1.2,                  -- seconds between shots
}

Config.Flash = {
    default   = 'auto',              -- 'auto' | 'on' | 'off'
    range     = 22.0,
    intensity = 9.0,
    syncRange = 60.0,                -- other players within this range see your flash
    autoHours = { 20, 6 },
}
```

---

## 🔌 API

### Server event

```lua
-- Fired every time a photo is saved
AddEventHandler('kd_camera:photoTaken', function(src, photoId, coords, cameraItem)
    -- e.g. pay a news reporter, log evidence, finish a paparazzi mission
end)
```

### Client exports

```lua
exports.kd_camera:Toggle('camera_dslr')   -- take out / put away a camera
exports.kd_camera:IsHolding()
exports.kd_camera:IsViewing()             -- looking through the viewfinder
```

### State bag

```lua
Player(source).state.camera   -- false, or the camera item the player is carrying
```

### Photo item metadata

```lua
{ photo_id = 12, imageurl = 'data:image/jpeg;base64,…', by = 'Mads Holm', taken = 1795731660, street = 'Vinewood Blvd', caption = '' }
```

---

## 🧪 Structure

```
kd_camera/
├── client/      carrying, viewfinder camera, zoom, flash, photo viewer
├── server/      saves photos, gives items, captions, show-to-player, flash sync
├── locales/     da, en
├── web/         viewfinders, game-frame capture, print viewer (vanilla JS/CSS)
├── install/     item snippet + inventory images
└── config.lua
```

> **Tip:** open `web/index.html?preview=photo`, `?preview=broadcast` or `?preview=viewer` in your browser to preview the UI.

---

## ❓ FAQ

<details>
<summary><b>Where are the photos stored?</b></summary>

In the `kd_camera_photos` table, as JPEG (around 100–200 KB per photo at 1280 px). The item only carries a small thumbnail, so inventories stay light.
</details>

<details>
<summary><b>Do I need screenshot-basic?</b></summary>

No. KD-Camera reads the game frame itself inside its own UI.
</details>

<details>
<summary><b>Can I clean up old photos?</b></summary>

Photos are kept while the item might still exist somewhere. To clean up, delete old rows from `kd_camera_photos` (e.g. older than 60 days). Those photo items will then show "The photo no longer exists".
</details>

<details>
<summary><b>The camera sits wrong in the hand</b></summary>

Adjust `prop.offset` / `prop.rot` for that camera in `config.lua`. Different ped models can need small tweaks.
</details>

---

## 📝 License

[MIT](LICENSE). Use it, modify it, ship it. Credit is appreciated but not required.

<div align="center">

If you like it, a ⭐ on GitHub is much appreciated!

<sub>Made by <a href="https://komadev.dk">Koma Development</a> · <a href="https://discord.gg/komadev">discord.gg/komadev</a></sub>

</div>

## What's new in 1.0.1

- Built-in update check: the server console and admins are told when a new version is out
