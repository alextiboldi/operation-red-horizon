# Test with new players

Stories 8.3 and 18.5 are done when five people who have never seen the game finish the first mission without help. That's
the only way to find out whether the hints work, whether people lead their squad or just walk ahead of it, and whether the
game is too hard or too easy. So far only a bot has judged that.

## Before

1. For testing, every weapon and part is there from the start, which is a lot to choose from for somebody new. To try the
   game as it's meant to be, set `is_gear_open` in `mission/region.gd` to `false` first.
2. Build the game and start it:

   ```sh
   uv run tools/web.py build
   uv run tools/web.py serve
   ```

3. For each player, open http://localhost:8060 in a new private window. The game remembers which hints somebody has
   followed, and a private window forgets that once it's closed.
4. Hand over a mouse. A touchpad makes aiming a different game.

Players with their own computer need the game on a web host first.

## During

Say only this: "Please play until you've won the first mission. Tell me what you're thinking. I can't answer questions
until you're done."

Then stay quiet, even when it hurts, and fill in a line:

| Player | Crouched | Tagged a guard | Fired a sync shot | Left the drone up there | Sent one mate somewhere | Planned on the map | Tries until the win | Minutes | Stuck at |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | | | | | | | | |
| 2 | | | | | | | | | |
| 3 | | | | | | | | | |
| 4 | | | | | | | | | |
| 5 | | | | | | | | | |

If someone gives up, or asks for help a second time, stop there. That counts as not finished.

## After

Ask four questions, and write down the answers word for word:

1. What did you tell your squad to do, and did they do it?
2. When didn't you know what to do next?
3. What did you find unfair?
4. What would you tell a friend before they start?

## What to do with it

- **Nobody did what a hint says:** it comes at the wrong moment or uses the wrong words. All of them are in the list at the
  top of `ui/lessons.gd`.
- **They told the squad nothing:** the orders are too hidden. The first ones to look at are the hints `orders` and `hover`,
  and when they show up.
- **The squad didn't do it:** write down where and what, then play the same mission with F3, which shows what everyone sees.
- **They know what to do, but lose:** the first levers are `damage_share` and `recovers_to` in `squad/mate.tscn`, which
  say how much the squad can take, and `first_error` and `settled_error` of the `Gunner` in `enemy/guard.tscn`, which say
  by how many degrees guards miss.
- **They win without trying:** the same levers, the other way.

After changing one of those, run `uv run tools/web.py play`, which shows what it does to every mission. After changing a
weapon, a weight or a loadout, run `uv run tools/web.py balance`.
