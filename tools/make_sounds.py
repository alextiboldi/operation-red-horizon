# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "scipy", "soundfile>=0.13"]
# ///
"""Makes every file in sounds/ and sounds/sources.tsv.

Run: uv run --script tools/make_sounds.py RAW_DIR [GROUP ...]
RAW_DIR holds the downloaded recordings under the names in RAW (see the URLs there). A group is one of the functions in
GROUPS, or a single gun in GUNS. Without any, it makes all. The ones in SYNTHETIC need no recordings, so there RAW_DIR may
be anything.
"""
import io
import sys
import zlib
from functools import lru_cache
from math import gcd
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, lfilter, resample_poly, sosfilt

SEED = 1944
HI, LO = 44100, 22050
OUT = Path(__file__).resolve().parent.parent / "sounds"

FFL = "https://archive.org/download/the-free-firearm-sound-effects-library-by-still-north-media/Prepared%20SFX%20Library.zip/Prepared%20SFX%20Library%2F"
FFL_BY = "The Free Firearm Sound Library, Still North Media"
NPS = "https://www.nps.gov/yell/learn/photosmultimedia/"
WIKI = "https://commons.wikimedia.org/wiki/File:"
PD = "public domain"

# raw file name -> (URL, author, licence)
RAW = {
	**{f"{n}.wav": (FFL + d + f"%2F{n}.wav", FFL_BY, "CC0") for n, d in [
		("D_32P", "AR-15"), ("D_24P", "AR-15"), ("X_39P", "Walther%20PPQ"), ("X_31P", "Walther%20PPQ"),
		("G_31P", "Carl%20Gustav%20M45"), ("G_20P", "Carl%20Gustav%20M45"), ("W_29P", "Tikka"), ("W_24P", "Tikka"),
		("O_21P", "Nova"), ("O_17P", "Nova"), ("C_28P", "AK-47"), ("C_31P", "AK-47"), ("U_19P", "SKS"), ("U_14P", "SKS"),
		("M_26P", "Mosin%20Nagant"), ("M_21P", "Mosin%20Nagant"), ("T_27P", "Savage%2010%20.300%20Blackout"), ("T_17P", "Savage%2010%20.300%20Blackout")]},
	"thunder.mp3": (NPS + "sounds-thunder.htm", "National Park Service", PD),
	"fire.mp3": (NPS + "sounds-fire.htm", "National Park Service", PD),
	"dawn.mp3": (NPS + "sounds-dawnchorus.htm", "National Park Service", PD),
	"heli.mp3": ("https://archive.org/details/SoundOfAnArmyHelicopterFlyingBy", "archive.org uploader", PD),
	"crickets.mp3": ("https://archive.org/details/crickets-at-night-d.-d.-teoli-jr.-1", "D.D. Teoli Jr.", "Public Domain Mark 1.0"),
	"boom150.ogg": (WIKI + "Explosions-LS100150.ogg", "Fg2", PD),
	"boom152.ogg": (WIKI + "Explosions-LS100152.ogg", "Fg2", PD),
	"boom155.ogg": (WIKI + "Explosions-LS100155.ogg", "Fg2", PD),
	"rain.ogg": (WIKI + "Rain_(1).ogg", "ezwa", PD),
}

raw_dir = Path()
used: list[str] = []
rows: list[tuple] = []
rng = np.random.default_rng(SEED)


def seed(name):
	global rng
	rng = np.random.default_rng([SEED, zlib.crc32(name.encode())])


# ---------- basics ----------

def n_of(sec, sr):
	return int(round(sec * sr))


def db(x):
	return 20 * np.log10(max(float(x), 1e-9))


def rms(x):
	return np.sqrt(np.mean(x * x))


def filt(x, sr, kind, f, order=2):
	return sosfilt(butter(order, f, kind, fs=sr, output="sos"), x)


def lp(x, sr, f, order=2):
	return filt(x, sr, "lowpass", f, order)


def hp(x, sr, f, order=2):
	return filt(x, sr, "highpass", f, order)


def bp(x, sr, lo, hi, order=2):
	return filt(x, sr, "bandpass", [lo, hi], order)


def noise(sec, sr):
	return rng.standard_normal(n_of(sec, sr))


def env(sec, sr, attack, tau):
	t = np.arange(n_of(sec, sr)) / sr
	return np.minimum(t / max(attack, 1e-5), 1) * np.exp(-t / tau)


def burst(sec, sr, lo, hi, tau, attack=0.0008):
	x = bp(noise(sec, sr), sr, lo, min(hi, sr * 0.45)) * env(sec, sr, attack, tau)
	return x / (np.abs(x).max() + 1e-9)


def tone(sec, sr, f0, f1=None, tau=None, attack=0.002):
	n = n_of(sec, sr)
	f = np.linspace(f0, f0 if f1 is None else f1, n)
	x = np.sin(2 * np.pi * np.cumsum(f) / sr)
	return x * env(sec, sr, attack, tau or 1e9)


def ring(sec, sr, freqs, tau, attack=0.0005):
	t = np.arange(n_of(sec, sr)) / sr
	x = sum(np.sin(2 * np.pi * f * rng.uniform(0.96, 1.04) * t + rng.uniform(0, 1)) * np.exp(-t / (tau * rng.uniform(0.6, 1.2))) / (1 + i * 0.4) for i, f in enumerate(freqs))
	x *= np.minimum(t / attack, 1)
	return x / (np.abs(x).max() + 1e-9)


def mix(sec, sr, *parts):
	"""parts are (time, gain, signal)."""
	out = np.zeros(n_of(sec, sr))
	for at, gain, x in parts:
		i = n_of(at, sr)
		m = min(len(x), len(out) - i)
		if m > 0:
			out[i:i + m] += gain * x[:m]
	return out


def click(sr, bright=1.0, tau=0.012):
	"""A small metal mechanism hit."""
	freqs = np.array([1350, 2300, 3700, 5200]) * bright * rng.uniform(0.85, 1.15)
	return mix(0.08, sr, (0, 0.7, ring(0.08, sr, freqs, tau)), (0, 0.8, burst(0.03, sr, 1500 * bright, 8000, 0.003)), (0, 0.4, burst(0.05, sr, 200, 900, 0.01)))


def scrape(sec, sr, lo, hi):
	n = n_of(sec, sr)
	x = bp(noise(sec, sr), sr, lo, hi) * np.sin(np.linspace(0, np.pi, n)) ** 0.7
	x *= 0.6 + 0.4 * lp(noise(sec, sr), sr, 60) * 8
	return x / (np.abs(x).max() + 1e-9)


def rustle(sec, sr, lo, hi, density, grain=0.008):
	parts = [(rng.uniform(0, sec - grain * 3), rng.uniform(0.15, 1) ** 2, burst(grain * 3, sr, lo * rng.uniform(0.8, 1.4), hi, grain * rng.uniform(0.3, 1.2), 0.001)) for _ in range(int(density * sec))]
	x = mix(sec, sr, *parts)
	return x / (np.abs(x).max() + 1e-9)


def reverb(x, sr, sec, tau, cut, wet, slaps=()):
	ir = lp(noise(sec, sr), sr, cut) * env(sec, sr, 0.02, tau)
	ir *= wet / (np.sqrt(np.sum(ir * ir)) + 1e-9)
	for at, gain in slaps:
		m = n_of(0.03, sr)
		i = n_of(at, sr)
		ir[i:i + m] += gain * lp(noise(0.03, sr), sr, cut) * np.exp(-np.arange(m) / (0.008 * sr)) * 0.25
	ir[0] = 1
	return fftconvolve(x, ir)


def fit(x, sec, sr):
	n = n_of(sec, sr)
	return x[:n] if len(x) >= n else np.pad(x, (0, n - len(x)))


def onset(x, sr, thresh=0.12, lead=0.001):
	i = int(np.argmax(np.abs(x) > thresh * np.abs(x).max()))
	return x[max(0, i - n_of(lead, sr)):]


def soft(x, drive):
	x = x / (np.abs(x).max() + 1e-9)
	return np.tanh(x * drive) / np.tanh(drive)


# ---------- raw input ----------

def vorbis_only(data):
	"""Drops other Ogg streams (libsndfile refuses a file with a Skeleton track)."""
	keep, out, i = set(), [], 0
	while data[i:i + 4] == b"OggS":
		head = 27 + data[i + 26]
		end = i + head + sum(data[i + 27:i + head])
		serial = data[i + 14:i + 18]
		if data[i + head:i + head + 7] == b"\x01vorbis":
			keep.add(serial)
		if serial in keep:
			out.append(data[i:end])
		i = end
	return io.BytesIO(b"".join(out))


