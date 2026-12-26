# Decisions and known problems

What was decided while building the game, wherever the spec left it open or the game went another way. The right column
says what it costs if a decision turns out wrong and, where one value decides it, which one to change.

## Different from the spec

| Decision | If it's wrong |
| --- | --- |
| The squad takes 60% of the damage and recovers by itself, up to half its health, after 7 calm seconds. Guards don't. The spec says "hardcore", but without this the test bot won no loud mission at all. | Less tense. `damage_share` and `recovers_to` in `squad/mate.tscn` |
| Godot 4.8 instead of 4.7.2. The reason was bullet holes, which ended up as flat pictures that 4.7.2 can draw as well. Milestone 2 passed all its tests there. | You could go back, but nothing after Milestone 2 has been tried with 4.7.2 |
| The camera feels for walls by itself instead of using a `SpringArm3D`. About once in 4,000 times, the physics engine lets one of those up to 13 cm into a wall. | None known |
| Guards check distance, angle and line of sight in a loop instead of an `Area3D` each. Same result, less work. | Add an area to `DetectionComponent` |
| `PlayerController.gd`, `SignalBus.gd`, `EnemyAI.gd` and `SyncShotManager.gd` have the spec's names. All other files use Godot's `snake_case`. | Looks uneven |
| Guards' shouts are generated sounds, not speech. | Less atmosphere |
| There's no flash hider at the gunsmith. | One part less to pick from |

## Stealth and guards

| Decision | If it's wrong |
| --- | --- |
| Following is safe, being sent is a risk. Mates who follow you are never easier to see than you are, and guards only notice them from 15% of the usual distance until they fight. Guards judge whoever you sent somewhere by their own stance, light and cover. | Not realistic. `FOLLOWING` in `characters/exposure_component.gd` |
| A guard needs 0.7 s to grasp that somebody fell. | Dropping two guards one after the other is a little easier. `GRASPS_SECONDS` in `enemy/EnemyAI.gd` |
| Guards' radio reaches 70 m and their shouts 35 m. Only the alarm brings everybody. | A guard far away may not react to a fight. `RADIO_M`, `SHOUT_M` in `enemy/garrison.gd` |
| Guards miss at first when someone turns up within 10 m, mates don't, and nobody ducks from someone within 8 m. | Fights up close are easier. `startled_within_m` in `characters/gunner.gd` |
| Guards aim 4.5° off at first and 1.3° once settled, mates 2.4° and 0.5°. | Too easy or too hard. `first_error`, `settled_error` in `characters/gunner.gd` |
| A fight turns into a search after 12 s without a trace. | Guards give up too soon or too late |
| Engines make guards curious, not alarmed. | Driving close is too safe |
| Fog cuts sight to 30%. Rain cuts sight to 75% and hearing to 55%. Wind muffles sounds by up to 35%. | Quiet play is easier in bad weather |
| A running machine cuts quiet sounds near it to 20% and drowns out shouts, but never covers loud shots. Cutting the power silences it. | Sneaking past generators is too easy |
| Reinforcements come by the way in that's furthest from the squad. Once they've arrived, or after 100 s, they search. | Predictable |
| Each ring of the stronghold deals with its own trouble until its alarm rings. One alarm per ring is enough. | Guards behind a wall may look passive |
| Snipers and the director never leave their posts, and the director doesn't flee. | Less surprising |
| Guards react to a sound or call at their next thought, at most 0.13 s later. | None you'd notice |
| Two of Red Horizon's drones fly their rounds 15 m above Foundry 9, one in the yard and one around the walls. They only see what's in their red light, so you can wait until it has passed. Someone who walks through is noticed after about 2 s and someone crouching after 3 s, and they never notice whoever lies still, is under a roof or tree, or follows you. | Too easy to avoid, or the foundry gets too hard. `SEES_M` and `CONE` in `enemy/sentinel.gd`, and their rounds in `world/levels/valley.gd` |
| Once one is sure, it follows that person and tells everyone within 40 m where they are, every 3 s, until it hasn't seen them for 6 s. That counts as having been seen. | One look costs the bonus for staying unseen. `CALLS_M` and `WAITS_SECONDS` in `enemy/sentinel.gd` |
| Two rifle rounds bring one down, and one guard goes to look. Mates shoot at it when they may shoot at anything, or once it follows somebody. A pulse grounds it for 20 s. | They're hardly a threat for whoever has a rifle. `TOUGHNESS` in `enemy/sentinel.gd` |
| Whoever wins Skyhook ridge first finds none of them in the air. With friends, that depends on how far the host has come. | None. `is_blinded` in `mission/plan.gd` |

