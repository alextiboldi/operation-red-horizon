# Setup guide

How the game is built, tested and extended. [art.md](art.md) covers models and sounds, and [server.md](server.md) the
server that people need to play together.

## Commands

You need Godot 4.8 with its web export templates, Google Chrome, and [uv](https://docs.astral.sh/uv/). The tool looks
for Godot at `/Applications/Godot_4.8.app`; set `GODOT` to use another copy. Install the Firefox that `check` drives
once:

```sh
PLAYWRIGHT_SKIP_BROWSER_GC=1 uv run --with playwright==1.66.1 playwright install firefox
```

| `uv run tools/web.py …` | What it does | Takes about |
| --- | --- | --- |
| `test` | Plays every test without a browser, or only the ones you name | 1.5 min |
| `check` | Exports, then plays the tests and the game itself in Chrome, Firefox and, if it's installed, Edge. Name browsers to pick: `chrome`, `edge`, `firefox` | 7 min |
| `serve` | Lets you play at http://localhost:8060, alone or in two windows together | |
| `build` | Exports to `build/web`, zips that for itch.io, and packs `build/server` | 10 s |
| `bake` | Works out again where people can walk in each level, and the simple shapes that props collide with | 20 s |
| `stress` | Measures a fight against everybody in every level, or in the ones you name | 2 min |
| `play` | Lets a bot lead the squad through every level from every way in, quietly by night and loudly by day, and through Foundry 9 with and without Red Horizon's drones | 15 min |
| `balance` | Lets the bot do that with the usual loadouts and seven other sets, and says where one fails that another wins with ease. Name levels or sets to pick | 60 min |
| `soak` | Walks a squad past patrols for ten minutes of game time, on six routes | 1 min |

A story is done only when `check` passes. After changing a level, run `bake`, `test` and `play`. Leave the computer alone
while `check` or `stress` runs, because both measure how fast things go.

`stress` slows this computer's processor down, but it can't slow the graphics chip. To measure another computer, open the
game there and choose **Stress test** on the start page.

## Folders

| Folder | What's in it |
| --- | --- |
| `autoload/` | `SignalBus`, and what stays between visits: `Settings` and `Progress` |
| `characters/` | What all people share: body, health, how visible they are, finding their way, shooting. Also their looks and clips |
| `player/` | The operator, the keyboard and mouse that steer one, camera, drone and binoculars |
| `enemy/`, `squad/` | What guards and squadmates decide, alone and as a group |
| `weapons/` | Weapons, bullets, and the gunsmith's parts |
| `world/` | Levels and what they're made of, weather and time of day, devices, blasts, sound, marks |
| `look/` | What surfaces look like: textures, shaders and materials that everything shares. [art.md](art.md) explains them |
| `mission/` | From picking a place on the map to the score at the end |
| `ui/` | HUD, menus, theme and Lucide icons |
| `net/`, `server/` | Playing together: rooms, what they send, and the lobby that starts them |
| `sounds/` | Every sound, made by `tools/make_sounds.py` |
| `web/` | The page around the game: loading bar, and what it tells browsers that can't play |
| `tests/` | Tests, which stay out of the players' build |
| `tools/`, `docs/`, `art/` | Not part of the game; Godot skips them |

`main.gd` leads from one screen to the next. The mouse decides whether a mission runs, because browsers take it back
on Esc without telling the game.

## People

Everyone is the same `Operator`, a body that does what it's told. What makes someone a guard, a squadmate or a player
is who gives the orders.

```text
Operator (CharacterBody3D)
├── CollisionShape3D           capsule, resized by stance
├── Body                       skeleton with hitboxes; Posture aims, plants feet and holds the weapon
├── Eye (Marker3D)             bullets, sight and the camera start here
├── HealthComponent
├── ExposureComponent          how easy they are to see
└── a WeaponComponent for each weapon, made from its WeaponData

guard.tscn    + Tag, DetectionComponent (eyes and ears), Pathfinder, Gunner, EnemyAI
              heavy.tscn, officer.tscn and sniper.tscn are guards with other settings
mate.tscn     + Pathfinder, Gunner, SquadMate
squad.tscn    a Leader and three Mates, all mate.tscn, + SyncShotManager
player.tscn   PlayerController with a CameraRig, steering one Operator
```

Everyone in the squad also has a `Drone`, and `is_along` says whether it's in their pack. It belongs to its operator, whoever
steers either of them, and follows orders as well: `fly()`, `steer()`, `look()`, `let_go()`, `watch()`, `come_home()`.
`Autopilot` finds its way home, and around every `Jammer`.

`Specialist` lists the four who go: what each is good at, what they usually carry and what they wear. A `Loadout` is what one
of them carries, in words that can be saved and sent, such as `rifle suppressor`, `pistol`, `drone 1`. `carry()` hands it to
an operator, whose `pack` then says how many of each thing are left.

There are two questions about what's between two points. `is_clear()` is for rounds: no wall. `sees_past()` is for eyes: no
wall, no smoke, and not blinded by a flash. Whoever adds a new kind of eye has to ask the second one.

An operator never reads the keyboard. A player, the AI or the network sets its orders, and they hold until someone
changes them:

| Order | Meaning |
| --- | --- |
| `move` | Which way to go, in the world. Length 1 is full speed. |
| `aim_at` | The point to look at and shoot at |
| `sprint`, `aiming`, `trigger`, `use`, `talk` | On or off |
| `only` | The one thing that `use` is about, or null for whatever is in reach |
| `lays` | Lay a charge on the ground |
| `treats` | Kneel and use a first aid kit |
| `alert` | Keep the weapon up without slowing down |
| `changes_battery` | Kneel and put a spare battery into the drone |
| `lean` | From -1, left, to 1, right |
| `carried_to` | Where it is, when another computer moves it |
| `take_stance()`, `reload()`, `equip()`, `rearm()`, `carry()`, `throw_at()` | Done once. `take_stance()` returns whether there was room, and `throw_at()` whether it gets there. |

- Guards go through `PATROL`, `SUSPICIOUS`, `SEARCHING` and `COMBAT` in `EnemyAI.gd`. A `Garrison` holds what they know
  together: who warns whom, alarms, flanking and reinforcements.
- Each `SquadMate` has a list of `Step`s: where to go, how fast, how to stand there, what to watch and when to shoot. With
  nothing on it, they follow somebody. `Squad` passes orders on and keeps the formation, `SyncShotManager.gd` handles
  marked guards, and `radio_calls.gd` decides what mates say about whom they find.
- What a mate does at the end of a step comes from what's there: `Usable.task_at()` finds the goal, alarm, generator or weak
  wall, and `place_for()` where to stand for it.
- `Planner` is the map that changes those lists, during a mission and in the briefing. `Route` finds out where on the way
  an enemy could see somebody, bit by bit.
- `Gunner` aims and takes cover for both sides. `Turns` spreads costly thinking over several physics ticks.

## A mission

```text
Stage                          everything a mission needs, without a player, screen or menu
├── Climate                    time of day and weather, and what they do to light, sight and hearing
├── Effects                    sounds, bullet marks, dust, flashes, explosions
├── Level                      ground, buildings, guards, goals
├── Squad, Mortar, Arrival
└── Mission                    watches the Objectives and the Extraction, and keeps the score
```

`Plan` says where, how and when to go. `Region` knows the places, their stories, and what each win opens and earns.
`Gunsmith` is the catalogue of weapons and of the parts in `weapons/parts/`. `Stock` counts what the squad owns, and has the
weights and prices, `Gear` deals it out into a `Loadout` for each of the four, and `ui/screens/loadout_screen.gd` is the page
for that.

A mission ends as `WON`, `LOST`, or `LEFT`, when the helicopter takes everyone home before the main goals are done. Its
`Report` lists what was achieved, and `Progress.earn()` pays for it.

The forest comes with the first download. Every other level is a pack in `zones/`, which `Stage` fetches when somebody
picks it.

### Adding a level

1. Write `world/levels/name.gd`, which extends `Level`, and a scene like the others. Pick the colours of its air, city
   and lamps in `_init()`, build the scenery in `_lay_out()`, and add guards, goals, ways in and the extraction in
   `_populate()`. `world/level.gd` has the pieces:
   `house()`, `tower()`, `fence()`, `guard()`, `goal()`, `way_in()` and so on. North is -z, east is +x. Where one place is
   above another, list the floors in `floors`, from the top down. The map gets a photo of each, with everything above that
   height cut off.
2. Call `await breathe()` between two pieces of work, and `await` the ones that take a while, such as `ground.build()`
   and `scatter()`. Browsers have one thread, so anything longer freezes the page.
3. Add the place to `mission/region.gd`, and its files to `exclude_filter` of the preset **Web** in
   `export_presets.cfg`. Props that only this level uses go to `world/props/name/`.
4. Run `uv run tools/web.py bake`, then `test`. `tests/test_levels.gd` checks that every goal can be reached from every
   way in, that guards calm down, and more.
5. Run `uv run tools/web.py play name`. It fails if a bot can't win from some way in.

Whatever people can use, such as a door charge, a switch or a first aid kit, is a `Usable`. Whatever can be tagged has a
`Taggable`. Machines that can be switched off or broken are a `Device`, and so are Red Horizon's drones (`Sentinel`).

## Sounds and effects

They go to whoever plays or shows them, by group, so a scene without them simply has none:

```gdscript
Sounds.play(self, &"rifle_near", at, decibels, loudest_within_m)   # somewhere in the world
Beeper.play(self, &"tag")                                          # in the player's ear
get_tree().call_group("holes", "add", at, normal)                  # "puffs" and "flashes" work the same way
SignalBus.sound_made.emit(at, radius, who)                         # what guards hear
```

The first two only make noise. Guards hear nothing but `sound_made`. A name such as `step_grass` picks one of
`step_grass_1.wav`, `step_grass_2.wav` and so on. Each kind of effect has a limit, because a browser drops frames when
it starts many sounds at once.

## Menus and settings

- A page is a `Screen` in `ui/screens/`, put together from the pieces in `ui/kit.gd` and styled by `ui/theme.tres`.
  Icons come from [Lucide](https://lucide.dev). A page has to fit into 1280×720.
- `Settings` and `Progress` are saved in the browser's storage. To keep something new, add a variable and its name to
  `_names()`.
- `autoload/pace.gd` lowers the graphics while they're set to **Automatic** and the game runs below 48 fps, and tries a
  step better in each mission.
- `ui/lessons.gd` holds the hints for new players. Each one goes away for good once the player has done it.

## Playing together

With friends, the mission runs in a `Room` on the server, which is the only one that decides anything. Each page has a
`Guest`, which builds the same `Stage` and shows what the room says happens there. Only the player's own operator moves
right away.

- `net/wire.gd` lists every message and what's in it. After changing one, raise `Wire.VERSION`, so that a page and a room
  that don't understand each other don't play together. A test fails until you do.
- `Roster` numbers everyone and everything that a room and its pages talk about. Give it whatever else can change in a
  level, or friends won't see it happen.
- Each page picks one of the four, which is its `number`. What everybody carries is settled when they leave
  (`_hand_out_gear()`), and nothing after that changes a weapon in anybody's hands.
- `Member` checks what a page says about its player: speed, reach, rate of fire and line of sight. A page only asks for a
  mark, and the room checks whether its player can see that.
- Anyone can change anyone's steps, and the last change counts. The room leaves out those where nobody can stand, and tells
  every page what's left. Each `Step` has a number, so a plan that arrives late doesn't bring back one that's done.
- `server/lobby.py` starts a room for each code. Its tests are in `server/test_lobby.py`, and `test` runs them as well.

## Tests

A test is a function named `test_…` in a `tests/test_….gd` script that extends `TestCase`. The tests play at the same time
in one empty world, each in its own lane 600 m from the next. So use `add_floor()`, `add_squad()`, `add_guard()` and the
like instead of world positions, and wait in game time with `wait()`.

- Mates and guards find their way on a map that all tests of a process share. If anybody walks in a test, give it ground of
  its own with `add_ground()`, or they may set off for the middle of the world.
- The keyboard is shared as well. A test that presses keys calls `take_the_keyboard()` first.
- Tests that pause the game, build levels or move the mouse have a process each: `test_flow.gd` clicks through the whole
  game (`FlowCase`), `test_planner.gd` works on the map, and `test_rooms.gd` and `test_together.gd` play with friends
  (`RoomCase`).
- `test_levels.gd` puts every level through the same tests.
- `check` also runs most of them in browsers with real input. When a test needs a key, it logs `please down key W`, and
  `web.py` presses it.
- Without a browser the tests run at 75 frames per second against 60 physics ticks, because bugs hide when the two keep
  step.

The bot that `play` runs is in `tests/play.gd`, which walks and shoots as the leader, and `tests/commander.gd`, which gives
the orders. Both only do what a player could. To see what it's thinking every five seconds, run one mission by hand:

```sh
godot --headless --path . --fixed-fps 60 res://tests/play.tscn -- valley TRUCK quiet 3 trace
```

The words are a level, a way in, `quiet` or `loud`, and a number that makes it a different run. After that, the name of a
set of loadouts (`PACKS` in `tests/play.gd`) hands those out, `blinded` keeps Red Horizon's drones on the ground, and
`follows` leaves the squad behind the leader without orders.

Debug builds have three more keys during a mission: F3 shows what guards see and how far sounds carry, F9 reaches the
main goals and pressed again wins at once, and F10 loses.

## Signals

- Inside a scene, call down and signal up: a parent calls its children's methods, and a child only emits signals.
- Connect in code, in `_ready()`, so the connection shows up in reviews and searches:
  `health.went_down.connect(_on_went_down)`.
- `SignalBus` is only for events that strangers care about: `sound_made` and `exploded`.

## Collision layers

The names are set in Project Settings, under Layer Names > 3D Physics. *Layer* is what a thing is. *Mask* is what it
looks for.

| Thing | Layer | Mask |
| --- | --- | --- |
| Ground, walls, machines, crates, tree trunks | 1 `world` | none |
| Operators | 2 `operators` | `world` |
| Guards | 3 `enemies` | `world` |
| Head, torso and limb areas, and the cases of machines | 4 `hitboxes` | none |
| Bushes and tall grass, which hide what's behind them | 5 `foliage` | none |
| Nothing yet | 6 `devices` | |
| Bushes, tall grass and mud, which hide whoever lies in them | 7 `camouflage` | none |
| Treetops, which hide people from drones and from nobody else | 8 `treetops` | none |
| Bullets, and rays that ask where one would land | n/a | `world`, `hitboxes`, `devices` |
| Rays that ask what someone sees | n/a | `world`, and `foliage` separately |

Characters don't block each other, so squadmates can't trap you in a doorway.

## Navigation

`uv run tools/web.py bake` works out where people can walk and saves it as `world/levels/name_ways.res`. The game never
does that itself, because a browser would freeze for seconds. The numbers are in `world/walkable.tres`: people keep
0.4 m from walls, are 1.8 m tall, climb 0.35 m, and walk up 40° at most. Only the biggest connected area is kept, so
nobody plans a way onto a roof. A test fails when the saved areas no longer match the level.