@lru_cache(maxsize=None)
def load_raw(name, sr):
	path = raw_dir / name
	x, r = sf.read(vorbis_only(path.read_bytes()) if path.suffix == ".ogg" else path, always_2d=True)
	x = x.mean(axis=1)
	g = gcd(r, sr)
	return resample_poly(x, sr // g, r // g) if r != sr else x


def rec(name, sr, start=0.0, sec=None):
	used.append(name)
	x = load_raw(name, sr)
	i = n_of(start, sr)
	return x[i:] if sec is None else x[i:i + n_of(sec, sr)].copy()


def shot(name, sr, index, sec):
	"""The index-th separate shot in a recording of several."""
	x = rec(name, sr)
	hot = np.flatnonzero(np.abs(x) > 0.4 * np.abs(x).max())
	starts = [hot[0]]
	for i in hot[1:]:
		if i - starts[-1] > sr * 1.0:
			starts.append(i)
	i = starts[index % len(starts)]
	i = max(0, i - n_of(0.02, sr))
	return onset(x[i:i + n_of(sec + 0.05, sr)], sr, 0.15)


# ---------- output ----------

def save(name, x, sr, peak=None, loud=None, loop=False, fade=None):
	x = np.asarray(x, float)
	x = x - x.mean()
	if not loop:
		x = onset(x, sr, 0.025)
		a = n_of(0.0005, sr)
		x[:a] *= np.linspace(0, 1, a)
		b = min(len(x), n_of(fade or max(0.008, len(x) / sr * 0.2), sr))
		x[-b:] *= np.linspace(1, 0, b) ** 2
	ceil = 10 ** (-1 / 20)
	if loud is None:
		x *= 10 ** (peak / 20) / (np.abs(x).max() + 1e-9)
	else:
		x *= 10 ** (loud / 20) / (rms(x) + 1e-9)
		# spiky sounds: squash the peaks and make up the lost loudness
		for _ in range(6):
			if np.abs(x).max() <= ceil:
				break
			x = ceil * np.tanh(x / ceil)
			x *= 10 ** (loud / 20) / (rms(x) + 1e-9)
		x *= min(1, ceil / np.abs(x).max())
	ogg = loop or len(x) > 1.5 * sr
	path = OUT / f"{name}.{'ogg' if ogg else 'wav'}"
	if ogg:
		# Vorbis overshoots a little, so leave headroom for loud files
		x *= min(1, 10 ** (-1.3 / 20) / np.abs(x).max())
		sf.write(path, x, sr, format="OGG", subtype="VORBIS", compression_level=0.7)
	else:
		# triangular dither
		d = (rng.random(len(x)) - rng.random(len(x))) / 32768
		sf.write(path, np.clip(x + d, -1, 1), sr, subtype="PCM_16")
	y, _ = sf.read(path)
	assert np.abs(y).max() < 0.999, f"{name} clips"
	assert rms(y) > 1e-4, f"{name} is silent"
	src = sorted(set(used))
	if src:
		origin = "; ".join(f"{RAW[s][0]} by {RAW[s][1]}" for s in src) + " (processed by tools/make_sounds.py)"
		licence = "; ".join(sorted({RAW[s][2] for s in src}))
	else:
		origin, licence = "made by tools/make_sounds.py", "own work"
	rows.append((path.name, origin, licence, f"{len(y) / sr:.3f}", f"{db(np.abs(y).max()):.1f}", f"{db(rms(y)):.1f}"))
	used.clear()


# ---------- weapons ----------

# name: near file, mid file, near s, far s, quiet s, far cutoff Hz, thump Hz, and for a deeper voice how much slower it plays
GUNS = {
	"rifle": ("D_32P", "D_24P", 0.75, 1.75, 0.28, 750, 75),
	"pistol": ("X_39P", "X_31P", 0.5, 1.35, 0.22, 950, 110),
	"smg": ("G_31P", "G_20P", 0.45, 1.3, 0.2, 900, 100),
	"sniper": ("W_29P", "W_24P", 1.0, 2.0, 0.38, 600, 60),
	"shotgun": ("O_21P", "O_17P", 0.85, 1.65, 0.34, 520, 65),
	"heavy": ("C_28P", "C_31P", 0.65, 1.7, 0.3, 560, 55),
	"marksman": ("U_19P", "U_14P", 0.9, 1.9, 0.34, 640, 65),
	"carbine": ("T_27P", "T_17P", 0, 0, 0.22, 700, 80),
	"cannon": ("M_26P", "M_21P", 1.4, 2.8, 0.5, 420, 42, 1.5),
}
BIG = ("heavy", "shotgun", "sniper", "marksman", "cannon")


def weapons(which=tuple(GUNS)):
	for gun in which:
		near, mid, near_s, far_s, quiet_s, cut, thump, *slower = GUNS[gun]
		slow = slower[0] if slower else 1.0
		take = lambda file, index, sec: shot(file + ".wav", round(HI * slow), index, sec / slow)
		big = gun in BIG
		seed(gun)
		sr = HI
		# One that's always suppressed has no loud shot.
		if far_s:
			x = hp(take(near, 0, near_s), sr, 45)
			x = fit(x, near_s, sr)
			crack = hp(x, sr, 2500) * env(near_s, sr, 0.0002, 0.02)
			body = lp(x, sr, 400) * env(near_s, sr, 0.001, 0.12)
			y = soft(x, 2.6) + 0.9 * crack / (np.abs(crack).max() + 1e-9) + (0.35 if big else 0.15) * body / (np.abs(body).max() + 1e-9)
			y = fit(reverb(y, sr, near_s, near_s * 0.22, 3500, 0.25), near_s, sr)
			save(f"{gun}_near", y, sr, peak=-1)

			m = fit(take(mid, 0, 1.0), 0.7, sr)
			m = hp(lp(m, sr, cut, 3), sr, 120)
			m /= np.abs(m).max()
			boom = tone(0.4, sr, thump * 1.5, thump * 0.7, 0.09, 0.004)
			dry = mix(0.7, sr, (0, 1.0, m), (0, 0.35, boom))
			y = reverb(dry, sr, far_s, far_s * 0.3, cut * 0.8, 1.1, [(0.23, 0.9), (0.47, 0.6), (0.81, 0.45), (1.15, 0.25)])
			y = hp(lp(fit(y, far_s, sr), sr, cut * 1.4), sr, 90)
			save(f"{gun}_far", y, sr, peak=-6, fade=far_s * 0.35)

		x = fit(take(near, 1, quiet_s), quiet_s, sr)
		muffled = bp(x, sr, 150, 1800) * env(quiet_s, sr, 0.001, 0.025)
		muffled /= np.abs(muffled).max()
		parts = [(0, 0.8, muffled), (0, 0.45 if big else 0.3, burst(quiet_s, sr, 700, 5000, quiet_s * 0.12, 0.004)),
			(0.004, 0.55, click(sr, 0.8 if big else 1.1)), (quiet_s * 0.3, 0.5, click(sr, 0.9 if big else 1.25, 0.009))]
		if big:
			parts.append((0, 0.5, tone(0.15, sr, thump * 2, thump, 0.04)))
		save(f"{gun}_quiet", mix(quiet_s, sr, *parts), sr, peak=-9 if big else -11)


def mechanics():
	sr = LO * 2

	def make(name, sec, peak, *parts):
		save(name, mix(sec, sr, *parts), sr, peak=peak)

	seed("grenade_launcher")
	make("grenade_launcher", 0.6, -3,
		(0, 1.0, tone(0.35, sr, 210, 80, 0.07)), (0, 0.6, ring(0.4, sr, [165, 330, 610], 0.07)),
		(0, 0.5, burst(0.2, sr, 200, 2500, 0.025)), (0.002, 0.3, click(sr, 0.7)), (0.02, 0.2, burst(0.5, sr, 100, 900, 0.12, 0.02)))
	seed("dry_fire")
	make("dry_fire", 0.14, -8, (0, 1.0, click(sr, 1.2, 0.007)), (0.045, 0.3, click(sr, 1.6, 0.004)))
	seed("reload_out")
	make("reload_out", 0.38, -7, (0, 0.8, click(sr, 1.0)), (0.07, 0.4, scrape(0.16, sr, 900, 4500)), (0.23, 0.7, click(sr, 0.65, 0.02)))
	seed("reload_in")
	make("reload_in", 0.36, -6, (0, 0.35, scrape(0.14, sr, 700, 3800)), (0.14, 1.0, click(sr, 0.6, 0.02)),
		(0.14, 0.6, burst(0.1, sr, 80, 500, 0.02)), (0.22, 0.45, click(sr, 1.3, 0.008)))
	seed("reload_bolt")
	make("reload_bolt", 0.45, -5, (0, 0.8, click(sr, 1.0)), (0.04, 0.45, scrape(0.14, sr, 1200, 6000)),
		(0.18, 0.7, click(sr, 0.8)), (0.24, 0.35, scrape(0.09, sr, 1500, 6500)), (0.33, 1.0, click(sr, 0.75, 0.018)))
	seed("weapon_swap")
	make("weapon_swap", 0.45, -9, (0, 0.55, rustle(0.4, sr, 500, 5000, 90)), (0.06, 0.5, click(sr, 0.7)), (0.28, 0.8, click(sr, 1.0)))
	seed("aim_up")
	make("aim_up", 0.22, -15, (0, 0.8, rustle(0.18, sr, 400, 3500, 120)), (0.12, 0.45, click(sr, 1.4, 0.005)))


def bullets():
	sr = LO * 2
	for k, (f0, f1, sec) in enumerate([(5200, 1300, 0.28), (4200, 900, 0.34), (6500, 2000, 0.22)], 1):
		seed(f"whizz_{k}")
		n = n_of(sec, sr)
		t = np.arange(n) / sr
		f = f1 + (f0 - f1) / (1 + np.exp((t - sec * 0.35) * 45))
		# swept resonator
		x = noise(sec, sr)
		y = np.zeros(n)
		low = band = 0.0
		for i in range(n):
			g = 2 * np.sin(np.pi * f[i] / sr)
			low += g * band
			band += g * (x[i] - low - 0.12 * band)
			y[i] = band
		shape = np.minimum(t / 0.003, 1) * (0.35 + np.exp(-((t - sec * 0.32) / (sec * 0.16)) ** 2)) * np.exp(-t / (sec * 0.7))
		y = y / np.abs(y).max() * shape + 0.25 * np.sin(2 * np.pi * np.cumsum(f * 0.5) / sr) * shape
		y += 0.7 * fit(burst(0.02, sr, 3000, 12000, 0.002), sec, sr)
		save(f"whizz_{k}", y, sr, peak=-6)
	for k in (1, 2):
		seed(f"impact_dirt_{k}")
		save(f"impact_dirt_{k}", mix(0.3, sr, (0, 1.0, burst(0.2, sr, 70, 700, 0.025)), (0, 0.6, burst(0.1, sr, 800, 5000, 0.012)),
			(0.02, 0.35, rustle(0.25, sr, 1500, 7000, 100, 0.004))), sr, peak=-6)
		seed(f"impact_metal_{k}")
		base = 620 if k == 1 else 910
		save(f"impact_metal_{k}", mix(0.45, sr, (0, 1.0, ring(0.45, sr, [base, base * 2.32, base * 3.87, base * 5.9, base * 8.1], 0.11)),
			(0, 0.8, burst(0.03, sr, 2000, 12000, 0.003))), sr, peak=-5)
	seed("impact_wood")
	save("impact_wood", mix(0.22, sr, (0, 1.0, ring(0.2, sr, [240, 610, 1180, 1900], 0.022)), (0, 0.8, burst(0.04, sr, 900, 6000, 0.005)),
		(0.012, 0.3, rustle(0.1, sr, 1500, 6000, 150, 0.003))), sr, peak=-6)
	seed("impact_body")
	save("impact_body", mix(0.2, sr, (0, 1.0, burst(0.18, sr, 60, 350, 0.03, 0.002)), (0, 0.7, tone(0.15, sr, 120, 60, 0.03)),
		(0.004, 0.45, burst(0.1, sr, 400, 1800, 0.014, 0.004))), sr, peak=-6)


def explosions():
	sr = HI
	seed("explosion_near")
	x = onset(rec("boom155.ogg", sr, 4.9, 2.3), sr, 0.3)
	x = fit(x / np.abs(x).max(), 2.2, sr) * env(2.2, sr, 0.0005, 0.75)
	y = mix(2.2, sr, (0, 1.0, soft(x, 2.0)), (0, 0.7, tone(1.0, sr, 85, 32, 0.28)), (0, 0.6, burst(0.3, sr, 1500, 14000, 0.03)),
		(0.25, 0.12, rustle(1.4, sr, 1000, 6000, 40, 0.006)))
	save("explosion_near", soft(y, 1.3), sr, peak=-1, fade=0.7)

	seed("explosion_far")
	x = onset(rec("boom152.ogg", sr, 3.8, 2.6), sr, 0.3)
	x = lp(fit(x / np.abs(x).max(), 2.4, sr) * env(2.4, sr, 0.004, 0.8), sr, 380, 3)
	y = mix(2.4, sr, (0, 1.0, x / np.abs(x).max()), (0, 0.6, tone(0.9, sr, 60, 30, 0.25, 0.004)))
	y = fit(reverb(y, sr, 2.0, 0.6, 260, 1.2, [(0.3, 0.8), (0.7, 0.5), (1.3, 0.3)]), 3.0, sr)
	save("explosion_far", hp(lp(y, sr, 600), sr, 55), sr, peak=-6, fade=1.2)

	seed("breach")
	x = onset(rec("boom152.ogg", sr, 0.5, 1.0), sr, 0.3)
	x = fit(x / np.abs(x).max(), 0.9, sr) * env(0.9, sr, 0.0005, 0.18)
	y = mix(0.9, sr, (0, 0.8, x), (0, 1.0, burst(0.2, sr, 1800, 16000, 0.018, 0.0002)), (0, 0.5, tone(0.3, sr, 120, 45, 0.07)),
		(0.03, 0.2, ring(0.6, sr, [430, 1020, 2150], 0.12)), (0.12, 0.2, rustle(0.6, sr, 1800, 9000, 60, 0.004)))
	save("breach", soft(y, 1.5), sr, peak=-1)

	seed("mortar_launch_far")
	y = mix(0.5, sr, (0, 1.0, tone(0.3, sr, 120, 55, 0.07, 0.004)), (0, 0.7, burst(0.25, sr, 60, 450, 0.04, 0.004)), (0, 0.25, ring(0.3, sr, [140, 285], 0.06, 0.004)))
	y = fit(reverb(y, sr, 1.3, 0.4, 350, 0.9, [(0.35, 0.8), (0.75, 0.4)]), 1.7, sr)
	save("mortar_launch_far", lp(y, sr, 600), sr, peak=-7, fade=0.7)

	seed("mortar_whistle")
	sr = LO
	sec = 1.5
	n = n_of(sec, sr)
	t = np.arange(n) / sr
	f = 650 + 1750 * (1 - t / sec) ** 1.4 + 14 * np.sin(2 * np.pi * 11 * t)
	phase = 2 * np.pi * np.cumsum(f) / sr
	air = lp(noise(sec, sr), sr, 90)
	y = np.sin(phase) + 0.18 * np.sin(2 * phase) + 2.5 * air / air.std() * 0.12 * np.sin(phase * 1.01)
	y *= (0.3 + 0.7 * (t / sec) ** 1.5) * np.minimum(t / 0.004, 1)
	save("mortar_whistle", y, sr, peak=-7, fade=0.04)


def thunder():
	sr = LO
	for k, start in enumerate((11.0, 77.5), 1):
		seed(f"thunder_{k}")
		x = lp(hp(rec("thunder.mp3", sr, start, 7.0), sr, 28), sr, 1800, 3)
		x = onset(x, sr, 0.25)
		x = fit(x, 5.0, sr)
		# a sharper front, so it starts at once
		x[:n_of(0.6, sr)] += 0.5 * np.abs(x).max() * burst(0.6, sr, 80, 1600, 0.12, 0.003)
		save(f"thunder_{k}", x, sr, peak=-3, fade=1.8)


def footsteps():
	sr = LO
	for surface in ("grass", "concrete", "metal", "wood", "snow"):
		for k in range(1, 5):
			name = f"step_{surface}_{k}"
			seed(name)
			sec = rng.uniform(0.15, 0.23)
			toe = rng.uniform(0.045, 0.075)
			v = rng.uniform(0.85, 1.15)
			if surface == "grass":
				parts = [(0, 0.7, burst(0.1, sr, 90, 600 * v, 0.018, 0.004)), (0, 0.8, rustle(sec, sr, 900 * v, 7000, 260, 0.005)), (toe, 0.45, burst(0.07, sr, 1500, 6000 * v, 0.016, 0.006))]
			elif surface == "concrete":
				parts = [(0, 1.0, burst(0.05, sr, 700 * v, 5000, 0.006)), (0, 0.8, burst(0.1, sr, 70, 320 * v, 0.014)), (toe, 0.55, burst(0.05, sr, 1200 * v, 7000, 0.007)), (toe + 0.01, 0.18, rustle(0.08, sr, 2500, 8000, 200, 0.003))]
			elif surface == "metal":
				parts = [(0, 0.8, burst(0.08, sr, 80, 900, 0.012)), (0, 0.8, ring(sec, sr, [330 * v, 870 * v, 1610 * v, 2730 * v], 0.045)), (toe, 0.45, ring(sec - toe, sr, [520 * v, 1340 * v, 2250 * v], 0.035)), (toe, 0.3, burst(0.03, sr, 2000, 8000, 0.004))]
			elif surface == "wood":
				parts = [(0, 1.0, ring(sec, sr, [125 * v, 290 * v, 540 * v, 950 * v], 0.028)), (0, 0.5, burst(0.04, sr, 500, 3500, 0.006)), (toe, 0.5, ring(sec - toe, sr, [180 * v, 410 * v, 720 * v], 0.022)), (toe, 0.25, burst(0.03, sr, 900, 4000, 0.004))]
			else:
				n = n_of(sec, sr)
				crunch = rustle(sec, sr, 1100 * v, 6500, 700, 0.0025) * np.minimum(np.linspace(0, 8, n), 1) * np.linspace(1, 0.35, n)
				parts = [(0, 0.8, crunch), (0, 0.5, burst(0.14, sr, 120, 900 * v, 0.04, 0.008)), (toe, 0.3, burst(0.09, sr, 700, 2200 * v, 0.03, 0.015))]
			save(name, mix(sec, sr, *parts), sr, loud=-20)


def bodies():
	sr = LO
	for k in (1, 2):
		seed(f"crawl_{k}")
		save(f"crawl_{k}", mix(0.7, sr, (0, 0.7, scrape(0.55, sr, 300, 2500)), (0, 0.6, rustle(0.6, sr, 800, 5000, 90)),
			(0.25 + 0.08 * k, 0.6, burst(0.18, sr, 70, 500, 0.04, 0.01))), sr, loud=-24)
		seed(f"bodyfall_{k}")
		save(f"bodyfall_{k}", mix(0.6, sr, (0, 1.0, burst(0.25, sr, 50, 380, 0.05, 0.003)), (0, 0.6, tone(0.2, sr, 95, 45, 0.05)),
			(0.0, 0.3, rustle(0.45, sr, 700, 4500, 80)), (0.1 + 0.05 * k, 0.65, burst(0.22, sr, 60, 600, 0.045, 0.004)),
			(0.16 + 0.07 * k, 0.2, click(sr, 0.5))), sr, loud=-20)
		seed(f"foliage_{k}")
		n = n_of(0.8, sr)
		x = rustle(0.8, sr, 1800, 9000, 170, 0.007) * (np.sin(np.linspace(0.25, np.pi, n)) + 0.3 * np.sin(np.linspace(0, 3 * k * np.pi, n)) ** 2)
		save(f"foliage_{k}", x, sr, loud=-24)


def interface():
	sr = LO

	def make(name, sec, loud, *parts):
		save(name, mix(sec, sr, *parts), sr, loud=loud)

	def note(f, sec, tau=None):
		"""Glass rather than a flute: the overtones don't fit, and die first."""
		at = np.arange(n_of(sec, sr)) / sr
		x = np.sin(2 * np.pi * f * at + 1.1 * np.exp(-at / 0.018) * np.sin(2 * np.pi * f * 2.76 * at)) * env(sec, sr, 0.002, tau or 1e9)
		x = x + 0.35 * tone(sec, sr, f / 2, tau=(tau or 1) * 1.3, attack=0.004)
		r = n_of(0.008, sr)
		x[-r:] *= np.linspace(1, 0, r)
		return x

	seed("ui")
	thud = lambda f, sec: tone(sec, sr, f * 1.6, f, sec / 4, 0.001)
	make("ui_click", 0.09, -18, (0, 0.8, note(1175, 0.05, 0.01)), (0, 0.5, burst(0.02, sr, 2500, 8000, 0.003)), (0, 0.9, thud(130, 0.08)))
	make("ui_back", 0.13, -18, (0, 0.8, note(880, 0.06, 0.016)), (0.045, 0.8, note(587, 0.08, 0.02)), (0, 0.6, thud(110, 0.08)))
	make("ui_hover", 0.04, -34, (0, 1.0, note(2350, 0.035, 0.006)), (0, 0.4, burst(0.01, sr, 4000, 9000, 0.002)))
	make("ui_deploy", 1.9, -15, (0, 1.0, tone(1.8, sr, 92, 30, 0.5, 0.002)), (0, 0.5, burst(0.5, sr, 60, 900, 0.09)), (0, 0.25, burst(1.7, sr, 300, 5000, 0.45, 0.02)),
		(0, 0.22, note(587, 1.2, 0.3)), (0.02, 0.16, note(880, 1.2, 0.35)))
	make("tag", 0.18, -18, (0, 0.8, note(1175, 0.07, 0.03)), (0.06, 1.0, note(1760, 0.11, 0.035)))
	make("untag", 0.18, -20, (0, 0.8, note(1760, 0.07, 0.03)), (0.06, 1.0, note(1175, 0.11, 0.035)))
	make("locked", 0.22, -18, (0, 1.0, note(1480, 0.07)), (0.12, 1.0, note(1480, 0.07)))
	make("order", 0.24, -18, (0, 0.6, burst(0.03, sr, 800, 3500, 0.008)), (0.03, 0.9, note(587, 0.08, 0.05)), (0.11, 1.0, note(880, 0.12, 0.05)))
	make("objective_done", 1.4, -18, (0, 0.8, note(587, 0.4, 0.16)), (0.13, 0.8, note(880, 0.4, 0.16)), (0.26, 1.0, note(1175, 1.0, 0.32)), (0.26, 0.4, note(1760, 1.0, 0.25)), (0.26, 0.9, tone(1.0, sr, 147, tau=0.35)))
	make("objective_failed", 1.5, -18, (0, 0.9, note(294, 0.4, 0.18)), (0.22, 0.9, note(277, 0.4, 0.18)), (0.44, 1.0, note(208, 1.0, 0.35)), (0.44, 0.7, note(220, 1.0, 0.3)), (0.44, 0.9, tone(1.0, sr, 73, 65, 0.4)))
	make("alert_suspicious", 0.45, -18, (0, 0.8, note(196, 0.2, 0.09)), (0.16, 1.0, note(233, 0.28, 0.1)))
	make("alert_spotted", 0.6, -15, (0, 0.7, note(880, 0.6, 0.2)), (0, 0.6, note(932, 0.6, 0.2)), (0, 0.9, note(220, 0.6, 0.22)), (0, 0.6, burst(0.15, sr, 200, 4000, 0.03)))
	make("hit_marker", 0.06, -18, (0, 0.8, burst(0.03, sr, 1500, 6000, 0.005)), (0, 0.6, note(2100, 0.045, 0.01)))
	make("beep_charge", 0.11, -18, (0, 1.0, note(2000, 0.09)))
	make("battery_low", 0.5, -20, (0, 1.0, note(620, 0.09)), (0.16, 1.0, note(620, 0.09)), (0.32, 1.0, note(466, 0.15)))
	for name, sec, f0, f1, loud in [("camera_on", 0.35, 1800, 3600, -24), ("night_vision_on", 0.7, 700, 6500, -22), ("night_vision_off", 0.55, 4500, 350, -22)]:
		seed(name)
		n = n_of(sec - 0.03, sr)
		whine = tone(sec - 0.03, sr, f0, f1, attack=0.02) * np.sin(np.linspace(0.15, np.pi, n))
		make(name, sec, loud, (0, 1.2, click(sr, 1.0, 0.008)), (0.02, 0.5, whine))
	for name, static in [("radio_open", 0.11), ("radio_close", 0.17)]:
		seed(name)
		tail = bp(noise(static, sr), sr, 500, 3200) * np.linspace(1, 0.6, n_of(static, sr)) / 2.5
		make(name, static + 0.04, -20, (0, 1.0, burst(0.015, sr, 800, 4000, 0.003)), (0.01, 0.6, tail),
			(static + 0.005, 0.8 if name == "radio_close" else 0.3, burst(0.025, sr, 600, 3000, 0.005)))
	for k in (1, 2):
		seed(f"hurt_{k}")
		make(f"hurt_{k}", 0.3, -18, (0, 1.0, burst(0.25, sr, 50, 300 + 100 * k, 0.05, 0.002)), (0, 0.8, tone(0.25, sr, 110 - 15 * k, 45, 0.06)), (0, 0.25, burst(0.08, sr, 500, 2000, 0.012)))
	seed("heartbeat")
	make("heartbeat", 0.45, -20, (0, 1.0, tone(0.16, sr, 70, 48, 0.04, 0.004)), (0, 0.4, burst(0.1, sr, 50, 220, 0.025, 0.004)),
		(0.2, 0.7, tone(0.18, sr, 85, 55, 0.035, 0.006)), (0.2, 0.25, burst(0.1, sr, 60, 260, 0.02, 0.005)))


def babble(start, end, sr, pitch):
	"""Speech-shaped buzz through changing formants: rhythm of talk, no words. Parts for mix()."""
	parts = []
	t = start
	while t < end:
		dur = rng.uniform(0.07, 0.19)
		n = n_of(dur, sr)
		f = pitch * rng.uniform(0.85, 1.25) * np.linspace(1.05, rng.uniform(0.85, 1.1), n)
		src = np.diff(np.floor(np.cumsum(f) / sr), prepend=0) + 0.03 * rng.standard_normal(n)
		voiced = np.zeros(n)
		for centre, gain in ((rng.uniform(300, 850), 1.0), (rng.uniform(900, 2200), 0.6), (rng.uniform(2300, 3000), 0.3)):
			r = np.exp(-np.pi * 110 / sr)
			voiced += gain * lfilter([1 - r], [1, -2 * r * np.cos(2 * np.pi * centre / sr), r * r], src)
		voiced *= np.sin(np.linspace(0, np.pi, n)) ** 0.5
		parts.append((t, 0.8, voiced / (np.abs(voiced).max() + 1e-9)))
		if rng.random() < 0.5:
			parts.append((t, 0.3, burst(0.05, sr, 1800, 4500, 0.014, 0.004)))
		t += dur + (rng.uniform(0.12, 0.22) if rng.random() < 0.2 else rng.uniform(-0.015, 0.03))
	return parts


def guard_radio():
	sr = LO
	for k, sec in enumerate((1.45, 1.9, 1.2), 1):
		seed(f"guard_radio_{k}")
		pitch = (115, 140, 100)[k - 1]
		parts = [(0, 0.8, burst(0.03, sr, 800, 3500, 0.008)), *babble(0.08, sec - 0.3, sr, pitch)]
		parts.append((sec - 0.16, 0.5, bp(noise(0.13, sr), sr, 500, 3200) / 2.5))
		x = mix(sec, sr, *parts)
		x = np.clip(x * 2.2, -1, 1) + 0.09 * noise(sec, sr)
		save(f"guard_radio_{k}", bp(x, sr, 450, 2800, 3), sr, loud=-20, fade=0.03)


# ---------- loops ----------
# Generated loops are periodic by construction: FFT filtering, whole cycles, events that wrap round.

def cfilt(x, sr, lo=0.0, hi=1e9, tilt=0.0):
	f = np.fft.rfftfreq(len(x), 1 / sr)
	g = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 4) / (1 + (f / hi) ** 4) * (np.maximum(f, 20) / 1000) ** tilt
	return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def cnoise(sec, sr, lo, hi, tilt=0.0):
	x = cfilt(noise(sec, sr), sr, lo, hi, tilt)
	return x / x.std()