## Weapons and damage

| Decision | If it's wrong |
| --- | --- |
| Bullets drop, but have no random spread or air drag. Only the shotgun spreads. They end after 400 m. | Long shots are a little too easy |
| The view climbs with every shot and stays there until you pull it down. | Harder than in other games |
| A shot to the head does 4 times the damage, one to an arm or leg 0.6 times. | Too deadly or not enough |
| A vest stops rounds. Whoever notices that aims at the head, and a stopped round sounds like metal. There's no special mark at the crosshair. | Deaf players can't tell. Waits for the test with new players |
| A weapon stays down while its barrel has no room. Leaning out while you hold aim raises it. | Feels sluggish in tight places |
| Arms can't be hit while you lean out or stand inside a wall, legs and hips not when they're behind one. | An arm that shows through a thin wall can't be hit |
| Sights are set to 200 m, or to 100 m for rounds slower than sound. Scopes magnify 2.5 to 6 times and fill the view, and The Citadel's one shows where the round will land. | Long shots need more practice |
| From about 100 m on, nothing is quicker than the marksman rifle, in your hands or a mate's: one hard round for every pull of the trigger. Up to 75 m, a mate is as quick with a rifle. | Everybody buys one. `weapons/marksman.tres` |
| Each place earns one special weapon, and none of them is for sale: a carbine that nobody hears beyond 15 m but whose rounds are slow, a rifle of 14 kg that breaks machines, a grenade launcher under the rifle, and a scope that measures. | Nothing is left to earn after four wins. `PLACES` in `mission/region.gd` |
| The grenade launcher has no key of its own. The one for the main weapon, pressed again, changes to it and back. Its grenades are slower than real ones, so they come down behind cover, and reach 120 m. | Hard to find without the hint |
| A thermal sight shows people behind leaves, in smoke and in haze. A real one doesn't see through leaves. Mates get the same out of it. | Too strong against whoever hides. `sees_warmth()` in `player/operator.gd` |
| The laser brings the weapon up twice as fast, but only for whoever wears night vision. Guards never notice it. | Useless by day. `weapons/parts/laser.tres` |
| The scope that goes from 1 to 4 times changes with the key for the binoculars, which nobody needs at that moment. | None |
| Smoke only stops eyes, not rounds, and hides everybody equally well for half a minute: guards, your squad, drones. Marks stay. | A cheap way past every camera and guard. `SECONDS`, `REACH_M` in `world/smoke_cloud.gd` |
| A flash blinds everyone within 8 m, however they look, and whoever looks towards it within 30 m, for 4 s. They can't see or shoot, and guards stand still. It's as loud as a shot. Your mates turn away by themselves, and you have to do it yourself. | Too strong, or no help against patrols. `BLINDS_ALL_M`, `BLINDS_M` in `world/grenade.gd` |
| The white picture after a flash is a single one that fades slowly, and never quite white. | People with sensitive eyes may still not like it |
| A heavy vest takes a third off every hit to the body, never off one to the head. | Not worth its 6 kg. `THROUGH_HEAVY_VEST` in `characters/health_component.gd` |
| Your gear is fixed once a mission starts. Only the firing range lets you change it. | You notice the wrong choice too late |
| Any weapon works in a mate's hands: long bursts with the machine gun, slow aimed shots with the sniper rifle, quick single ones with the marksman rifle, and beyond a shotgun's 25 m the pistol. Guards still shoot the way they did. | Mates are deadlier than before. `is_trained` in `characters/gunner.gd` |
| A sync shot needs something suppressed, where one round to the head is enough, and nobody further away than 110 m, 200 m for Vega, or 25 m for a pistol. Otherwise it's "No shot". | Mates refuse some shots they could have tried. `_is_clear` in `squad/SyncShotManager.gd` |
| An open attack is easier with loud weapons, because the guards come out to you. With suppressors they're all still inside when the alarm rings, and a bot wins about half as often at The Citadel, on foot by day. | A silent set feels weak by day. Play it quietly, or take the suppressors off. `carries` in `weapons/parts/suppressor.tres` |
| Goals bring their own charge. Those in a pack open weak walls, or lie on the ground until you set them off. One key does both: hold it to lay one, tap it to set off all of them. Guards never notice one. | A nervous tap sets it off early, and a trap is easy. `GROUND_DAMAGE` in `world/charge.gd` |
| A round that passes within 1.5 m of a guard's head tells them as much as a loud shot, and those with something in front of them stay down for 3 s. Guards' rounds don't do that to your squad. | Quiet players pay for a miss. `NEAR_M` in `weapons/bullet.gd`, `DUCKS_SECONDS` in `enemy/EnemyAI.gd` |
| Any weapon sets off fuel. The uplink, trucks and helicopters need a charge, an explosion, or two rounds from the anti-materiel rifle. | Some players will expect otherwise. `PLATED` in `mission/sabotage.gd` |
| An explosion loses 85% of its force behind a wall. | A charge does little to the next room |
| Two mortar strikes per mission, 4 rounds each, 6 s after the call. | Too few or too many |

