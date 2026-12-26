# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "pillow"]
# ///
"""Make the fine, tileable grain that keeps walls and ground from looking like plastic.

uv run tools/make_grain.py world/grain.png
"""
import sys

import numpy
from PIL import Image

SIZE = 256
random = numpy.random.default_rng(7)


def noise(cells: int) -> numpy.ndarray:
	"""Smooth noise that repeats after `cells` cells, so the edges of the picture meet."""
	grid = random.random((cells, cells))
	at = numpy.arange(SIZE) * cells / SIZE
	low = at.astype(int)
	share = at - low
	share = share * share * (3 - 2 * share)
	high = (low + 1) % cells
	rows = grid[low][:, low] * (1 - share)[None, :] + grid[low][:, high] * share[None, :]
	rows_below = grid[high][:, low] * (1 - share)[None, :] + grid[high][:, high] * share[None, :]
	return rows * (1 - share)[:, None] + rows_below * share[:, None]


layers = [(4, 0.30), (9, 0.22), (22, 0.18), (64, 0.16), (128, 0.14)]
grain = sum(noise(cells) * share for cells, share in layers)
grain = (grain - grain.min()) / (grain.max() - grain.min())
Image.fromarray((178 + 77 * grain).astype("uint8")).save(sys.argv[1], optimize=True)