def lfo(sec, sr, cycles):
	"""Smooth random wobble in 0..1 that repeats over the loop."""
	t = np.arange(n_of(sec, sr)) / n_of(sec, sr)
	x = sum(np.sin(2 * np.pi * (c * t + rng.random())) / (i + 1) ** 0.5 for i, c in enumerate(cycles))
	return (x - x.min()) / (x.max() - x.min())


def wrap(out, at, x, sr):
	np.add.at(out, (n_of(at, sr) + np.arange(len(x))) % len(out), x)


def crossloop(x, sec, sr, over=0.6):
	n, m = n_of(sec, sr), n_of(over, sr)
	assert len(x) >= n + m
	y = x[:n].copy()
	a = np.linspace(0, np.pi / 2, m)
	y[:m] = x[:m] * np.sin(a) + x[n:n + m] * np.cos(a)
	return y


def nature():
	sr = LO

	seed("wind")
	gust = lfo(8, sr, (1, 2, 5))
	x = cnoise(8, sr, 60, 420, -0.5) * (0.35 + gust) + 0.25 * cnoise(8, sr, 350, 700) * lfo(8, sr, (2, 3, 7)) ** 2
	save("wind", x, sr, loud=-25, loop=True)

	seed("wind_strong")
	gust = lfo(8, sr, (2, 3, 7))
	x = cnoise(8, sr, 60, 900, -0.5) * (0.6 + gust) + 0.5 * cnoise(8, sr, 500, 1600) * gust ** 2
	x += 0.35 * cnoise(8, sr, 620, 700) * lfo(8, sr, (1, 3)) ** 3 + 0.25 * cnoise(8, sr, 930, 1010) * lfo(8, sr, (2, 5)) ** 3
	x += 0.12 * cnoise(8, sr, 2000, 6000) * gust ** 2
	save("wind_strong", x, sr, loud=-20, loop=True)

	seed("rain")
	rain = hp(rec("rain.ogg", sr, 5, 10), sr, 150)
	save("rain", crossloop(rain, 8, sr), sr, loud=-24, loop=True)

	seed("rain_on_roof")
	bed = crossloop(lp(rec("rain.ogg", sr, 18, 10), sr, 1500), 7, sr)
	drops = np.zeros(n_of(7, sr))
	for _ in range(520):
		f = rng.choice([430, 610, 880, 1240])
		wrap(drops, rng.uniform(0, 7), rng.uniform(0.08, 1) ** 3 * ring(0.09, sr, [f, f * 2.4, f * 4.1], 0.016), sr)
	save("rain_on_roof", bed / bed.std() + drops / drops.std() * 0.9, sr, loud=-23, loop=True)

	seed("night")
	sec = 8
	bed = crossloop(hp(rec("crickets.mp3", sr, 1.0, 10), sr, 1500), sec, sr)
	chirps = np.zeros(n_of(sec, sr))
	for at, f, gain in [(0.3, 4300, 1.0), (1.55, 4300, 0.9), (2.9, 3800, 0.5), (4.4, 4300, 1.0), (5.2, 4700, 0.4), (6.7, 3800, 0.6)]:
		for p in range(int(rng.integers(3, 6))):
			wrap(chirps, at + p * 0.045, gain * tone(0.025, sr, f, tau=0.015, attack=0.006) * np.linspace(1, 0, n_of(0.025, sr)) ** 0.3, sr)
	save("night", 0.5 * bed / bed.std() + chirps / chirps.std(), sr, loud=-31, loop=True)

	seed("birds")
	birds = hp(rec("dawn.mp3", sr, 8, 10), sr, 1400, 3)
	save("birds", crossloop(birds, 9, sr), sr, loud=-30, loop=True)

	seed("helicopter")
	heli = hp(rec("heli.mp3", sr, 13.0, 9), sr, 35)
	save("helicopter", crossloop(heli, 7, sr, 0.5), sr, loud=-17, loop=True)

	seed("fire")
	bed = crossloop(hp(rec("fire.mp3", sr, 12, 9), sr, 60), 7, sr)
	bed = bed / bed.std()
	for _ in range(110):
		wrap(bed, rng.uniform(0, 7), rng.uniform(0.2, 1) ** 3 * 9 * burst(0.02, sr, rng.uniform(900, 3000), 9000, rng.uniform(0.001, 0.005), 0.0003), sr)
	save("fire", bed, sr, loud=-22, loop=True)