## The squad

| Decision | If it's wrong |
| --- | --- |
| Everyone has a place and an arrow of their own: where they stay, and which way they look and advance. Only "Regroup" brings them back to you. Before that, they keep the stance you had when you sent them, even with a guard close by. | You may forget somebody. The list, the map and the markers show where each of them is |
| Everyone also has their own rule for shooting. They return fire by default, and "Regroup" brings that back. A mark for a sync shot allows that one shot even on "Hold fire", and "Hold fire" clears the marks. | They shoot when you don't expect it |
| Whoever follows you keeps low near guards. With "Open fire", or once a fight is on, they stand and keep up. | Less stealthy after such an order |
| An order to everyone spreads them out: three places, 2 m apart, and three arrows. | Not where you'd have put them. `AT_THE_POST`, `SECTORS` in `squad/squad_mate.gd` |
| "Advance" follows an arrow you've aimed with "Look there", and otherwise goes to what you're looking at. On the way they crouch, and rest up to 3 s behind cover. They stop at the first enemy they hadn't seen when you said it, unless they may open fire. | Too slow or too bold. `RESTS_SECONDS` in `squad/squad_mate.gd`, `HOPS_M` in `characters/pathfinder.gd` |
| Whoever holds a place takes a shot from there or from up to 3 m away. Marks are dealt so that as many as possible can be taken, and somebody without a shot goes on with what they do. | "No shot" more often than before. `STEPS_M` in `squad/SyncShotManager.gd` |
| A sync shot from one mate only is fired at once, without a countdown. | Surprising, if you wanted to shoot as well |
| Marks survive an attack only if every mate of the computer holds fire. | You have to mark again |
| Whoever is sent somewhere else, by an order or on the map, leaves a sync shot. Steps for later don't change it. | You have to mark again. `carry_out()` in `squad/squad_mate.gd` |
| In a fight, mates stay behind cover: 2.6 s up to shoot, 1.6 s down, and somewhere else after 6 s without a clear shot. Whoever holds a place looks for cover up to 4 m from it, and counts as being there. Whoever was told to lie down stays down. | They're hard to hit, so fights are easier. `is_hiding()` in `characters/gunner.gd`, `SHORT_LEASH_M` in `squad/squad_mate.gd` |
| Through a helmet camera, "Mark" takes whoever is within 20° of the middle, because you can't aim it. Getting hit takes you back. | The wrong one gets marked. `MARK_ANGLE_WATCHING` in `player/PlayerController.gd` |
| You can step into a mate's boots, but only on your own. The mission is lost when the one you're steering dies, and the helicopter comes for them as well. | Easier than the spec, where only the leader counts |
| A mate fights whoever is in sight within 40 m before helping, unless only 20 s are left. | Someone on the ground waits longer. `LAST_CHANCE_SECONDS` in `squad/squad_mate.gd` |
| Bleeding takes 60 s, stops while somebody helps, and helping gives back half the health. Nobody can help through a wall, or be hit again on the ground. | Too forgiving |
| Your own bullets can hurt your squad, but the computer never shoots within 0.5 m of a friend who's standing. | Mates sometimes hold their fire |
| A mate who's more than 18 m behind and gets no closer for 12 s turns up behind you, out of view. | You may wonder how they got there |
| The computer's mates never run out of magazines. Those in the pack are for whoever a person steers. | None |
| A first aid kit takes 3 s and heals one person completely. Mates use theirs below 70% health, once nobody attacks. | They use it up on a scratch. `TREATS_BELOW` in `squad/squad_mate.gd` |
| "Throw smoke", "Throw a flash" and "Launch grenade" are more orders on the wheel, for the closest mate who has one. The other eight stay where they were. Nobody launches a grenade within 9 m of a friend. Whoever has something in the way gets up, and gives up after 4 s. The next order doesn't stop a throw. | The wheel gets crowded |
| Mates see like guards do: 62° to either side, up to 100 m, less in fog and rain. They wear night vision, so the dark doesn't matter. Whoever they see is marked right away. | They mark a lot, and you have less to look for. `SEES_M` in `squad/squad_mate.gd` |
| A bush hides whoever nobody has marked. Somebody who's marked can be made out through it, from half as far. | Mates may shoot at someone you can hardly see |
| Mates who follow you watch left, right and behind. The last one looks over their shoulder instead of walking backwards. | Somebody right behind you may stay unknown for a few seconds |
| An attack on anyone within 15 m makes a mate turn round, but only the one who's shot at knows who it was, even behind a bush. | Mates turn round more often than they need to. `COMPANY_M` in `squad/squad_mate.gd` |
| Radio calls say direction and distance from where you are, not from where the mate is. There are 3.5 s between two, and whoever isn't called is still marked. | You may miss who was found. `squad/radio_calls.gd` |
| Real titles, small strengths, nothing locked: Vega sees and shoots twice as far, Kite's drones see a quarter further, and Ash carries more before it slows them down. In fog, Vega sees hardly further than the others. | The four feel too much alike. `squad/specialist.gd` |
| "Move", or a step on the map, at an alarm, a generator, a weak wall or a goal means: see to it. Whoever should only stand there has to be sent more than 1.8 m away from it. After 4 s in vain they say so and go on. | They see to something you only wanted watched. `GIVES_UP_SECONDS` in `squad/squad_mate.gd` |
| Whoever is sent to an officer follows them, and only shoots them in self-defence. | An officer who never stops can't be captured |
| "Open fire" at a mark means: keep shooting there, until it's down or another order comes. Only an attack on the squad takes their mind off it, and the next step of a plan waits for it. | They ignore other guards. `MARK_WITHIN_M` in `squad/squad.gd` |
| Ash has an ammunition box, Kite antennas and Vega a rifle case on their backs, whatever they carry. Lead has nothing extra. | Hard to tell apart from the front |
| "Go" is an order with a key of its own. "Move", "Advance", "Stay" and "Regroup" throw the rest of a plan away, and "Look there" doesn't. | One key more to learn |
| To whoever a person steers, steps are only a suggestion: on their map and compass, until they're within 4 m. Once the computer takes over, it waits for "Go". | A plan with yourself in it does nothing by itself. `THERE_M` in `squad/squad.gd` |
| People walk through each other. | Looks odd in narrow places, but nobody blocks a door |
| Mates, and only mates, run from a charge by themselves. | Guards look careless |

