# Operation: Red Horizon backlog 2: orders, loadouts and drones

This turns [docs/ideas.md](docs/ideas.md) into stories. It carries on where [BACKLOG.md](BACKLOG.md) stops. Since 24 December 2026 all of it is built, except for [18.5](#milestone-18-ready-for-players), which needs you and five people. How other games do it, what real operators carry, and all the numbers to start with are in [docs/research.md](docs/research.md). Stories are in build order, and each milestone builds on the ones before it. S, M and L are size, not time. Where a story says "today", it means before it was built.

Milestones 10 to 13 are the heart of your ideas: what the squad sees, the drone, orders for one person, and planning on the map. 14 and 15 add specialists, loadouts and money, 16 more guns, parts and drones, and 17 an enemy that adapts.

## Decisions

Tell me where you disagree. The ones about marks and the number of operators are yours, from 23 December 2026. What you put off is under [Later](#later).

- **Marks stay, as they do today.** Whoever you, a mate or a drone has seen once stays marked until they die, even behind walls and after the drone has left. *Your decision. Marks that fade can come [later](#later).*
- **Every operator has a place and an arrow:** where they stay, and which way they look and advance. All the orders in your notes are made of these two. Only "Regroup" brings people back to you.
- **Following is safe, being sent is a risk.** Guards hardly notice your mates today, and that stays for whoever follows you. Whoever you send somewhere is as easy to see as you'd be there. Otherwise surrounding a camp would cost nothing. [Wildlands draws the line in the same place](https://www.gamedeveloper.com/design/why-friendly-ai-cheat-in-ghost-recon-wildlands).
- **Alone, the planning map stops time. With friends it doesn't,** because one of them would freeze the other three.
- **Four operators, as today:** you, Vega, Kite and Ash. Formation, sync shots, the display and co-op are built for four. *Your decision. An engineer and a medic come [later](#later).*
- **Real titles, small strengths, nothing locked.** Everyone is better at one thing, and anyone can carry anything. Otherwise taking the sniper's rifle would make no sense. A real heavy machine gun is too heavy for one person, so your machine gunner carries the lighter one that the game already has.
- **The battery shows what's left beyond the way home.** 1% of a battery lasts 1.5 s, and the way home takes up to 30 s. So the display leaves the way home out, and at 1% the drone turns back and always makes it. [DJI's drones work out the same thing](https://developer.dji.com/api-reference-v5/android-api/Components/IKeyManager/Value_FlightController_Struct_GoHomeAssessment.html).
- **No more free charging.** Nobody would buy a spare battery if the pack charged the old one for nothing. In return, a battery lasts 150 s instead of 75.
- **Weight is the only limit on a pack.** Everyone has one main weapon, one pistol, and whatever fits. Up to 22 kg nobody gets slower, and 33 kg is the end. [Both numbers are US Army doctrine](https://soldiersystems.net/2019/05/04/the-baldwin-files-the-fighting-load-continuum-part-ii/).
- **What you buy stays yours.** Batteries charge and used-up things come back after each mission. No real money, no random boxes.
- **Goals pay even if the mission fails:** half, and the rest once you bring them home. [Counter-Strike](https://counterstrikewiki.com/Economy) pays the losing team, too.
- **Ordinary weapons from the start, special ones to earn,** as your notes ask. Today the SMG, sniper rifle, shotgun and machine gun have to be earned. From Milestone 14 on they're there from the start. Places still earn the same parts, and from story 16.2 on a special weapon each. Old saves keep everything they have.

One thing is left: story 8.3, the test with five new players, now together with 18.5. Everything here makes the game harder to learn, so it matters more than before.

## What this changes

These rules changed. What counts now is in [docs/decisions.md](docs/decisions.md).

| Before Milestone 10 | Now | Story |
| --- | --- | --- |
| Mates see all around them and keep it to themselves | They look one way and report what they see | 10.1 |
| Guards notice any mate only from 15% of the usual distance | Only mates who follow you | 10.4 |
| The drone is gone when you let go of it or get hurt | It stays up | 11.1 |
| It marks only what you point it at | It also marks everyone near it by itself | 11.2 |
| 75 s of flight, and free charging in the pack | 150 s, and spare batteries | 11.5 |
| Nobody sees other people's drones | Everyone does | 11.6 |
| The three mates share one place and one rule for shooting | Each has their own | 12.1 |
| Mates copy your stance all the time | Whoever has a place keeps the stance you gave them | 12.1 |
| The map is only for looking | You plan on it | 13.1 |
| The SMG, sniper rifle, shotgun and machine gun have to be earned | They're there from the start | 14.1 |
| Mates always carry the suppressed rifle | Anyone carries anything you own | 14.2, 15.3 |
| Charges never run out | Goals bring theirs, the others have to be carried | 14.4 |
| Whoever takes over a mate brings their own weapon | They get what that operator carries | 14.8 |
| Only the weapon in hand slows you down | Everything you carry does | 15.2 |
| A lost mission earns nothing | Every finished goal pays | 15.4 |
| The helicopter comes only after the main goals, and losing one of them ends the mission | You can always call it and get out with what you have | 15.5 |
| No laser, no grenade launcher | Both | 16.2, 16.3 |
| Of the things you have to blow up, only fuel can be shot | One special rifle breaks the others, too | 16.2 |

## Rules for every story

The [rules in the first backlog](BACKLOG.md#rules-for-every-story) still count. On top of them:

- **Speed.** With this Mac's processor slowed to a third, the biggest fight leaves about 1.7 ms of each frame. New eyes and drones take turns like everybody else (`Turns`), and each milestone ends with `stress`.
- **The bot still wins** every level from every way in, quietly and loudly, after each milestone (`play`).
- **Friends.** A story that changes what pages and rooms tell each other raises `Wire.VERSION`.
- **Look.** New models come from scripts in `tools/blender/` and follow [docs/art.md](docs/art.md). New icons come from Lucide.
- **Download.** The first one stays below 40 MB. It was 34 MB before Milestone 10 and is 37.4 MB now, and 50 MB is the limit.
- **Keys.** New ones can be changed in the settings, get a hint, and aren't Ctrl or Cmd.
- **Saves** from before still work.

## Milestone 10: Four pairs of eyes

- [x] **10.1 Mates with eyes (M).** They see like guards do: 62° to either side, up to 100 m, less in fog and rain, and not through bushes, which they ignore today. Whoever they see is marked right away, as if you'd tagged them yourself, and mates only shoot at someone they see. Mates who follow you watch left, right and behind. Done when a mate you sent round the back marks a patrol that neither you nor the drone has seen.
- [x] **10.2 Caught from behind (S).** Someone outside a mate's view stays unknown, even two steps away, until they notice or attack that mate. Then the mate turns round and calls it in, and the map shows them and whoever comes with them. Done when a guard can walk up behind a mate without a mark, and gets one with the first shot.
- [x] **10.3 Radio calls (S).** "Kite: two guards, north-west, 60 metres." An attack goes first, and a patrol of four is one call, not four. Done when you find the enemy by that line alone, and ten guards in ten seconds don't fill the screen.
- [x] **10.4 Seen on your orders (S).** Guards judge whoever you've sent somewhere by that mate's own stance, light and cover, not by yours. Done when a mate who stands in lamplight in front of a guard gets noticed, and the same mate lying still in tall grass doesn't. *Until Milestone 12 the test has to set the stance, because mates choose it themselves.*
- [x] **10.5 The same with friends (S).** The room works out whom the computer's mates see, and tells every page. When a page says it has tagged somebody, the room checks that. Today it believes everything. Done when four screens show the same marks at 150 ms delay, someone who joins late gets them too, and a page can't mark a guard it doesn't see.

## Milestone 11: A drone that stays up

- [x] **11.1 Leave it hovering (M).** `X` lets go of the controls, and the drone stays where it is while you walk, shoot and give orders. `X` again takes them back, and holding it calls the drone home. From now on the drone and its battery belong to its operator, not to whoever steers them. Today both are thrown away when you give up the controls, for example by opening the menu with friends. Done when you get hit, open the menu, come back, and find it where you left it, with a little less battery.
- [x] **11.2 Eyes of its own (M).** It marks everyone who comes within 45 m by itself, for as long as it's there, and the map shows how far that is. They stay marked when it leaves. While you fly it, you can still point it at people further away, as today. Roofs already hide people from it. Treetops don't, because only trunks and bushes count so far, so they get shapes that only drones ask about. Fog, rain and darkness shorten its sight. Done when it watches one side of Blackwood while you sneak in on the other, and somebody under a tree stays hidden from it.
- [x] **11.3 Battery on the screen (S).** Percent and seconds, next to the operator it belongs to, on the display and on the map, whether you're flying or not. Flying further away costs twice, because the way home gets longer, too. Below 20% it warns you. Done when 1% is enough to get home from anywhere in its range.
- [x] **11.4 Home at 1% (M).** Up over the roofs, across, and down to whoever sent it, wherever they are by now. From inside a building it first goes back the way it came. If its operator is indoors, it comes to the nearest way in, and if they're dead, to the nearest of you. It also comes home when its operator walks out of its range, and it never flies higher than 50 m. Today it just vanishes. Done when it gets home from every corner of all four levels, and out of the hall at Foundry 9.
- [x] **11.5 Change the battery (S).** With a spare one, its operator kneels for 4 s and can send it up again. You start with one spare. Getting hit interrupts it. Without a spare the drone key says so, while today it does nothing, which is a known problem. Done when two batteries make two flights.
- [x] **11.6 Drones with friends (M).** Everyone sees every drone, its battery, and what it marks. Done when four screens agree at 150 ms delay, and the room stops a drone that flies too far, too fast or without a battery.

## Milestone 12: One order, one operator

- [x] **12.1 A place and an arrow (L).** Each mate has orders of their own: where to be, which way to look, which stance, and when to shoot. Whoever has a place keeps it when you walk away, and keeps the stance as well. Today mates copy yours all the time, and crouch whenever a guard is near. Done when three mates hold three sides of Blackwood while you walk around it, and nobody gets up or turns up behind you.
- [x] **12.2 Order one, or everyone (M).** Hold `G` as today. `1`, `2` or `3` picks somebody, and without a number it's for all of them. The wheel grows from five orders to eight: Move, Look there, Advance, Stay, Regroup, Sync shot, Open fire, Hold fire. Whoever you send takes the stance you have at that moment, so lie down first and Vega lies down, too. Done when Vega goes to a rock on the ridge, lies down and watches the gate, with two flicks of the mouse.
- [x] **12.3 Advance (M).** From cover to cover along their own arrow, so people on three sides close in instead of bunching up. They stop at the first enemy they see, at the end of the arrow, or when you say "Stay". With "Open fire" they keep going and shoot on the way. Done when three mates tighten a ring from 40 m to 15 m, and nobody ever has a friend in their line of fire.
- [x] **12.4 Sync shots from where they are (S).** Someone who holds a place only takes a shot they have from there, or from a few steps away. Otherwise somebody else gets it, or they say "No shot". They can also shoot lying down, which sync shots don't allow today. Done when three mates on three sides drop three guards together, and nobody has left their place.
- [x] **12.5 Helmet cameras (S).** *From Ready or Not.* Pick a mate, hold a key, and see what they see. Meanwhile your own operator stands still and can be shot, as with the drone. It fills the screen, because a small picture in the corner would mean drawing the world twice. Done when you can check the far side of the camp through Vega's eyes without leaving your cover.
- [x] **12.6 Step into their boots (M).** *Own idea, from the first Ghost Recon.* From their helmet camera, one more key makes you that operator, and the computer takes over the one you left, at their place and with their arrow. Rooms can do this already when people join and leave. The mission is lost when the one you're steering dies. Only alone; with friends, everyone keeps their own. Done when you fire Vega's shot from Vega's rock and step back.
- [x] **12.7 Orders with friends (M).** An order now says whom it's for. Anyone can still order the computer's mates, and the last order counts. An order to a person shows up as text and on their compass, and following it is up to them. Done when an order for one mate moves only that one on all four screens, and the room drops orders for people who aren't there.

## Milestone 13: Plan it on the map

- [x] **13.1 A map you can work on (L).** On `M`: pick an operator, click where they should go, and drag to where they should look. Stance, pace and when to shoot are next to it, for up to eight steps each. Where nobody can walk, the cursor turns red. Alone, time stands still meanwhile. The game draws the cursor itself, because a mission only runs while it holds the mouse, and Chrome doesn't give that back right after Esc. Done when your example works on the map alone: Vega goes to the rock, lies down, and watches the gate.
- [x] **13.2 "Go" (S).** Any step can wait for it. One key starts everyone who's waiting, or only the one you've picked. Whoever isn't in place yet says so. Done when three people set off from three sides in the same moment.
- [x] **13.3 Upstairs and underground (M).** Where one place is above another, such as the upper floor of the headquarters or the drain under Foundry 9, the mouse wheel goes through them. Each floor needs a picture of its own with everything above it cut away, because today's map is one photo from the air and shows mostly roofs. Done when you can send someone to the data core upstairs, and someone else to stand right below it.
- [x] **13.4 Plan before you leave (M).** The same map in the briefing. Routes start at the way in you've picked, and wait for your first "Go". The plan is still there when you try again. Done when a plan made in the briefing gets three mates to three sides of Blackwood without another order.
- [x] **13.5 Is that route safe? (M).** *Own idea.* A stretch turns red where an enemy you know about would see it, and so does an arrow that points at a friend's place. Enemies you haven't found don't count, so scouting first pays off. Done when a red stretch turns white once you move it behind the wall.
- [x] **13.6 Plans with friends (M).** Everyone sees the same plan, and anyone can plan for the computer's mates. A step for a person is a suggestion on their map and compass. The room checks every step. Done when four screens show one plan, and steps into walls or outside the level are dropped.

## Milestone 14: Specialists

- [x] **14.1 Three specialists (M).** Vega the sniper, Kite the scout with a drone, and Ash the machine gunner. Each has a weapon and a pack of their own, and is better at one thing. Until there's an engineer, Kite also carries two charges. The briefing shows what each one brings and is good at. [The research has their real titles, strengths and standard loadouts](docs/research.md#real-operators). Done when all three turn up at Blackwood with their own weapon, and a test shows that Vega sees twice as far as the others. *Kite's and Ash's strengths need 14.6 and 15.2.*
- [x] **14.2 Any weapon in a mate's hands (M).** Long bursts with the machine gun, single shots from far away with the sniper rifle, and the shotgun only up close. Guards use most weapons already, so much of it is there. A loud weapon would spoil a quiet sync shot. Whoever carries one needs a suppressed pistol for that and has to get within 25 m, or says "No shot". Done when Vega with a shotgun and Ash with a sniper rifle both hit what they should.
- [x] **14.3 Do that there (M).** Point "Move" at an alarm, a generator, a weak wall or a goal, and the operator you picked goes and sees to it. It works as a step on the map as well. Today only people can. Done when Kite opens the weak wall at Foundry 9 on "Go" while you wait at another way in.
- [x] **14.4 Charges in the pack (M).** Goals come with a charge of their own, so nobody can lose a mission while packing. The ones in a pack open weak walls, or lie on the ground anywhere until you set them off. Done when Kite's two charges are two, and one of them stops a patrol at a corner.
- [x] **14.5 Covering fire (M).** *Own idea, from the first Ghost Recon.* Point "Open fire" at a mark, and they keep shooting there. Rounds that pass close keep guards' heads down, so the others can move. Today guards don't react to a near miss. Everyone in earshot comes, too. Done when a guard behind a wall stays down while Ash fires, and looks up 3 s after.
- [x] **14.6 A drone from the map (M).** Tell whoever carries one where it should hover. It comes home at 1%, its operator changes the battery and sends it back, until no battery is left. Your own drone can do that, too. Kite's sees a quarter further. Done when Kite keeps an eye on one spot for three batteries while you do something else.
- [x] **14.7 Tell them apart (M).** Long rifle, ammunition box, antennas: the same body with other pieces on it, together at most 1 MB to download. Done when someone who knows them can name all four from 30 m away, by day and by night.
- [x] **14.8 Specialists with friends (M).** Everyone picks one, and nobody gets the same. Whoever takes over a mate gets what that operator carries. Done when joining, leaving and dying never change a weapon in anybody's hands.

## Milestone 15: What they carry

- [x] **15.1 One stock, four loadouts (L).** Everything you own is counted: two rifles, one sniper rifle, one shotgun that nobody has yet, two drones and so on. Each operator's loadout is made from that, and the standard one is a click away. A weapon always comes with its usual spare magazines. A part you own goes on every weapon it fits, as today. Done when two people can't carry the one sniper rifle, one click brings the standard loadouts back, and an old save still has everything it earned.
- [x] **15.2 Weight (M).** Everything counts. Above 22 kg they get slower, by a fifth at most, and nobody can pack more than 33 kg. Ash only slows down above 28 kg. Done when a test measures all three limits, and swapping your rifle for the machine gun still costs you 9% of your speed.
- [x] **15.3 Loadout screen (L).** The four who go, side by side, with what they carry and how heavy it is. Taking Vega's rifle swaps it for yours, and then you give Vega something else. Before you pick anything, it shows what it does to the weight. Done when that swap takes two clicks, nobody can leave overloaded, and everything fits into 1280×720.
- [x] **15.4 Pay for every goal (M).** Main goals, optional ones, a capture, staying unseen and bringing everyone home all pay. A lost mission pays half for what you got done. The debriefing lists every line. [The research has the numbers](docs/research.md#money). Done when a lost mission with one goal done pays, and winning the same place ten times doesn't buy the whole shop.
- [x] **15.5 Leave early (M).** Call the helicopter at any time, get everyone to it, and what's done pays in full. It isn't a win, so no new place opens. If a main goal is lost, the mission goes on, and getting out is all that's left. That makes a third way for a mission to end, next to won and lost. Done when the guards at Blackwood wipe the data core, and you still get out and get paid for the officer.
- [x] **15.6 Shop (M).** Batteries, charges, first aid kits, drones and more weapons, right next to the loadouts. Today's parts still come from winning places, and new ones join the shop with 16.3. Done when the money from your first win buys a third drone, you can pack it straight away, and it survives a refresh.
- [x] **15.7 First aid kits, spare magazines and a heavy vest (M).** A kit heals whoever carries it completely, like the ones that lie around in the levels, and mates use theirs once it's quiet. Extra magazines are for people, because the computer's mates never run out. The vest takes a third off hits to the body. Today your squad's vests stop nothing, and one like the heavy guards' would stop every rifle round. Done when a mate who was hit uses a kit and it's gone, and when a guard needs two more hits to bring you down in the vest, which makes you 8% slower.
- [x] **15.8 Smoke (M).** You throw it, and for mates who carry some, a ninth order appears: "Throw". It hides whoever is behind it from everybody: guards, mates, binoculars and drones. Done when a patrol loses you behind it, and your mates stop shooting at that patrol.
- [x] **15.9 Flash grenades (S).** *From Ready or Not.* Thrown like smoke. Whoever sees it go off is helpless for 4 s, you as well. Done when one gets two mates into the headquarters without a shot at them, and does nothing to people behind a wall.
- [x] **15.10 Loadouts with friends (M).** Everyone packs from their own stock and gets the full pay. Done when a page that claims 50 kg, or a weapon that doesn't exist, gets the standard loadout instead.

## Milestone 16: More guns, parts and drones

This one and the next are rougher on purpose. I'd split these stories once people have played Milestone 15.

- [x] **16.1 A marksman rifle for everyone (S).** It sits between the rifle and the sniper rifle, and the shop has it. Done when it's the best choice at some distance on the firing range.
- [x] **16.2 One special weapon per place (L).** Blackwood: a carbine that nobody hears beyond 15 m. Skyhook: an anti-materiel rifle that breaks machines, trucks and helicopters from afar, and weighs 14 kg. Foundry 9: a grenade launcher under the rifle. The Citadel: a scope that measures the distance and shows where the round will land. Done when a test shows what each can do that nothing else can: a shot that nobody notices at 20 m, a truck stopped from 150 m, a guard hit behind cover, and a first-round hit at 250 m.
- [x] **16.3 Sights, lasers and ammunition (L).** A 1–4× and a 6× scope, a thermal sight, a laser that only shows in night vision, long magazines, subsonic and armour-piercing rounds. Done when the display on the firing range shows what each of them really does, as with today's parts.
- [x] **16.4 Three kinds of drones (M).** Micro: quiet, light and short of breath. Standard: the one from Milestone 11. Long-endurance: 250 s, sees further, and is loud. [Numbers](docs/research.md#drones-in-numbers). Done when a test shows one thing that each of them does best.
- [x] **16.5 Drone modules (L).** One per drone: a night camera, a thermal camera that sees people through leaves and fog, a speaker that lures guards away, or a pulse that turns off lamps and alarms around it for 20 s, and later their drones, too. Done when each of them changes what happens in a test.

## Milestone 17: Red Horizon adapts

My ideas, not yours. Once a drone can watch for minutes, it needs somebody who minds.

- [x] **17.1 Guards look up (M).** They hear a drone from 25 m instead of today's 12, and shoot at it. From 35 m up it's safe, but sees less. A drone that's shot down is gone for this mission, not for good. Done when it survives a minute above a patrol at 35 m, and doesn't at 15 m.
- [x] **17.2 Jammers (M).** A machine that keeps drones out of its surroundings. Yours turns back at the edge. Cutting it or its power stops it, and you can send somebody to do that. Done when your drone can't see into The Citadel's court until its jammer is off.
- [x] **17.3 Their drones (L).** They patrol above Foundry 9, call the guards when they see you, and can be shot. If you win Skyhook ridge first, there are none, because the story already says that this blinds them. Done when Foundry 9 has them if you go there first and none if you don't, and the bot wins both times.

## Milestone 18: Ready for players

- [x] **18.1 Hints for what's new (M).** Hovering, orders for one person, "Go" and the planning map each get a hint, one at a time and only when it's of use. Done when somebody new leaves the drone up and sends one mate somewhere in their first mission, without help. *A test plays somebody who knows only what the hints say. Whether that's enough for people is story 18.5.*
- [x] **18.2 A bot that leads (M).** Today the test bot gives one order at most, never flies a drone, and only goes for the main goals. It learns to scout with one, to send people to places, and to use what each specialist is good at. Done when it takes Foundry 9 with mates on three sides.
- [x] **18.3 Balance (M).** That bot plays every level with the standard loadouts, and with others that people are likely to pick. Done when none of them fails somewhere that another one wins with ease, and [the starting numbers](docs/research.md#weight) are replaced by ones that were tried. *Each of the eight sets wins 84 to 94% of all missions, and [the numbers are here](docs/research.md#what-a-bot-made-of-it). The weakest spot: everything suppressed, in an open attack on The Citadel on foot, wins 8 of 24, where the usual set wins 20. Quietly it wins 9 of 12 there.*
- [x] **18.4 Everything, everywhere (M).** `check` in Chrome and Firefox, alone and with four pages at 150 ms delay, `stress` in Chrome, and `play` and `soak`, which need no browser. Done when all of them pass and the first download is below 40 MB. *All five passed on 24 December 2026, on a fast Mac. The first download is 37.4 MB.*
- [ ] **18.5 Real players (S).** The test from story 8.3 again, with one more question: "What did you tell your squad to do, and did they do it?" Needs you, and five people.

## Where your ideas ended up

| Your idea | Stories |
| --- | --- |
| **Team:** specialists with real titles and jobs | 14.1, [research](docs/research.md#real-operators) |
| Demolition | 14.3, 14.4, and an engineer [later](#later) |
| Each has their own loadout, rifle and drone | 14.1, 14.2, 15.1 |
| Tell the sniper to go there, lie down and look that way | 12.1, 12.2, 13.1 |
| Tell each one when to advance, and in which direction | 12.3, 13.2 |
| Surround a target and close in, instead of grouping back together | 12.1, 12.3, 12.4 |
| Plan all of it on the map | 13.1 to 13.4 |
| **Loadout:** several kinds of guns by default | 14.1, 16.1 |
| Special weapons to earn | 16.2 |
| Scopes and other add-ons | 16.3 |
| Drones with a longer battery, better eyes and other features | 16.4, 16.5 |
| Buy extra batteries and pack them | 15.1, 15.6 |
| Nobody carries everything | 15.2 |
| A standard loadout that you can change, such as taking the sniper's rifle | 15.1, 15.3 |
| **Missions:** money for each thing you get done, even if not everything worked | 15.4, 15.5 |
| **Drone:** leave it hovering, and see whom it sees while it's there | 11.1, 11.2 |
| Battery on the screen | 11.3 |
| Back at 1%, to whoever sent it | 11.4 |
| Change the battery and send it out again, operators as well | 11.5, 14.6 |
| **Operators:** whoever they see is on the map | 10.1 |
| They miss whoever comes from elsewhere, until they're noticed or attacked | 10.1, 10.2 |
| Then they call it in over the radio | 10.2, 10.3 |

On top of your notes: helmet cameras (12.5), stepping into their boots (12.6), routes that show where you'd be seen (13.5), charges to leave behind (14.4), covering fire (14.5), leaving early (15.5), smoke and flash grenades (15.8, 15.9), and all of Milestone 17.

## Later

You put these off on 23 December 2026, and [docs/decisions.md](docs/decisions.md#put-off-until-later) has that on record. They aren't stories yet.

- **A drone that keeps track by itself.** It flies around and follows the enemies it has found, instead of hovering in one place. Once it can do that, it's worth asking again whether marks should fade. The plan was: when nobody sees an enemy any more, an empty mark stays at the last place and is gone after a minute. That makes the game harder, and with friends it needs a new kind of message, because today's can only add marks.
- **Anvil the engineer and Wren the medic.** Anvil places charges and cuts alarms in half the time, and takes over Kite's charges. Wren gets people up in half the time, uses first aid kits on others as well, and carries a PDW, a small and light weapon that leaves room for them. [The research has their titles and loadouts](docs/research.md#real-operators). Still open: whether you then pick three of five specialists, or more than four go at once. Neither name is final.

## Left out

- **Operators who die or stay hurt for good,** as in the first Ghost Recon and Ready or Not. It punishes whoever tries out orders. Worth another look after the test with real players.
- **Door wedges and mirrors for looking under doors,** as in Ready or Not. Our doorways have no doors.
- **Drones that explode.** They'd beat every other way to do a mission.
- **Heavy machine guns on tripods, vehicles you can drive, spoken radio calls and energy weapons.**

Comment if any of these matter to you.