def machines():
	sr = LO

	seed("generator_hum")
	sec = 5
	t = np.arange(n_of(sec, sr)) / sr
	hum = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in [(50, 0.5), (100, 1.0), (150, 0.55), (200, 0.4), (300, 0.3), (400, 0.14), (600, 0.08)])
	rattle = cnoise(sec, sr, 200, 2200, -0.5) * (0.4 + 0.6 * np.maximum(np.sin(2 * np.pi * 25 * t), 0) ** 4)
	save("generator_hum", hum + 0.45 * rattle + 0.12 * cnoise(sec, sr, 40, 200), sr, loud=-22, loop=True)

	# A buzz, and under it the same sweep over all channels, again and again.
	seed("jammer_hum")
	sec = 4
	t = np.arange(n_of(sec, sr)) / sr
	buzz = sum(np.sin(2 * np.pi * 110 * k * t + rng.uniform(0, 6)) / k ** 0.8 for k in range(1, 9))
	saw = (t * 8) % 1
	sweep = np.sin(2 * np.pi * np.cumsum(700 + 2300 * saw) / sr) * (1 - saw) ** 0.5
	save("jammer_hum", 0.5 * soft(buzz, 2) * (0.75 + 0.25 * np.sin(2 * np.pi * 4 * t)) + 0.16 * sweep + 0.1 * cnoise(sec, sr, 1800, 6000) * (saw < 0.5), sr, loud=-24, loop=True)

	seed("machinery")
	sec = 6
	t = np.arange(n_of(sec, sr)) / sr
	x = 0.8 * cnoise(sec, sr, 60, 3500, -0.4) * (0.8 + 0.2 * np.sin(2 * np.pi * 8 * t)) + 0.5 * np.sin(2 * np.pi * 90 * t) + 0.3 * np.sin(2 * np.pi * 181 * t)
	for i in range(8):
		wrap(x, i * 0.75, 4.5 * ring(0.4, sr, [210, 540, 1270, 2050], 0.07) + fit(3 * burst(0.1, sr, 100, 3000, 0.015), 0.4, sr), sr)
		wrap(x, i * 0.75 + 0.375, 2.5 * ring(0.2, sr, [390, 990, 1700], 0.04), sr)
	for at in (1.1, 4.1):
		n = n_of(0.9, sr)
		wrap(x, at, 1.6 * bp(noise(0.9, sr), sr, 2000, 8000) * np.sin(np.linspace(0, np.pi, n)) ** 0.5, sr)
	save("machinery", x, sr, loud=-17, loop=True)

	seed("siren")
	# Two horns that can't agree on a note, howling over a whole city.
	sec = 8
	t = np.arange(n_of(sec, sr)) / sr
	f = 196 + 176 * (0.5 - 0.5 * np.cos(2 * np.pi * 2 * t / sec)) ** 0.7
	x = 0
	for off in (1.0, 1.0595):
		g = f * off
		g *= round(g.mean() * sec) / (g.mean() * sec)
		ph = 2 * np.pi * np.cumsum(g) / sr
		x = x + sum(np.sin(h * ph) / h ** 0.7 for h in range(1, 16))
	x = np.tanh(cfilt(x, sr, 250, 1900) * 1.1)
	echo = sum(np.roll(x, n_of(at, sr)) * gain for at, gain in ((0.19, 0.4), (0.43, 0.3), (0.77, 0.22)))
	save("siren", x + lp(echo, sr, 1200) + 0.05 * cnoise(sec, sr, 300, 3000), sr, loud=-17, loop=True)

	seed("drone_buzz")
	sec = 5
	t = np.arange(n_of(sec, sr)) / sr
	x = 0
	for f0 in (178, 184, 191.4, 203):
		wob = 1.6 * np.sin(2 * np.pi * (int(rng.integers(3, 9)) / sec) * t + rng.uniform(0, 6))
		ph = 2 * np.pi * f0 * t + wob
		x = x + sum(np.sin(h * ph) / h ** 0.8 for h in range(1, 22))
	save("drone_buzz", x / np.std(x) + 0.25 * cnoise(sec, sr, 1500, 7000), sr, loud=-21, loop=True)

	# Theirs is bigger, so it's deeper, and its rotors beat against each other.
	seed("sentinel_buzz")
	sec = 4
	t = np.arange(n_of(sec, sr)) / sr
	x = 0
	for f0 in (92, 95.5, 97.25, 103):
		wob = 1.2 * np.sin(2 * np.pi * (int(rng.integers(3, 9)) / sec) * t + rng.uniform(0, 6))
		ph = 2 * np.pi * f0 * t + wob
		x = x + sum(np.sin(h * ph) / h ** 0.65 for h in range(1, 26))
	save("sentinel_buzz", (x / np.std(x) + 0.3 * cnoise(sec, sr, 900, 5000)) * (0.72 + 0.28 * np.sin(2 * np.pi * 5 * t)), sr, loud=-20, loop=True)

	# Three rising notes, twice, like a machine that has made up its mind.
	seed("sentinel_call")
	note = lambda f: soft(tone(0.13, sr, f, f * 1.06, 0.2) + 0.5 * tone(0.13, sr, f * 2.02, f * 2.1, 0.12) + 0.3 * tone(0.13, sr, f * 3.01, tau=0.06), 2.5)
	call = [(k * 0.55 + i * 0.14, 1.0 - 0.15 * k, note(f)) for k in range(2) for i, f in enumerate((620, 830, 1240))]
	save("sentinel_call", mix(1.2, sr, *call, (0, 0.15, noise(0.05, sr))), sr, peak=-2, fade=0.12)

	seed("truck_engine")
	sec = 6
	x = np.zeros(n_of(sec, sr))
	# six-cylinder diesel idle: 180 firings in 6 s, each cylinder a bit different
	cyl = [1.0, 0.8, 0.92, 0.7, 0.96, 0.78]
	for i in range(180):
		thud = mix(0.09, sr, (0, 1.0, ring(0.09, sr, [62, 118, 205], 0.022, 0.002)), (0, 0.35, burst(0.04, sr, 300, 2200, 0.006)))
		wrap(x, i / 30 + rng.uniform(-0.0015, 0.0015), cyl[i % 6] * rng.uniform(0.85, 1.15) * thud, sr)
	x = x / x.std() + 0.3 * cnoise(sec, sr, 80, 1200, -0.5)
	save("truck_engine", x, sr, loud=-19, loop=True)