## Planning on the map

| Decision | If it's wrong |
| --- | --- |
| Alone, time stands still while the map is open. | Too easy? You can plan in the middle of a fight |
| Nobody is picked when the map opens, so a stray click sends nobody anywhere. | One more click |
| The mouse wheel goes through the floors of whatever is below the cursor, and comes closer for that. The heights are set by hand for each level. | A new building needs its floors in `floors`, or its roof hides them |
| A click within 1.6 m of a place where somebody can stand means that place. | You may not get exactly what you clicked. `SNAPS_M` in `ui/planner.gd` |
| A route is red where an enemy could see somebody who walks there like that, whichever way that enemy looks right now. It only counts whom you've found. | More red than there has to be, because guards also look elsewhere |
| In the briefing everyone's first step waits for "Go". A plan survives a new attempt, but not another place. | None |

## The drone

| Decision | If it's wrong |
| --- | --- |
| A tap on the drone key lets go of the controls or takes them back, and holding it for half a second calls the drone home. | Calling it back in a hurry takes half a second. `CALLS_HOME_SECONDS` in `player/PlayerController.gd` |
| The same key, held, changes the battery, but only once there's less than 15% in the one that's in use. | You can't start the next flight with a full one before that. `LOWEST_BATTERY_TO_START` in `player/drone.gd` |
| The display shows what's left beyond the way home, plus 5% and 1.5 s to be on the safe side. | It usually lands with a few percent left |
| It never flies higher than 50 m above its operator, not above the ground below it. | From a hilltop it gets higher than you may expect |
| When its operator is indoors, it lands where you'd come out if you walked to the nearest open space. If it can see them, it flies right in. Once they're outside, it comes to them by itself, or waits until somebody walks up to it. | You have to fetch it |
| If it's stuck for 4 s on its way home, it lands where it is. The map shows where. | The same |
| Whoever of you is closest gets it when its operator is dead, but can't send it up again. | A battery goes to waste |
| It marks people by itself, and machines only when you point it at them. What it finds is a beep, not a radio call. | You may miss that there's somebody new |
| Nobody has more than one with them, and it carries one module at most. | None |
| Each of the three kinds pays for what it's good at: the micro drone sees little, the long-endurance one is loud and heavy, and the standard one is average at everything. | One of them is never worth packing. `KINDS` in `player/drone.gd` |
| Whoever flies it uses its speaker or pulse with the trigger, because there's nothing to shoot with up there. The computer's mates don't use either. | You have to step into their boots for that |
| A pulse reaches 25 m along the ground, however high the drone is, for 20 s, and takes a quarter of a battery. An alarm without power can't be rung, but a guard next to it keeps trying until it works again. | Alarms are no danger any more. `world/pulse.gd` |
| The speaker throws a voice up to 60 m, and guards within 30 m of that place go there. | They fall for it every time. `VOICE_M` and `RECHARGES_SECONDS` in `player/drone.gd` |
| A thermal camera sees through leaves, treetops, fog, smoke and darkness, but not through walls or roofs. A night camera only makes up for the dark, for about half the money. | Nobody buys the night camera. `PRICES` in `mission/stock.gd` |
| From the map you send one with a button and a click. That isn't a step of a plan. It watches from just above where guards could hear it: 15 m for the micro drone, 35 m for the standard one, 45 m for the long-endurance one. It crosses the land that high, too. | You can't send one from the briefing, or lower to see more. `KINDS` in `player/drone.gd` |
| As long as a guard hears a drone and sees it, they stand still and shoot at it, but not through roofs or treetops. People come first. | They look up too often. `carries_m` in `KINDS` |
| Five rifle rounds bring a drone down. From 15 m below, three guards need about 5 s for one that hovers and 10 s for one that moves, and a single guard twice as long. | You lose too many drones, or none. `TOUGHNESS` in `player/drone.gd`, `MISSES_DRONES_BY` and `SETTLES_ON_DRONES_SECONDS` in `enemy/EnemyAI.gd` |
| After that they search the ground below it. Nobody raises the alarm for a drone, it doesn't count as being seen, and officers don't run for their cars. | Flying low costs too little. `_shoots_at_drone()` in `enemy/EnemyAI.gd` |
| Whoever flies one sees how high it is, in orange as long as somebody right below could hear it. | None |
| Only The Citadel has a jammer, in front of the keep. It keeps every drone 42 m away along the ground, at any height, and a drone sees nothing in there from outside, either: that's the whole court. It's on the map from the start, with a circle around it. | The court stays unknown until somebody goes in. `REACH_M` in `world/jammer.gd` |
| Cutting it takes 2.5 s next to it, anybody can be sent to do that, and the generator in the guardhouse feeds it. A pulse doesn't reach it from outside. | Too much work for a look at the court. `CUT_SECONDS` in `world/jammer.gd` |
| Drones that fly by themselves go around a jammer. If their operator is in there, they land where it begins and wait until it's off. | You have to fetch one |
| A mate whose drone comes home changes its battery once nobody attacks, fetches it if they have to, and sends it back up. For your own you change it yourself, and then it goes back by itself. | They leave their place for a moment |
| With friends, everyone sees every drone, and only its operator flies it. The room follows their page as long as the drone isn't faster, further away or higher than it can be. If it is, it hovers where it was last. | On a very bad connection, you may lose the controls and have to take them back. `DRONE_LEEWAY` in `net/member.gd` |

