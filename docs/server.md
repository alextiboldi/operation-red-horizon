# Server guide

Playing alone needs no server: any web host can serve `build/web`. Playing together does. Missions with friends run on
a server that's always on, which decides who gets hit, what guards do and what's done.

## What runs there

```text
browser ── HTTPS and WSS ── Caddy ──┬── the page's files
                                    └── lobby.py ──┬── room ABCDE (a Godot process)
                                                   └── room FGHJK
```

- **Caddy** gets the certificate, serves the page, and passes `/new` and `/join/ABCDE` on to the lobby.
- **The lobby** (`server/lobby.py`) starts a Godot process for every room, and connects pages to it.
- **A room** (`net/`) runs one mission after the other for up to four people. It closes a minute after everyone has left.

## On your own computer

`uv run tools/web.py serve` starts a lobby too. Open http://localhost:8060 in two windows, choose **Play together** in
both, and type the first window's code into the second.

## Setting up a server

You need a Linux server with [Docker](https://docs.docker.com/engine/install/) 27 or newer, a domain that points to it,
and ports 80 and 443 open.

1. Build the game. This also packs `build/server`, which holds everything the server needs:

   ```sh
   uv run tools/web.py build
   ```

2. Copy that folder to the server:

   ```sh
   rsync --archive --delete build/server/ you@play.example.com:red-horizon/
   ```

3. On the server, start it with your domain:

   ```sh
   cd red-horizon
   DOMAIN=play.example.com docker compose up --build --force-recreate --detach
   ```

4. Open `https://play.example.com`.

To update the game, do the same again. That closes every room, so pick a quiet moment. Tell your friends to reload the
page: the game only asks them to when the old page can't talk to the new rooms any more.

`docker compose logs rooms` shows what happens in every room, each line with the room's code in front. The only logs
that ever mention a visitor's address are Caddy's, when something goes wrong with their request.

## How big it has to be

With four people in a mission, a room takes a quarter of a core of an Apple M4 Max, so expect most of a core on a small
rented server. It starts with 170 MB of memory, grows to about 400 MB over many missions, and stays there.

The lobby opens four rooms at most, and `compose.yaml` gives all of them together 2 GB. To change that:

- On a server with fewer than four cores, put `--most-rooms` and the number of its cores before `godot` in the lobby's
  command, such as `--most-rooms, "2"`.
- For more than four rooms, do the same, and raise `mem_limit` by 400 MB for each.

## With the page somewhere else

The page can stay on itch.io, for example, while the rooms run on your server:

1. In `project.godot`, set `server_url="wss://play.example.com"` under `[red_horizon]`, and build again.
2. Browsers tell the lobby which site a page comes from, and it only lets in pages from your own domain. Add the other
   one in `compose.yaml`: another `--origin`, with the address of the frame that the game runs in. In the browser's
   developer tools, that's `location.origin` on the game's own page.

## What keeps it safe

| Against | What's there |
| --- | --- |
| Eavesdropping | Caddy encrypts everything, and rooms only listen inside their container |
| Pages from other sites | The lobby refuses every origin it wasn't given |
| Too many rooms or visitors | 4 rooms and 200 connections. For each address, 2 rooms, 8 connections and 20 attempts a minute. |
| Floods | A page can send 64 KB a second. Someone who leaves 128 KB of answers unread is thrown out. All rooms together get 2 GB of memory. |
| Rooms that never end | A room closes after 12 hours, or after a minute without anyone |
| Guessed codes | 20 attempts a minute against 8 million codes |
| Junk | A room checks every message for its size, types and values. Someone who sends 21 bad ones, or more than 150 in a second, is thrown out. |
| Cheats | A room only believes what's possible: how fast someone moves, that no wall is in the way, how often a weapon fires, and how close to its target a hit was. A hacked page can still aim perfectly, or never run out of ammunition. |
| Bugs in all of this | Apart from the certificates, the containers can't write to their disk. They run without any privileges, except that Caddy may open ports 80 and 443. The rooms don't run as root. |