def grenades():
	sr = LO * 2
	seed("grenade_pin")
	save("grenade_pin", mix(0.5, sr, (0, 0.5, scrape(0.1, sr, 1800, 7000)), (0.09, 1.0, ring(0.3, sr, [3150, 5230, 7400], 0.035)), (0.09, 0.5, click(sr, 1.4, 0.006)),
		(0.2, 0.4, rustle(0.25, sr, 500, 4000, 90))), sr, peak=-9)
	seed("grenade_clatter")
	hit = lambda gain: (gain, mix(0.25, sr, (0, 1.0, ring(0.22, sr, [820, 1930, 3420, 5200], 0.03)), (0, 0.8, burst(0.06, sr, 150, 1500, 0.012)), (0, 0.4, click(sr, 1.0))))
	save("grenade_clatter", mix(0.85, sr, (0, *hit(1.0)), (0.17, *hit(0.5)), (0.29, *hit(0.3)), (0.37, *hit(0.18)), (0.4, 0.12, scrape(0.35, sr, 700, 3500))), sr, peak=-6)
	seed("smoke_pop")
	save("smoke_pop", mix(1.2, sr, (0, 1.0, tone(0.2, sr, 190, 70, 0.04)), (0, 0.9, burst(0.15, sr, 300, 5000, 0.02)), (0.02, 0.45, burst(1.1, sr, 1500, 9000, 0.4, 0.05))), sr, peak=-5)
	seed("flash_bang")
	x = mix(1.6, sr, (0, 1.0, burst(0.12, sr, 700, 15000, 0.012, 0.0002)), (0, 0.9, tone(0.4, sr, 160, 45, 0.08)), (0, 0.7, burst(0.7, sr, 90, 1800, 0.12, 0.001)), (0.05, 0.25, burst(1.2, sr, 200, 900, 0.3, 0.02)))
	save("flash_bang", soft(x, 2.2), sr, peak=-1, fade=0.6)
	seed("ringing")
	sec = 4.2
	t = np.arange(n_of(sec, sr)) / sr
	x = (np.sin(2 * np.pi * 5480 * t) + 0.5 * np.sin(2 * np.pi * 5493 * t) + 0.25 * np.sin(2 * np.pi * 3170 * t)) * np.minimum(t / 0.05, 1) * np.maximum(1 - t / sec, 0) ** 1.3
	save("ringing", x, sr, peak=-16, fade=0.5)

	sr = LO
	seed("smoke_hiss")
	sec = 5
	save("smoke_hiss", cnoise(sec, sr, 1400, 9000, -0.2) * (0.75 + 0.35 * lfo(sec, sr, (3, 7, 11))) + 0.35 * cnoise(sec, sr, 200, 900) * lfo(sec, sr, (5, 8)), sr, loud=-27, loop=True)