## Missions

| Decision | If it's wrong |
| --- | --- |
| The clock runs 12 minutes per real minute. The tankers in the forest leave after 20 real minutes. | Day and night change too fast. `HOURS_PER_MINUTE` in `mission/stage.gd` |
| Data cores are wiped 120 s after the alarm. | Loud attacks are too hard or too easy. `burn_seconds` in `mission/intel.gd` |
| Points: 100 for the main goals, 40 for each optional one, 20 for a capture, 40 for staying unseen, 20 for bringing everyone home. Each point pays 10 credits. | Rewards the wrong style |
| Every goal pays in full once per place, and a quarter after that. On a lost mission it pays half, and the other half once you bring it home. Wins from before there was money don't pay. | Too little for whoever only wants to play one place. `AGAIN` in `autoload/progress.gd` |
| You can call the helicopter before the main goals are done and keep what you've earned so far. A call can't be taken back, and everyone who's alive still has to get on. "Leave mission" pays nothing. | Some people leave by the wrong button |
| Each weapon exists once in the stock, and parts belong to one operator's weapon. What you buy is yours for good, and grenades, kits and charges come back after each mission. | Money has nothing to do in the end. `PRICES` in `mission/stock.gd` |
| Weight is the only limit: 22 kg slow nobody down, 28 kg in Ash's case, and nobody can carry more than 33 kg, where they lose 20% of their speed. What gets used up on the way doesn't make anybody faster. | Heavy packs are too attractive. `SLOWS_BY` in `mission/loadout.gd` |
| The loadout page and the gunsmith refuse what would be too heavy, instead of stopping you at the start. A saved loadout that can't be made any more means the usual one for all four. | After an update, somebody has to pack again |
| The forest opens the ridge and the valley, and both open the stronghold. | You see the later places late |
| For testing, there's at least one of every weapon and part from the start, and four of everything for the pack. Later they'll cost money or a mission: the shop and the list of what each place earns are there already. | Nothing to look forward to. Set `is_gear_open` in `mission/region.gd` to `false` |
| The helicopter waits for everyone who's still alive. | You may wait for a mate |
| No way in leads into a fight within the first 6 s. | None |
| The firing range is open from the start, always by day. Nothing in your pack runs out there, and nobody gets hurt. | None |
| First aid kits, ammunition boxes, the satellite photo and the map on M aren't in the spec. | More to explain |
| The stronghold is the hardest place on purpose, with 24 guards and two snipers. | Frustrating |
| No choice of difficulty until the test with new players asks for one. | Too hard or too easy for some |
| The last win closes the story with one line. | A thin ending |

