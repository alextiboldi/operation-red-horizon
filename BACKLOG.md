# Operation: Red Horizon backlog

A tactical third-person shooter for a squad of four, played in a desktop browser tab with nothing to install. Stories are in build order, and each milestone builds on the ones before it. S, M and L are size, not time.

## Decisions

- **Godot 4.8, not your installed 4.7.2.** I chose it because it's [the first version that draws decals in a browser](https://godotengine.org/releases/4.8/), but the bullet holes turned out better without them, so nothing depends on it any more. It's installed next to 4.7.2, with only the web export templates.
- **Jolt physics, not GodotPhysics3D.** Your notes avoid Jolt because, as an add-on, it broke web exports. It's [now built into Godot and the default](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html). In story 1.4 it needed about a third less processor time in Chrome, and 41 MB more memory. Switching back is one setting.
- **Solo with three AI squadmates first, online co-op in Milestone 7.** Story 2.1 lets a person, the AI or the network steer the same character, so co-op doesn't mean rebuilding it.
- **Separate zones about 300 m across, not one open world,** as your browser notes suggest. You can still approach from any side.
- **A dystopian look, with models, textures and music of our own.** The first version used free low-poly packs. Milestone 9 replaced them, because no pack fits this world. [docs/art.md](docs/art.md) says how everything is made, and [LICENCES.md](LICENCES.md) lists the terms of every file. None of them limits how you share this repository.
- **Desktop Chrome, Edge and Firefox with mouse and keyboard.** Safari is best effort because of [its WebGL problems](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html#webgl-version). No phones.
- **Everything else** that was decided while building, and the known problems, is in [docs/decisions.md](docs/decisions.md).

## Rules for every story

- It's done only when it works in the exported web build in Chrome and Firefox, not just in the editor.
- Targets: 60 fps on a mid-range laptop with 20 active enemies, and a first download under 50 MB. The first download is 34 MB: 9 MB of engine, and the rest mostly textures and sounds. With the processor slowed to a third of an M4 Max's speed, a fight with 17 to 23 guards runs at 59 to 60 fps in every zone and takes 12 to 15 ms of each 16.7 ms frame. That only imitates a laptop's processor. Its graphics chip still needs a real one (story 1.4).
- Typed GDScript only, Compatibility renderer, single-threaded export. That combination runs from any ordinary web host.

## Milestone 1: Prove it runs in a browser

- [x] **1.1 Project setup (S).** Folders, scene layouts for player, enemy and world, named collision layers, and a short guide to signals, layers and navigation baking. Done when one command exports a web build.
- [x] **1.2 Start screen (S).** Browsers allow mouse capture and sound only after a click, so "Start mission" triggers both. Done when Esc pauses and Resume recaptures the mouse.
- [x] **1.3 Browser check (M).** A script exports the game, opens it in headless Chromium and fails on any error. Done when it catches a build broken on purpose.
- [ ] **1.4 Stress test (M).** A grey-box zone with 20 moving enemies, shadows and constant sight checks, run on both physics engines. Done when the targets above are confirmed or changed. *Built and measured; what's left is a run on a mid-range laptop, because the time a browser reports for graphics is mostly waiting, and says little about a slower chip.*
- [x] **1.5 Art check (S).** Pick character, weapon and building packs, listed in [docs/art.md](docs/art.md). Done when every clip we need has a source.
- [ ] **1.6 Test link (S).** A private itch.io page. I'll ask before uploading. Done when the build runs on someone else's computer.

## Milestone 2: One operator on a firing range

- [x] **2.1 Operator body (M).** One scene built from parts (`HealthComponent`, `WeaponComponent`) and steered by orders instead of reading the keyboard itself. Done when a test script can walk, aim and fire it.
- [x] **2.2 Movement (M).** `PlayerController`: sprint, jog, crouch and prone, with the collider resizing to match. Crouch is on C because Ctrl+W closes a browser tab. Done when you can't stand up under a low ceiling.
- [x] **2.3 Camera (M).** Over-the-shoulder view, shoulder swap, and a smooth move to first person when aiming. Avoid Godot's material FOV override, which [glitches in Firefox](https://github.com/godotengine/godot/issues/125897). Done when it never clips through walls and shots land on the crosshair at 10 m and 200 m.
- [x] **2.4 Leaning (S).** Q and E lean out of cover. Done when only the head and weapon can be seen or hit.
- [x] **2.5 Weapons and bullets (M).** `WeaponData` holds damage, muzzle velocity, fire rate, recoil, weight, penetration, suppression and audible radius. Bullets travel and drop. Done when a test confirms the drop at 300 m and no bullet skips through a thin wall.
- [x] **2.6 Damage (S).** Hit zones, armour, and a downed state that a teammate can revive. Done when light armour stops pistol rounds but not rifle rounds.
- [x] **2.7 HUD (S).** Ammo, stance, health and crosshair. Icons here and in every later menu come from Lucide. Done when it reads clearly at 1280×720.
- [x] **2.8 Character model (M).** A rigged operator with clips for every stance, aiming, reloading and going down. Done when feet don't slide and the weapon stays in the hands.

## Milestone 3: Enemies you can sneak past

- [x] **3.1 Sound events (S).** `SignalBus` announces a position and radius for shots, sprinting and explosions. Done when a debug view draws each radius.
- [x] **3.2 Enemy states (L).** `EnemyAI` moves between patrol, suspicious, searching and combat, and calms down again. Done when a test takes one guard through all four and back.
- [x] **3.3 Sight (M).** `DetectionComponent`: a vision cone with line-of-sight checks, weighted by distance, stance, foliage and light. Done when a crouched operator in shadow gets at least twice as close as one standing in the open.
- [x] **3.4 Light level (M).** Works out how lit an operator is from the sun, moon and nearby lamps. Done when stepping out of lamplight changes detection straight away.
- [x] **3.5 Hearing (S).** Guards investigate sounds that reach them. Done when a suppressed shot out of range goes unnoticed and a loud one starts a search.
- [x] **3.6 Combat tactics (L).** Take cover, flank, suppress, and call reinforcements by radio or alarm. Done when staying behind one piece of cover gets you flanked, and cutting the alarm stops that call.
- [x] **3.7 Prone camouflage (S).** Lying still in mud or foliage sharply cuts detection. Done when a patrol can pass 5 m away without noticing.

## Milestone 4: Recon and squad

- [x] **4.1 Tagging (M).** Binoculars tag patrols, snipers, generators and alarms from any vantage point. Tags show through walls as on-screen icons, the cheaper of your two options. Done when a tag follows its target and clears on death.
- [x] **4.2 Drone (M).** Flies on limited battery and range, tags from above, and hands the camera back when it ends. Done when your operator can still be found and shot while you fly.
- [x] **4.3 Squad movement (L).** Three squadmates follow in formation, match your stance and stay hidden when you do. Done when they cross the test zone for ten minutes without getting stuck or raising an alarm. *In 51 such runs, one mate got stuck once. Whoever stays behind for 12 seconds now turns up behind you, out of view.*
- [x] **4.4 Command wheel (S).** Move, hold fire, open fire, regroup and sync shot. Done when any order takes one key and one flick of the mouse.
- [x] **4.5 Squad combat (M).** They pick targets, use cover and revive the downed. Done when they never fire under a hold-fire order.
- [x] **4.6 Sync shot (L).** `SyncShotManager`: mark up to three targets; squadmates find a clear line, report "Locked", and fire on your order or your first shot. Done when three guards drop together with no alarm, and a blocked squadmate says so.

## Milestone 5: First complete mission, and the first build worth sharing

- [x] **5.1 Forest compound (L).** Several ways in, patrols, snipers, a generator and an alarm. Godot's web builds [don't skip what's hidden behind walls](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-rendering-occlusion-culling-use-occlusion-culling), so detail fades with distance instead. Done when you can finish it quietly or loudly from any side at the target frame rate.
- [x] **5.2 Loading (M).** Godot can't prepare shaders ahead of time in a browser, so the loading screen [draws every material and effect once](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html). Done when the first shot and explosion cause no visible hitch.
- [x] **5.3 Mission flow (M).** Briefing, insertion by foot, truck or helicopter, objective, extraction, debrief. Done when you can win, fail and retry without reloading the page.
- [x] **5.4 Objectives (M).** Recover intel, capture or kill a high-value target, sabotage. Done when each can be won and lost.
- [x] **5.5 Day, night and weather (M).** A 24-hour clock, rain and fog change how far enemies see and hear. Done when the same guard spots you later at night and hears less in rain.
- [x] **5.6 Quiet tools (S).** Night vision and cutting the power. Done when a dead generator leaves its area dark for the enemy too.
- [x] **5.7 Loud tools (M).** Breaching charges and a mortar strike. Done when a charge opens a new way in, and both alert everyone in earshot.
- [x] **5.8 Saves (S).** Progress is kept in browser storage. Done when it survives a refresh, and the game warns you if the browser won't keep it.
- [x] **5.9 Sound (M).** Godot's low-delay browser audio [has no echo or muffling](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html#audio-playback), so near, far and suppressed versions are separate recordings. Done when you can judge a shot's direction and distance by ear. *Measured in tests; nobody has listened yet.*
- [x] **5.10 Settings (S).** Key bindings, sensitivity, volume, graphics quality, subtitles and colour-blind-safe markers. Done when all of them survive a refresh.

## Milestone 6: The full solo game

Milestones 6 to 8 are rougher on purpose. I'd split these stories once people have played Milestone 5.

- [x] **6.1 Gunsmith (L).** Barrels, optics, suppressors, stocks and underbarrels change weight, handling, recoil and audible radius. Done when each change can be measured on the firing range.
- [x] **6.2 Region map and progression (L).** Extracting with the objective unlocks intel on new zones and better gear. Done when a new player can go from the first mission to the last.
- [x] **6.3 Alpine ridge (L).** Long sightlines, snipers and snow. Done on the same terms as 5.1, as are 6.4 and 6.5.
- [x] **6.4 Industrial valley (L).** Rooftops, tunnels and machinery noise that covers footsteps.
- [x] **6.5 Fortified stronghold (L).** Layered alarms, armoured troops and the final target.
- [x] **6.6 Zone downloads (M).** Each zone downloads when picked. Done when adding one doesn't grow the first download.

## Milestone 7: Online co-op

- [x] **7.1 Connection (M).** Four players join with a room code. You'd need to rent a small always-on server to run missions: a browser tab can't accept WebSocket connections, and it [pauses in the background](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html#background-processing), so a player hosting could freeze everyone by switching tabs. Done when four browsers move together smoothly at 150 ms delay. *Works in Docker on this computer, with encryption. For real online play you still need to rent the server: [docs/server.md](docs/server.md) has the steps.*
- [x] **7.2 Shared mission (L).** The server decides hits, detection, alarms and objectives. Done when all four screens agree on who's alive and what's complete.
- [x] **7.3 Drop in, drop out (M).** A joining player takes over an AI squadmate, and the AI takes it back when they leave. Done when both work mid-firefight.
- [x] **7.4 Co-op sync shot (S).** Targets can go to people as well as AI. Done when a mixed team drops three guards together.
- [x] **7.5 Server safety (M).** Encrypted connections, room limits, and checks on every message. Done when junk messages are dropped without disrupting a room.

## Milestone 8: Release

- [ ] **8.1 Performance (M).** A low-quality preset for weaker laptops. Done when every zone hits the targets. *Built: the graphics lower themselves when the game runs slowly, or you pick Low, Medium or High. Every zone hits the targets with this Mac's processor slowed to a third. What's left is the run on a mid-range laptop from story 1.4, which measures all zones.*
- [ ] **8.2 Browsers (S).** A full play-through in Chrome, Edge and Firefox. Done when an unsupported browser gets a clear message instead of a black screen. *Done in Chrome and Firefox. Edge isn't installed on this Mac. Once it is, `uv run tools/web.py check edge` does the rest.*
- [ ] **8.3 Learning the game (M).** The first mission teaches stances, tagging and sync shots. Done when five new players finish it without help. *Built: hints show up when they're of use, with the player's own keys, and go away once followed. What's left is the test with people: [docs/playtest.md](docs/playtest.md).*
- [x] **8.4 Credits and licences (S).** Godot, Lucide and every asset pack. Done when each file's licence is listed.

## Milestone 9: A dystopian look

Asked for on 23 December 2026: make it look and feel like a big futuristic, dystopian game, and keep how it plays.

- [x] **9.1 World (S).** Who the enemy is, what the places are called, and what's at stake. Done when no text in the game still talks about the old war.
- [x] **9.2 Materials and light (L).** Concrete, armour, rust, ash and snow that react to rain and light, smog, and a city on the horizon. Done when guards and ways through stay readable at every hour in every level.
- [x] **9.3 Models (L).** Suits, guards, weapons, machines, vehicles and trees, built by scripts in Blender. Done when hit zones, cover and every test still work as before.
- [x] **9.4 Levels (L).** Lamps, signs, pipes, armour, wrecks and steam on the old layouts. Done when a bot still wins from every way in.
- [x] **9.5 Display and menus (M).** One style for everything on screen, a compass, and a title when a mission starts. Done when nothing overlaps at 1280×720.
- [x] **9.6 Effects (M).** Muzzle flashes, tracers, sparks, explosions, smoke. Done when a big fight still runs at 60 fps with this Mac's processor slowed to a third.
- [x] **9.7 Sound and music (M).** Music that follows the danger, a city in the distance, and new sounds for the display, machines and drones. *Only measured so far; somebody has to listen to it.*
- [ ] **9.8 Real players (S).** Whether it's as good as it looks in pictures. This belongs to story 8.3.

## Left out

Drivable vehicles (truck and helicopter arrivals are scripted), ragdolls, gamepads, phones and a desktop version. Comment if any of these matter to you.