def modules():
	"""What a drone has on board: a voice through a horn, and a pulse. And how it sounds when somebody hits one."""
	sr = LO
	seed("speaker")
	x = mix(1.7, sr, (0, 0.5, click(sr, 1.2, 0.008)), (0.04, 0.25, burst(0.25, sr, 900, 3200, 0.09, 0.01)), *babble(0.14, 0.62, sr, 150), *babble(0.86, 1.4, sr, 165))
	x = np.clip(x * 1.9, -1, 1)
	echo = np.pad(x, (n_of(0.11, sr), 0))[: len(x)] * 0.35 + np.pad(x, (n_of(0.24, sr), 0))[: len(x)] * 0.18
	save("speaker", bp(x + echo, sr, 420, 3400, 3) + 0.02 * noise(1.7, sr), sr, loud=-18, fade=0.15)

	sr = LO * 2
	seed("pulse")
	sec, goes_off = 2.0, 0.12
	t = np.arange(n_of(sec, sr)) / sr
	rise = np.minimum(t / goes_off, 1)
	whine = np.sin(2 * np.pi * np.cumsum(500 + 5200 * rise ** 2.2) / sr) * rise ** 2 * (t < goes_off)
	crackle = [(goes_off + rng.exponential(0.22), rng.uniform(0.12, 0.45), burst(0.03, sr, 2500, 14000, 0.004)) for _ in range(26)]
	x = mix(sec, sr, (0, 0.28, whine), (goes_off, 1.0, tone(0.9, sr, 95, 34, 0.24)), (goes_off, 0.75, burst(0.3, sr, 300, 9000, 0.03, 0.0004)), (goes_off, 0.4, ring(1.2, sr, [118, 236, 355, 710], 0.3)),
		*[part for part in crackle if part[0] < sec - 0.05])
	save("pulse", soft(x, 1.8), sr, peak=-2, fade=0.5)

	seed("drone_down")
	sec = 1.9
	t = np.arange(n_of(sec, sr)) / sr
	x = 0
	# Four rotors that run out of breath, each at its own pace.
	for high, ends in ((178, 1.1), (184, 1.7), (191.4, 1.35), (203, 0.8)):
		left = np.maximum(1 - t / ends, 0)
		phase = 2 * np.pi * np.cumsum(high * (0.25 + 0.75 * left ** 0.6) * (1 + 0.06 * np.sin(2 * np.pi * 17 * t))) / sr
		x = x + sum(np.sin(h * phase) / h ** 0.8 for h in range(1, 18)) * left ** 0.7
	save("drone_down", mix(sec, sr, (0, 1.0, burst(0.08, sr, 500, 9000, 0.008, 0.0004)), (0, 0.6, ring(0.3, sr, [930, 2210, 3870], 0.04)), (0.02, 0.18, x / np.std(x))), sr, peak=-4, fade=0.2)


# ---------- the city ----------

def city():
	"""What the smog lets through: engines and traffic high up, and now and then a horn, or a loudspeaker that somebody has
	to listen to."""
	sr = LO
	seed("city")
	sec = 24
	n = n_of(sec, sr)
	bed = np.stack([cnoise(sec, sr, 35, 170, -0.5) * (0.7 + 0.5 * lfo(sec, sr, (1, 3, 4))) + 0.3 * cnoise(sec, sr, 180, 800, -0.7) * lfo(sec, sr, (2, 3, 7)) ** 2 for _ in range(2)], 1)
	t = np.arange(n) / sr
	bed += 0.1 * sum(np.sin(2 * np.pi * f * t) * a for f, a in ((50, 1.0), (100, 0.8), (100.25, 0.6), (150, 0.4)))[:, None]
	far = np.zeros((n, 2))
	for at, takes, high, side in ((1.0, 6.0, 420, -1), (9.5, 5.0, 610, 1), (17.0, 7.0, 340, 1)):
		m = n_of(takes, sr)
		way = np.linspace(-1, 1, m)
		tone_of_it = np.sin(2 * np.pi * np.cumsum(high * (1 - 0.13 * np.tanh(way * 3))) / sr)
		x = (0.5 * tone_of_it + 0.6 * bp(noise(takes, sr), sr, high * 0.6, high * 2.4)) * np.exp(-(way * 2.2) ** 2)
		where = (n_of(at, sr) + np.arange(m)) % n
		far[where] += 0.7 * x[:, None] * np.stack([0.5 - 0.45 * way * side, 0.5 + 0.45 * way * side], 1)
	save("city", bed / bed.std() + 0.9 * hall(far, sr, 2.4, 0.25) / 0.22, sr, loud=-29, loop=True)

	def far_off(name, x, tau):
		x = np.pad(x, ((0, n_of(tau * 2.2, sr)), (0, 0)))
		save(name, (0.3 * x + hall(x, sr, tau)).mean(1), sr, loud=-21, fade=1.2)

	seed("city_horn")
	far_off("city_horn", saws(73.42, 3.6, sr, 460, 0.5, 1.2) + 0.8 * saws(110.0, 3.6, sr, 460, 0.7, 1.2) + 0.5 * saws(155.56, 3.6, sr, 460, 0.9, 1.2), 1.7)
	seed("city_speaker")
	chime = ((0.34 * i, 0.55, tone(1.0, sr, f, tau=0.3, attack=0.01)) for i, f in enumerate((440, 349.2, 293.7)))
	speech = mix(4.8, sr, *chime, *babble(1.6, 4.4, sr, 165))
	far_off("city_speaker", bp(speech, sr, 350, 1700)[:, None] * [1.0, 1.0], 1.3)


