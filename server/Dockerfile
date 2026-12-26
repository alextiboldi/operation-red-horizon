# The lobby and the rooms it starts. `uv run tools/web.py build` puts everything it needs next to it. See docs/server.md.

FROM python:3.14-slim-trixie AS godot
ARG TARGETARCH
# The checksums are those of the official release: https://github.com/godotengine/godot-builds/releases/tag/4.8-stable
RUN python3 - <<PYTHON
import hashlib, io, urllib.request, zipfile
name, right = {
	"amd64": ("linux.x86_64", "df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893"),
	"arm64": ("linux.arm64", "0d9b5588338eec74d190e0b48f2c5667a67dbfc6571be2ef1372a1363fdda8eb"),
}["$TARGETARCH"]
release = "https://github.com/godotengine/godot-builds/releases/download/4.8-stable"
data = urllib.request.urlopen(f"{release}/Godot_v4.8-stable_{name}.zip", timeout=300).read()
if hashlib.sha256(data).hexdigest() != right:
	raise SystemExit("this isn't the Godot that was released")
with open("/usr/local/bin/godot", "wb") as file:
	file.write(zipfile.ZipFile(io.BytesIO(data)).read(f"Godot_v4.8-stable_{name}"))
PYTHON
RUN chmod 755 /usr/local/bin/godot

FROM python:3.14-slim-trixie
# Without it, Godot complains about missing fonts in every room's log.
RUN apt-get update && apt-get install --yes --no-install-recommends libfontconfig1 && rm -rf /var/lib/apt/lists/*
COPY --from=godot /usr/local/bin/godot /usr/local/bin/godot
WORKDIR /game
COPY lobby.py game.pck ./
# Godot keeps its logs at home, and /tmp is the only place where it may write.
ENV HOME=/tmp
USER 1000:1000
CMD ["python3", "lobby.py", "--host", "0.0.0.0", "godot", "--headless", "--main-pack", "game.pck", "res://net/room.tscn", "--"]