## Playing together

| Decision | If it's wrong |
| --- | --- |
| One Godot process per room. A crash takes one room only. | 170 MB each at first, up to 400 MB later |
| You hit what you see: the shooter's page finds the hit, and the room checks whether it's possible. Your rounds aren't counted there. | A hacked page can aim perfectly and never run dry |
| The computer steers whoever isn't at the controls. When the leader's person is away or dead, another person leads, and whoever followed the first one follows them. | Leadership may surprise people |
| Everyone picks one of the four in the briefing, and whoever asks first gets them. Whoever dies goes on as the next free one, without a choice. Until somebody new really plays, the computer goes on, so nobody leaves their place because of a newcomer. | Somebody ends up as Lead who wanted to be Vega |
| What the four carry is settled when everyone leaves. People pack for the one they've picked, and the host packs for the computer's mates. Whoever takes over somebody gets what they have. | Someone who joins late can't use their own things until the next mission |
| Everyone packs from their own stock and gets the full pay. The room can't know what somebody owns, only what nobody could carry, and hands out the usual loadout instead. | A hacked page has every weapon |
| Charges on the ground go off for whoever laid them. Everybody can set off the computer's, and that includes yours while you're in the menu. | Two people can't share a trap |
| After 60 s without a key or the mouse, the computer takes over. | Someone who only watches has to click "Resume". `IDLE_SECONDS` in `main.gd` |
| A page that hears nothing for 15 s hangs up and offers to join again. | A very bad connection is cut although it might have come back. `GIVES_UP_SECONDS` in `net/guest.gd` |
| After a hiccup, people catch up at up to 9.6 m/s instead of jumping. | For a moment they're shown up to 3 m behind where they are |
| Sync shots for people: hold your sights on the marked guard, and then somebody counts down. | Takes practice |
| Anyone can order the computer's mates, and the last order counts. An order to a person is only text and a mark on their compass, for 30 s or until they're there. "Regroup" means following whoever said it. | Two people can give orders that contradict each other |
| The room only accepts a mark for something within 25° of where that person looks, with a clear line to it, or in clear view of their drone. | With a very slow connection, a mark may need a second try. `SEES_ANGLE` in `net/room.gd` |
| Everyone who was at the controls gets the win, even in a place they hadn't opened. | A friend who joins in the last seconds gets nothing |
| The host can end a running mission for everyone, after reading that it does. | One click too many |
| A host with a hacked page can make their room load places over and over. | Only their own room breaks, but it keeps the computer busy. A real server needs a limit, in `_on_plan()` in `net/room.gd` |
| Everyone can plan for everyone, before and during the mission, and the last change counts. Time goes on. You can still walk behind the open map, but the mouse belongs to it. | Two people can work against each other, and whoever has the map open doesn't see who's coming |
| Anyone can call the helicopter. That only opens the way out, and nobody has to take it. | Somebody calls it for fun, and nobody can take that back |
| No names, only call signs. Friends share a five-letter code, not a link. | Less personal, but nothing to moderate |
| No pause, no skipping the ride in, and no firing range. | Less to do together |
| Nobody is thrown out for being idle. | A room fills up with people who aren't there |
| One address gets at most half of the rooms. | Friends behind one address, such as a school, may hear that the server is busy |
| The server runs the official Godot editor build, because the smaller server version only comes in a 1.35 GB download. | Slower, and more memory |