# ---------- music ----------
# All in D minor, and round: what rings out at the end does so at the start, so that nobody hears a seam. The three
# layers of a mission have the same tempo and fit into each other, because ui/score.gd plays them side by side.

def hz(key):
	return 440 * 2 ** ((key - 69) / 12)


def saws(f, sec, sr, cutoff, attack, release, voices=5, detune=0.005, vibrato=0.0):
	"""One note of several saws that are a little out of tune, in stereo. `cutoff` may change from sample to sample."""
	n = n_of(sec, sr)
	t = np.arange(n, dtype=np.float32) / sr
	cutoff = np.broadcast_to(np.asarray(cutoff, np.float32), n)
	bend = vibrato * np.clip((t - 0.35) / 0.6, 0, 1) * np.sin(2 * np.pi * 5.1 * t)
	turns = np.cumsum(f * (1 + bend)) / sr
	offs = np.linspace(-1, 1, voices) * detune
	starts = rng.random(voices)
	out = np.zeros((n, 2), np.float32)
	for h in range(1, int(min(sr * 0.45, cutoff.max() * 4) / f) + 1):
		loud = 1 / h / (1 + (h * f / cutoff) ** 4)
		for i in range(voices):
			x = loud * np.sin(2 * np.pi * h * ((turns * (1 + offs[i]) + starts[i]) % 1.0)).astype(np.float32)
			side = 0.5 + 0.4 * (i / max(voices - 1, 1) * 2 - 1) * (-1) ** h
			out[:, 0] += x * (1 - side)
			out[:, 1] += x * side
	shape = np.minimum(t / attack, 1) * np.minimum((sec - t) / release, 1)
	return out / voices ** 0.5 * (shape * shape * (3 - 2 * shape))[:, None]


def hall(x, sr, tau, dry=0.0):
	"""A huge room, all round. High notes die in it first."""
	n = min(len(x), n_of(tau * 6, sr))
	t = np.arange(n)[:, None] / sr
	ir = sum(filt(rng.standard_normal((n, 2)).T, sr, "bandpass", band).T * np.exp(-t / (tau * keeps)) * gain for band, keeps, gain in (([60, 400], 1.0, 1.0), ([400, 2200], 0.8, 1.0), ([2200, sr * 0.4], 0.35, 0.5)))
	ir *= np.minimum(t / 0.03, 1) / np.sqrt((ir ** 2).sum(0))
	return dry * x + np.fft.irfft(np.fft.rfft(x, axis=0) * np.fft.rfft(ir, len(x), axis=0), len(x), axis=0)


def boom(sec, sr, high, low, drops, tau):
	"""A skin that gives way."""
	t = np.arange(n_of(sec, sr)) / sr
	return np.sin(2 * np.pi * np.cumsum(low + (high - low) * np.exp(-t / drops)) / sr) * np.exp(-t / tau) * np.minimum(t / 0.0015, 1)


class Piece:
	def __init__(self, name, bars, tempo):
		seed(name)
		self.name, self.sr, self.beat = name, 32000, 60 / tempo
		self.beats = bars * 4
		self.dry = np.zeros((n_of(self.beats * self.beat, self.sr), 2))
		self.wet = np.zeros_like(self.dry)

	def add(self, beat, x, gain, wet=0.0, side=0.0):
		"""Something from that beat on. `side` goes from -1, left, to 1."""
		if x.ndim == 1:
			x = x[:, None] * [np.sqrt((1 - side) / 2), np.sqrt((1 + side) / 2)]
		at = (n_of(beat % self.beats * self.beat, self.sr) + np.arange(len(x))) % len(self.dry)
		self.dry[at] += gain * x
		self.wet[at] += gain * wet * x

	def duck(self, beats, to, tau=0.12):
		"""Makes room for the drums in what's there so far."""
		dip = np.zeros(len(self.dry))
		x = np.exp(-np.arange(n_of(0.6, self.sr)) / self.sr / tau)
		for beat in beats:
			at = (n_of(beat * self.beat, self.sr) + np.arange(len(x))) % len(dip)
			dip[at] = np.maximum(dip[at], x)
		self.dry *= (1 - (1 - to) * dip)[:, None]

	def finish(self, tau, loud, drive=0.8):
		x = self.dry + hall(self.wet, self.sr, tau)
		x = np.stack([cfilt(side, self.sr, 30) for side in x.T], 1)
		save(self.name, np.tanh(x / x.std() * 0.25 * drive), self.sr, loud=loud, loop=True)


def swell(sec, sr, low, high):
	"""Air that rushes in and stops."""
	x = bp(noise(sec, sr), sr, low, high)
	return x / x.std() * np.linspace(0, 1, len(x)) ** 3 * 0.3


def clang(sr, tau=0.35, pitch=1.0):
	return ring(1.6, sr, [f * pitch for f in (311, 742, 1268, 2133, 3170)], tau) + 0.4 * fit(burst(0.05, sr, 900, 6000, 0.008), 1.6, sr)


def music():
	theme()
	calm()
	tense()
	fight()


def theme():
	"""The city from a rooftop: slow brass over a pulse that comes closer and goes again."""
	p = Piece("music_theme", 16, 75)
	sr, beat = p.sr, p.beat
	chords = [(38, (50, 57, 60, 64, 65)), (34, (53, 57, 62, 65)), (33, (53, 57, 60, 64)), (36, (52, 55, 62, 67)),
		(38, (50, 57, 60, 64, 65)), (34, (53, 57, 62, 65)), (31, (53, 57, 58, 62)), (33, (52, 55, 62, 64))]
	for i, (root, keys) in enumerate(chords):
		sec = 8 * beat + 1.6
		t = np.linspace(0, 1, n_of(sec, sr))
		open_ = 420 + (420 + 90 * i) * np.sin(np.pi * t) ** 2
		for key in keys:
			p.add(i * 8, saws(hz(key), sec, sr, open_, 1.3, 1.6), 0.13, 0.7)
		p.add(i * 8, saws(hz(root), sec, sr, 190, 0.4, 1.4, voices=3, detune=0.003), 0.42, 0.1)
		p.add(i * 8, boom(sec, sr, hz(root), hz(root), 1, 3.0), 0.3)
		# The pulse. It's loudest three quarters of the way through.
		near = np.sin(np.pi * ((i + 0.5) / 8) ** 1.6) ** 1.5
		for step in range(32):
			key = (keys[0], keys[2], keys[1], keys[2], keys[3], keys[2], keys[1], keys[2])[step % 8]
			ticks = np.exp(-np.arange(n_of(0.24, sr)) / sr / 0.05)
			x = saws(hz(key), 0.24, sr, 260 + (500 + 1300 * near) * ticks, 0.004, 0.12, voices=2)
			for late, less in ((0, 1.0), (0.75, 0.4), (1.5, 0.18)):
				p.add(i * 8 + step / 4 + late, x, (0.05 + 0.16 * near) * less * (1.2 if step % 4 == 0 else 0.85), 0.25)
	for start, length, key in [(0, 2, 62), (2, 6, 69), (8, 1, 67), (9, 3, 65), (12, 4, 62), (16, 2, 60), (18, 6, 69), (24, 3, 67), (27, 5, 64),
			(32, 2, 62), (34, 4, 69), (38, 2, 72), (40, 4, 74), (44, 1, 72), (45, 3, 69), (48, 3, 70), (51, 1, 69), (52, 4, 67), (56, 4, 64), (60, 2, 62), (62, 2, 61)]:
		sec = length * beat + 0.5
		t = np.arange(n_of(sec, sr)) / sr
		blows = 380 + 1250 * np.minimum(t / 0.22, 1) * (0.55 + 0.45 * np.exp(-t / 0.8))
		x = saws(hz(key), sec, sr, blows, 0.09, 0.45, voices=3, detune=0.0035, vibrato=0.004)
		p.add(start, x, 0.27, 0.9)
		p.add(start + 0.75, x, 0.06, 0.9)
	for bar in range(16):
		if bar % 2 == 0:
			p.add(bar * 4, boom(2.2, sr, 105, 41, 0.05, 0.55) + 0.2 * fit(burst(0.3, sr, 80, 1200, 0.05), 2.2, sr), 0.9, 0.6)
			p.add(bar * 4 + 5.5, boom(1.4, sr, 90, 46, 0.04, 0.3), 0.4, 0.5)
		if 6 <= bar < 15:
			for step in range(8):
				p.add(bar * 4 + step / 2, burst(0.08, sr, 6000, 13000, 0.012 if step % 2 == 0 else 0.03), 0.05 + 0.02 * (bar - 6) / 8, 0.15, 0.4 * (-1) ** step)
	for beat_, side in ((15, -0.6), (30.5, 0.5), (47, 0.6), (61.5, -0.4)):
		p.add(beat_, clang(sr), 0.09, 1.6, side)
	for beat_ in (29, 61):
		p.add(beat_, swell(3 * beat, sr, 300, 6000), 0.25, 0.5)
	p.finish(2.6, -19)


