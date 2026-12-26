# Look, models, clips and sounds

What the game looks like, where everything in it comes from, and how to add more. Everything taken from elsewhere is free
to use, change and share, most of it as [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
[LICENCES.md](../LICENCES.md) says so for each file, and a test fails when one is missing there.

## The look

A company called Red Horizon sells the city its light. The city lies in smog, and what's left of the land around it is ash,
dead trees and rust. A few rules keep all of it together:

- **Air you can see.** Every level has its own colour of smog and its own skyline: `haze`, `zenith`, `city`, `smog` and
  `skyline` in its script. By day the sun hardly gets through, and at night the city lights up the smog from below.
- **Red is theirs, pale cyan is yours.** Their half sun hangs wherever they're in charge, and their signs, lamps and
  visors glow red or orange. The squad's gear and the display glow in cyan. Yellow and black stripes mean danger.
- **Light you can see.** Lamps on posts and Red Horizon's drones have a beam (`Lamp.shine()`). A drone only sees what's in
  its beam, so what it shows has to be true.
- **Nothing is new.** Edges are chipped, walls are streaked, and dirt collects near the ground.
- **Dark, but never black.** Guards, cover and ways through have to be readable without night vision, or stealth turns into
  luck. People get a little light of their own for that (`rim` in `look/kit.gdshaderinc`).
- **The same shapes everywhere.** Two cut corners, a thin edge and a short red mark: panels in the menus (`ui/casing.gd`)
  look like the plates on walls and suits.

## Made in Blender

Models, textures and skylines are all built by scripts in `tools/blender/`, so everything can be changed and built again.

| Script | What it makes |
| --- | --- |
| `textures.py` | `look/kit_*` for everything built, `look/land_*` for the ground, and the grain, leaves and effects |
| `props.py` | Machines, vehicles, crates, signs: most of `world/props/` |
| `plants.py` | Trees, bushes, logs and rocks, with ash or snow on them |
| `weapons.py` | Weapons and their parts |
| `people.py` | The squad and the guards, and what Ash, Kite and Vega wear on top |
| `skyline.py` | The four cities on the horizon, in `look/skyline.webp` |
| `kit.py` | What the others share: shapes with round edges, paint, baked shade, and writing the file |

They need [Blender](https://www.blender.org/download/) 5.3 and run without its window. Names after `--` are what to build,
and without any it's everything:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/props.py -- crate_1 barrel
```

Claude can also run them in a Blender window and look at the result, through the
[MCP server](https://github.com/ahujasid/mcp-for-blender) in `.mcp.json`. Blender has to be open for that, with its add-on
switched on. The weapons, drones and people were last gone over that way.

Look at every new model up close, from below too. Two things go wrong easily: a lamp or a sign that sits inside the plate
it belongs on, so nobody ever sees it, and a part that touches nothing and hangs in the air.

### How a surface gets its look

Models have no textures of their own, which keeps the download small. Each corner has a colour, which is its paint, and in
place of its opacity a number that says what it's made of: concrete, plate, tread, cloth and so on, one of ten layers in
`look/kit_paint.webp` and `look/kit_relief.webp`. `look/kit.gdshaderinc` puts paint, wear, rain and snow together, and
`look/land.gdshader` does the same for the ground.

The server never shows anything, so its package leaves out what's in `look/` (`customized_files` in `export_presets.cfg`).
Otherwise every room would keep 200 MB of textures in memory.

Browsers can't have most of Godot's lighting, such as captured reflections. Instead, `world/climate_view.gd` works out a few
colours for the hour and the weather, and `look/look.gdshaderinc` turns them into light and reflections on every surface.

Thermal sights and cameras draw the same world in grey. `shows_warmth` in `world/climate_view.gd` tells every shader, bushes
and smoke disappear, and whatever has a material with `warmth` glows: people do, and so does the plate at the firing range.

## Clips and what else is borrowed

| Need | From | Notes |
| --- | --- | --- |
| Skeleton | Quaternius [Ultimate Modular Men](https://quaternius.com/packs/ultimatemodularcharacters.html) | Every suit is built around the bones of its SWAT character, so clips and hit zones fit |
| Animation | [Mesh2Motion](https://github.com/Mesh2Motion/mesh2motion-app) | 250 clips. The ones we use are listed below. |
| Lettering | [Barlow Condensed](https://github.com/jpt/barlow) and [Chakra Petch](https://github.com/m4rc1e/Chakra-Petch) | Their licences have to stay with them, like that of the [Lucide](https://lucide.dev) icons |

Houses, towers, fences and roads aren't models at all. `world/level.gd` and `world/solid.gd` put them together while a level
loads, which keeps the download small.

The first version of the game used Quaternius's packs for nearly everything. `tools/prepare_prop.py`,
`tools/prepare_weapon.py` and `tools/prepare_character.py` still turn one of those models into something the game can use, but
next to the new ones they look like toys.

### Clips

Twelve clips are in the game, in `characters/clips/`. The rest wait in `art/clips/`, which Godot skips, until a story
needs them. I played each one on the SWAT character in Chrome.

Clips only bring the walking, the falling and a relaxed upper body. Where the weapon points, code decides
(`characters/posture.gd`), because no clip can aim at a moving target. It also saves clips: one walk serves every
direction, with the legs turned the way they go.

| Need | How |
| --- | --- |
| Stand, walk, jog, sprint | `rifle_idle`, `rifle_walk`, `rifle_run`, `sprint` |
| Crouch | `crouch_idle` to stay put, and `rifle_walk` with the hips lowered in code to move |
| Prone | `pistol_prone`, and `crawl` to move |
| Aim, lean, recoil, hands on the weapon, steps while turning | Code |
| Reload | An animation in each weapon's scene moves the magazine, and the left hand follows it |
| Down, revived | `death_d`, then `laytoidle` to get up. The helper plays `fixing_kneeling`. |
| Hit, killed | `hit_chest`, `hit_head`, `death_b` |
| Suspicious guard | `walk_cautious`, `walk_stealth` |
| Radio call | `idle_talkingphone` |
| Sabotage and charges | `fixing_kneeling` |
| Grenade, breach, door, pick up | `grenade_throw`, `kick_breach`, `open_door`, `pick_up` |
| Riding in | `sitting_idle` |

`art/clips/` also has twelve clips that turned out not to be needed: crouched, sideways and backward walks, a turn,
someone asleep, and the rifle and pistol clips for aiming, firing and reloading.

## Adding a clip

1. Move it from `art/clips/` to `characters/clips/`.
2. In Godot's Import tab, set **Import As** to **Animation Library** and open **Advanced**.
3. Select the `Skeleton3D` and set **Retarget > Bone Map** to `characters/mesh2motion_bone_map.tres`.
4. Reimport, and add it to `CLIPS` in `characters/body.gd`. A clip that covers ground also needs its speed in
   `PACE`, or the feet slide.

Mesh2Motion's own files use a compression that Godot 4.8 can't read. To add a clip that isn't in
`art/clips/`, undo that first with [glTF Transform](https://gltf-transform.dev/cli):
`npx @gltf-transform/cli copy downloaded.glb clip_name.glb`.

## Adding a character

1. Add a function to `tools/blender/people.py`. `suit()` makes the body that bends, and everything else is a plate that
   follows one bone. List it in `LOOKS`.
2. Run the script with its name, such as `looks/guard`. It writes `characters/looks/name.glb`.
3. In Godot, select its `Skeleton3D` in the advanced import settings and set **Retarget > Bone Map** to
   `characters/quaternius_bone_map.tres`. Set **Import Script** to `look/paint.gd`.
4. Add it to `looks` in the guard's scene.

Everyone in the squad wears the same suit, with pieces on top that tell them apart from 30 m away: `looks/ash`,
`looks/kite` and `looks/vega`. `looks/vest` is the heavy vest. Such a piece is a look of its own without a body, which
`put_on()` hangs on the same bones. `squad/specialist.gd` says who wears what, and `test_nobody_looks_like_somebody_else`
compares outlines and lamps.

## Adding a prop

1. Add a function to `tools/blender/props.py` or `plants.py`. Everything is in metres, y is up, and forward is -z.
2. Run the script with its name, and set **Import Script** to `look/paint.gd` in Godot's Import tab.
3. Add a line for it to `world/props/sources.tsv`.
4. Run `uv run tools/web.py bake`, which makes the simple shape it collides with. Whatever people shouldn't walk over has to
   be at least 0.6 m high.
5. Place it in a level with `put("name", x, z, turn)`.

## Adding a sound

`tools/make_sounds.py` makes every file in `sounds/`, and lists them in `sounds/sources.tsv`. Some are recordings that it
cuts, cleans and evens out, and the rest it computes. Add a sound there, not by hand, so that all of them stay equally
loud. What it computes can be made again without the recordings:

```sh
uv run --script tools/make_sounds.py none music city
```

The music is computed, too. All of it is in D minor and goes round without a seam. In a mission, three recordings of the same
tempo play side by side, and `ui/score.gd` fades them in and out: one while all is calm, one while guards look for the squad,
and one in a fight.

## Adding a weapon

1. Add a function to `tools/blender/weapons.py`, with the magazine as a part of its own, and run the script with its name.
2. Copy `weapons/rifle.tscn`, swap its `Model`, and move the markers: `Muzzle`, `Sight` (where the eye goes),
   `RightHand` and `LeftHand` (the wrists). Then adjust the `reload` animation, which has to stay one second long.
3. Copy `weapons/rifle.tres`, point it to the new scene, and set the numbers. `weapons/weapon_data.gd` explains
   each of them.
4. List it in `weapons/gunsmith.gd` with the parts that fit. Drones and their modules are props, listed in `player/drone.gd`
   and `mission/stock.gd`. Its price goes to `PRICES` in `mission/stock.gd`, and if a new
   player has one, that goes to `AT_START`. If a win earns it instead, list it in `mission/region.gd`.