## Graphics, speed and sound

| Decision | If it's wrong |
| --- | --- |
| Graphics start on High and go down a step after 5 s below 48 fps. If that doesn't help, they come back. Each mission tries one step better again, unless that was too slow in this visit. | A weak laptop's first mission of each visit is slow for about 5 s. `autoload/pace.gd` |
| After two steps down in vain, the graphics stay as they are until you pick "Automatic" again or reload the page. | A computer that gets slow later needs your help |
| People out of view move their limbs only every fourth frame. | Shadows of people behind you may stutter |
| Levels build themselves when they load. Only the maps for walking are made ahead: after changing a level or a model, run `bake`. A test notices when you forget. | An extra step |
| A zone's download has no version in its name, so the web host has to tell browsers to ask for new files. The server in `docs/server.md` does. | After an update, some players get old zones |
| Only the two nearest new sounds in each frame are heard. | A big fight sounds thin. `STARTS_PER_FRAME` in `world/sounds.gd` |
| A page in the background pauses and falls silent. With friends, the others play on. | None |

## Screens and hints

| Decision | If it's wrong |
| --- | --- |
| Hints appear in every mission until you've done each thing once, and can't be switched off. | Experienced players see a few |
| Whoever does nothing but what the hints say has the drone up and one mate somewhere after about a minute, and a test plays that. The hint about calling the drone home only comes once you've left it behind or its battery is half empty. | Too many hints at the start. The list in `ui/lessons.gd` |
| The map says next to its buttons what the next click does, because the hint about it is gone once it's open. | One more line for people who know |
| Goals are marked at the edge of the screen and on the compass at the top, which also helps people playing together to say where something is. | One more thing to look at |
| Radio lines always show as text. "Describe sounds in text" adds the rest. | More text than some want |
| Setting a key that's taken swaps the two. If a third one gets in the way, the game says which. Ctrl and Cmd can't be used, because browsers need them. | Some layouts take an extra step |
| `F3`, `F9` and `F10` (guards' view, win, lose) only exist in debug builds. | None |

## The dystopian look

The game started as a modern military shooter in bright, low-poly colours. Its look, sound and story changed, and its rules
didn't: layouts, cover, patrols, goals, what guards see and hear, weapons and points are what they were.

| Decision | If it's wrong |
| --- | --- |
| The enemy is a company, Red Horizon, that sells a city its light and listens to everyone in it. The places are now Blackwood relay, Skyhook ridge, Foundry 9 and The Citadel, the general is a director, and papers are data cores. | All of these words are in `mission/region.gd` and the scripts in `world/levels/` |
| Their colour is red, ours is pale cyan. Danger is yellow and black. | `accent` in each level, and `ui/theme.tres` |
| Each level has its own colour of smog, and a city or factories on the horizon. The smog hides nothing that guards could see. | `haze`, `zenith`, `city` and `smog` in each level |
| Nights are lit by the city's own smog, so they're no darker than before. Guards still see as badly as they did. | Night vision is less needed than it should be. `BY_NIGHT` in `world/climate_view.gd` |
| Models have no textures of their own. They share ten materials, and each corner says which one it's made of. | No model can have a picture on it, except for signs and screens |
| Music follows what the guards know: calm, searching or fighting. It gives nothing away that the display doesn't show. | Some people want silence. There's a slider for it in the settings |
| Weapons are still a rifle, an SMG and so on, with the same numbers. They only look newer. | Less futuristic. Energy weapons would be new rules |

## Art and licences

| Decision | If it's wrong |
| --- | --- |
| All models, textures and skylines are our own, built by the scripts in `tools/blender/`. Only the skeleton and the clips come from elsewhere. | A new model means writing code, or making it by hand in Blender |
| Your own files are marked "own work" without a licence. | Nobody else may use them until you pick one |
| The credits quote every licence in Godot, even of parts that a browser may not get. | Longer than needed |

## Put off until later

Decided on 23 December 2026, while planning the second backlog. What there is to build is under
[Later](../BACKLOG-2.md#later) there.

| For now | Later | If it's wrong |
| --- | --- | --- |
| Marks don't fade. Once tagged, an enemy stays marked until they die, wherever they go. | A drone that flies around by itself and keeps track of the enemies. Then it's worth asking again whether marks should fade once nobody sees the enemy. | Seeing somebody once is enough, so a drone that stays in one place only adds whoever comes by later |
| Four operators: Lead, Vega, Kite and Ash. Formation, sync shots, the display and co-op are built for four. | Two more: Anvil, an engineer, and Wren, a medic. Neither name is final. | Until then, nobody is especially good with explosives or at treating others |

## Known small problems

**On your own**

- Switching weapons while aiming makes the forearm jump for one frame.
- Lying down and looking steeply down puts the barrel into the ground.
- Someone who helps doesn't turn towards the person on the ground if a player steers them.
- The weapon may flicker up and down at an unlucky edge of a wall, and a board close by can show the "blocked" sign.
- The SMG, the shotgun and the machine gun fill much of the lower view while aiming with iron sights.
- The crosshair doesn't show when it's on a teammate.
- A mate who's helping somebody starts over when a guard shows up in between.
- Very rarely, a mate gets stuck. It happened once in 51 of the long test walks.
- A caption keeps the distance it started with.
- A few marks overlap from far away, such as the director's and the files'.
- No rain is drawn outside while you stand under a roof.
- On a slow laptop, the picture freezes for about 0.1 s when a mission starts, and for half a second when the graphics
  change for the first time.
- In Firefox and Safari, keys are labelled as on an American keyboard until you set or press one.
- With the game open in two tabs, the last one to save wins.
- A browser from before 2020 shows an empty page.

**With friends**

- Someone who joins late still sees first aid kits that are used up, doesn't see smoke that's already there, and may hear
  an old explosion once. One of Red Horizon's drones that was shot down before falls once more.
- Two people who mark the same guard at the same moment cancel each other out.
- "Ready", clicked just as the host picks another place, counts for the new one.
- Taking over a mate who crouches or lies down counts as having learned it.

**For whoever works on the game**

- `test_squad` and `test_controls` don't press every key.
- A bullet vanishes if whoever fired it is removed.
- An update that brings a new default key can collide with one that a player chose.

## Never tried

- Edge, Safari and a real laptop.
- A real server with a real domain and certificate. The package did run in Docker on a Mac.
- Real players: whether it's fun, fair and easy to learn, and how it sounds. A bot wins about nine in ten missions, with
  [eight different sets of loadouts](research.md#what-a-bot-made-of-it), but it knows every rule, aims like a machine, and
  never gets impatient.
- Firing while helping, getting up under a low ceiling, and switching weapons in the middle of a reload.