def calm():
	"""Nobody knows that they're here. Little more than the ground humming."""
	p = Piece("music_calm", 16, 96)
	sr, beat = p.sr, p.beat
	for i, keys in enumerate([(57, 62, 64), (58, 62, 65), (55, 58, 65), (55, 58, 63)]):
		sec = 16 * beat + 3.0
		t = np.linspace(0, 1, n_of(sec, sr))
		for key in keys:
			p.add(i * 16, saws(hz(key), sec, sr, 260 + 420 * np.sin(np.pi * t) ** 2, 3.5, 3.0, vibrato=0.001), 0.12, 1.0)
		for key, gain in ((26, 0.4), (38, 0.5), (45, 0.18)):
			p.add(i * 16, saws(hz(key), sec, sr, 110 + 70 * np.sin(np.pi * t * 3) ** 2, 2.5, 3.0, voices=3, detune=0.002), gain, 0.15)
	for beat_, key, side in ((3, 74, -0.5), (6.5, 69, 0.3), (17, 77, 0.5), (21.5, 74, -0.2), (35, 70, -0.4), (38, 74, 0.4), (49.5, 75, 0.2), (54, 70, -0.5), (55, 67, 0.5)):
		t = np.arange(n_of(2.5, sr)) / sr
		glass = np.sin(2 * np.pi * hz(key) * t + 1.6 * np.exp(-t / 0.25) * np.sin(2 * np.pi * hz(key) * 3.51 * t)) * np.exp(-t / 0.55) * np.minimum(t / 0.004, 1)
		for late, less in ((0, 1.0), (1.5, 0.45), (3, 0.2)):
			p.add(beat_ + late, glass, 0.07 * less, 1.2, side * (-1) ** int(late))
	for bar in range(0, 16, 2):
		p.add(bar * 4, boom(1.6, sr, 80, 37, 0.05, 0.4), 0.55, 0.5)
		p.add(bar * 4 + 0.75, boom(1.2, sr, 70, 37, 0.04, 0.25), 0.3, 0.5)
	for beat_, pitch, side in ((14, 0.7, 0.6), (46, 0.55, -0.6)):
		p.add(beat_, clang(sr, 0.5, pitch), 0.05, 2.0, side)
	p.finish(3.0, -25)


def tense():
	"""Somebody is looking for them. A clock, and a low string that keeps being plucked."""
	p = Piece("music_tense", 8, 96)
	sr, beat = p.sr, p.beat
	for step in range(8 * 16):
		loud = (1.0, 0.35, 0.6, 0.35)[step % 4]
		p.add(step / 4, burst(0.05, sr, 3200, 9000, 0.004) + 0.5 * fit(tone(0.03, sr, 2600, tau=0.006), 0.05, sr), 0.16 * loud, 0.2, 0.55 * (-1) ** step)
	for step in range(8 * 8):
		bar = step // 8
		key = 39 if bar % 2 == 1 and step % 8 >= 6 else 41 if bar % 4 == 3 and step % 8 == 5 else 38
		pluck = np.exp(-np.arange(n_of(0.3, sr)) / sr / 0.09)
		x = saws(hz(key), 0.3, sr, 120 + (380 + 420 * np.sin(np.pi * step / 32) ** 2) * pluck, 0.004, 0.12, voices=3)
		p.add(step / 2, x, 0.75 if step % 2 == 0 else 0.5, 0.12)
	for bar in range(8):
		p.add(bar * 4, boom(0.8, sr, 95, 43, 0.03, 0.2), 0.7, 0.2)
		p.add(bar * 4 + 0.5, boom(0.8, sr, 85, 43, 0.03, 0.15), 0.4, 0.2)
	# Two high strings, half a step apart, that come and go.
	sec = 16 * beat
	t = np.linspace(0, 1, n_of(sec, sr))
	shiver = 0.75 + 0.25 * np.sin(2 * np.pi * np.arange(len(t)) / sr * 4 / beat)
	for start in (0, 16):
		for key in (74, 75, 81):
			p.add(start, saws(hz(key), sec, sr, 1600, 6.0, 0.6, voices=3, detune=0.003) * (shiver * t ** 1.5)[:, None], 0.11, 0.9)
	for beat_, side in ((15.5, -0.5), (31, 0.5)):
		p.add(beat_, clang(sr, 0.3, 1.1), 0.09, 1.0, side)
	p.finish(1.8, -23)


def fight():
	"""Somebody found them. Machines more than drums, with horns from the roofs."""
	p = Piece("music_fight", 8, 96)
	sr, beat = p.sr, p.beat
	kicks = [bar * 4 + step / 4 for bar in range(8) for step in ((0, 3, 6, 10) if bar % 2 == 0 else (0, 3, 6, 8, 11))]
	line = (38, 38, 0, 38, 50, 0, 38, 41, 0, 38, 38, 0, 39, 0, 36, 0)
	for bar in range(8):
		for step, key in enumerate(line):
			if key:
				pluck = np.exp(-np.arange(n_of(0.2, sr)) / sr / 0.07)
				x = saws(hz(key - 12 if bar % 4 == 3 and step >= 12 else key), 0.2, sr, 180 + 1500 * pluck, 0.003, 0.07, voices=3, detune=0.008)
				p.add(bar * 4 + step / 4, np.tanh(x * 2.2), 0.42, 0.06)
	for start, keys in ((0, (26, 38, 45, 50, 57)), (16, (27, 39, 46, 51, 58))):
		sec = 6.5 * beat
		t = np.arange(n_of(sec, sr)) / sr
		blows = 160 + 1500 * np.minimum(t / 0.35, 1) * np.exp(-t / 1.6)
		for key in keys:
			p.add(start, np.tanh(1.8 * saws(hz(key), sec, sr, blows, 0.05, 1.6, voices=5, detune=0.008)), 0.24, 0.8)
	keys = (62, 62, 65, 62, 69, 62, 67, 65)
	for step in range(8 * 16):
		key = keys[step % 8] + (1 if step // 16 % 4 == 3 and keys[step % 8] == 62 else 0)
		x = saws(hz(key), 0.13, sr, 700 + 1500 * (step // 16 / 7), 0.004, 0.06, voices=2)
		p.add(step / 4, x, 0.13 + 0.06 * (step % 4 == 0), 0.35, 0.3 * (-1) ** step)
	p.duck(kicks, 0.35)
	for beat_ in kicks:
		p.add(beat_, boom(0.5, sr, 160, 44, 0.022, 0.13) + 0.25 * fit(burst(0.02, sr, 1500, 7000, 0.003), 0.5, sr), 1.15, 0.05)
	for bar in range(8):
		for at in (1, 3):
			hit = 0.8 * burst(0.35, sr, 180, 7000, 0.07) + 0.5 * fit(clang(sr, 0.12, 0.8), 0.35, sr) + 0.6 * fit(boom(0.2, sr, 240, 150, 0.02, 0.06), 0.35, sr)
			p.add(bar * 4 + at, hit, 0.6, 0.35)
		for step in range(8):
			p.add(bar * 4 + step / 2 + 0.25 * (step == 7), burst(0.06, sr, 7000, 14000, 0.01 + 0.02 * (step % 2)), 0.16, 0.05, 0.35)
		if bar % 4 == 3:
			for step, high in enumerate((150, 150, 125, 125, 100, 100, 82, 82)):
				p.add(bar * 4 + 2 + step / 4, boom(0.5, sr, high * 1.5, high, 0.03, 0.12), 0.55 + 0.05 * step, 0.4, 0.6 - step * 0.17)
	p.add(29, swell(3 * beat, sr, 400, 9000), 0.3, 0.4)
	p.finish(1.6, -19, 1.3)


SYNTHETIC = (interface, guard_radio, machines, grenades, modules, city, music)
GROUPS = (weapons, mechanics, bullets, explosions, thunder, footsteps, bodies, nature, *SYNTHETIC)


def main():
	global raw_dir
	if len(sys.argv) < 2:
		sys.exit(__doc__)
	raw_dir = Path(sys.argv[1])
	guns = [gun for gun in GUNS if gun in sys.argv[2:]]
	asked = [group for group in GROUPS if group.__name__ in sys.argv[2:]] or ([] if guns else GROUPS)
	if len(asked) + len(guns) < len(sys.argv) - 2:
		sys.exit(f"The groups are {', '.join(group.__name__ for group in GROUPS)}, and the guns {', '.join(GUNS)}.")
	needed = {f"{file}.wav" for gun in guns for file in GUNS[gun][:2]} if set(asked) <= set(SYNTHETIC) else RAW
	missing = [n for n in needed if not (raw_dir / n).is_file()]
	if missing:
		sys.exit("missing recordings:\n" + "\n".join(f"{n}  {RAW[n][0]}" for n in missing))
	OUT.mkdir(exist_ok=True)
	for make in asked:
		make()
	if guns:
		weapons(guns)
	head = ("name", "source", "licence", "seconds", "peak_dbfs", "rms_dbfs")
	made = {row[0]: row for row in rows}
	if asked is not GROUPS:
		kept = [tuple(line.split("\t")) for line in (OUT / "sources.tsv").read_text().splitlines()[1:]]
		made = {row[0]: row for row in kept if (OUT / row[0]).is_file()} | made
	(OUT / "sources.tsv").write_text("".join("\t".join(r) + "\n" for r in [head, *sorted(made.values())]))
	total = sum(p.stat().st_size for p in OUT.iterdir() if p.suffix in (".wav", ".ogg"))
	print(f"{len(rows)} files made, {len(made)} in all, {total / 1e6:.2f} MB")
	assert total < 6e6


if __name__ == "__main__":
	main()
