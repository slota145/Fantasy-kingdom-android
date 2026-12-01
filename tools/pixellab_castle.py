#!/usr/bin/env python3
"""Fetches the PixelLab capital (castle) icons listed in tools/pixellab_castles.tsv and writes each as a one-frame
export the game reads like a SpriteKiln one (KilnFrames.first_frame): assets/pixellab/castle_<race>/castle_<race>.png
+ .json (frame_size, pivot = ground point). The flag becomes the magenta `team` key (assets/shaders/team_key.gdshader,
hue 0.815-0.88, saturation >= 0.5), repainted to the owner's colour; every other pixel in that hue band (purple
shadows, pink crystals) is nudged just outside it so it keeps its colour. The flag is the top-most magenta blob, or the
pixels in the box given as the tsv's third column (x0,y0,x1,y1) when a banner hangs lower or is split.

Usage: tools/pixellab_castle.py [race ...]   (no races = all of them)
       tools/pixellab_castle.py --buildings [name ...]   (tools/pixellab_buildings.tsv: city buildings and villages
       of the new races -> assets/pixellab/<name>/; buildings get no team flag, villages do)
"""
import colorsys
import io
import json
import os
import sys
import urllib.request
import zipfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZE = 96
PIVOT_ABOVE_BOTTOM = 17.0   # SpriteKiln castles stand ~17 px above their lowest pixel (their base / shadow)


def fetch(object_id: str) -> Image.Image:
	url = "https://api.pixellab.ai/mcp/objects/%s/download" % object_id
	data = urllib.request.urlopen(url, timeout=60).read()
	if data[:2] == b"PK":   # a ZIP: take its first PNG
		z = zipfile.ZipFile(io.BytesIO(data))
		name = sorted(n for n in z.namelist() if n.endswith(".png"))[0]
		data = z.read(name)
	return Image.open(io.BytesIO(data)).convert("RGBA")


def _magenta(p: tuple, min_v: float) -> bool:
	if p[3] < 128:
		return False
	h, s, v = colorsys.rgb_to_hsv(p[0] / 255, p[1] / 255, p[2] / 255)
	return 0.78 < h < 0.97 and s > 0.4 and v > min_v


def _top_blob(im: Image.Image) -> tuple:
	"""Bounding box of the highest connected magenta blob of 8+ pixels (the flag on the top tower)."""
	px = im.load()
	seen: set = set()
	best = None
	for y in range(im.height):
		for x in range(im.width):
			if (x, y) in seen or not _magenta(px[x, y], 0.5):
				continue
			stack, blob = [(x, y)], []
			seen.add((x, y))
			while stack:
				a, b = stack.pop()
				blob.append((a, b))
				for q in ((a + 1, b), (a - 1, b), (a, b + 1), (a, b - 1)):
					if 0 <= q[0] < im.width and 0 <= q[1] < im.height and q not in seen and _magenta(px[q], 0.5):
						seen.add(q)
						stack.append(q)
			if len(blob) >= 8:
				xs = [p[0] for p in blob]
				ys = [p[1] for p in blob]
				box = (min(xs), min(ys), max(xs), max(ys))
				if best is None or box[1] < best[1]:
					best = box
	return best


def team_key(im: Image.Image, box) -> None:
	"""Flag pixels (magenta inside `box`, grown by 1 px) -> the key hue; other key-band pixels -> just outside it."""
	box = box or _top_blob(im)
	px = im.load()
	for y in range(im.height):
		for x in range(im.width):
			p = px[x, y]
			if p[3] < 128:
				continue
			h, s, v = colorsys.rgb_to_hsv(p[0] / 255, p[1] / 255, p[2] / 255)
			if box and box[0] - 1 <= x <= box[2] + 1 and box[1] - 1 <= y <= box[3] + 1 and _magenta(p, 0.25):
				h, s = 0.85, max(s, 0.75)
			elif 0.815 < h < 0.88 and s >= 0.5:
				h = 0.80 if h < 0.848 else 0.895
			else:
				continue
			r, g, b = colorsys.hsv_to_rgb(h, s, v)
			px[x, y] = (round(r * 255), round(g * 255), round(b * 255), p[3])


NO_FLAG = (-9, -9, -9, -9)


def write(race: str, im: Image.Image, box=None, name: str = "") -> None:
	if im.size != (SIZE, SIZE):   # centre it on the standard canvas (never rescale pixel art)
		canvas = Image.new("RGBA", (SIZE, SIZE))
		canvas.alpha_composite(im, ((SIZE - im.width) // 2, SIZE - im.height))
		im = canvas
	team_key(im, box)
	box = im.getbbox() or (0, 0, SIZE, SIZE)
	pivot = {"x": (box[0] + box[2]) / 2.0, "y": max(box[3] - PIVOT_ABOVE_BOTTOM, SIZE / 2.0)}
	name = name or "castle_" + race
	out = os.path.join(ROOT, "assets", "pixellab", name)
	os.makedirs(out, exist_ok=True)
	im.save(os.path.join(out, name + ".png"))
	meta = {
		"frames": {"idle_s_0": {"frame": {"x": 0, "y": 0, "w": SIZE, "h": SIZE}, "duration": 1000}},
		"meta": {"app": "pixellab", "image": name + ".png", "size": {"w": SIZE, "h": SIZE}},
		"spritekiln": {"format": 1, "name": name, "frame_size": SIZE, "pivot": pivot, "directions": ["s"]},
	}
	with open(os.path.join(out, name + ".json"), "w") as f:
		json.dump(meta, f, indent=1)
	print("%s: pivot (%.1f, %.1f)" % (name, pivot["x"], pivot["y"]))


def main() -> None:
	if sys.argv[1:2] == ["--buildings"]:
		want = set(sys.argv[2:])
		with open(os.path.join(ROOT, "tools", "pixellab_buildings.tsv")) as f:
			for line in f:
				if line.startswith("#") or not line.strip():
					continue
				name, object_id = line.split()[:2]
				if not want or name in want:
					write("", fetch(object_id), NO_FLAG if name.startswith("building_") else None, name)
		return
	want = set(sys.argv[1:])
	with open(os.path.join(ROOT, "tools", "pixellab_castles.tsv")) as f:
		for line in f:
			if line.startswith("#") or not line.strip():
				continue
			cols = line.split()
			race, object_id = cols[0], cols[1]
			box = tuple(int(v) for v in cols[2].split(",")) if len(cols) > 2 else None
			if not want or race in want:
				write(race, fetch(object_id), box)


if __name__ == "__main__":
	main()
