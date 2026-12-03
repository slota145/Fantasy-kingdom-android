#!/usr/bin/env python3
"""Fetches the spellbook art made in PixelLab (2026-12-03) and writes the game's files:

- assets/ui/spells/<spell>.png   spell icons (32x32), PixelLab objects tagged fk-spell-icon, in data/spells.json order
- assets/ui/spellbook.png        the open book (a PixelLab UI asset), cropped to the book
- assets/vfx/spell_<fx>.png/.json battle spell effects (PixelLab VFX workbench, presets + "Kostur Leszego - wybuch
                                 korzeni"): one horizontal strip of frames, blank tail frames dropped; tinted ones are
                                 turned to grey so the game colours them with the spell's colour

Usage: python3 tools/pixellab_spellbook.py
"""
import io
import json
import os
import urllib.request

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONS = "https://api.pixellab.ai/mcp/objects/%s/download"
# one PixelLab object per icon (tag fk-spell-icon), in the order of data/spells.json
ICON_IDS = [
	"769102d3-fc46-462c-b815-9460215072c4",
	"ef5fc912-3c3a-46ba-9b6c-755112adb5bb",
	"99b0c4f6-7a9f-41c9-83d4-e48dbfcbf4c5",
	"65e5a7ba-aed6-411b-b004-8517c95e3300",
	"6d5b84ae-9512-4804-a9a3-6c740d51a709",
	"3b1c3eb9-4daa-470f-b7e1-935db2e8c5ed",
	"12d1fbcc-270d-43a2-959f-9398491adcf3",
	"da8c2b1a-ee98-4aab-8517-3394197e956f",
	"cf3b547c-c623-49f9-858c-473f601be6a7",
	"82445ac4-b136-4175-b093-1baf03ec286d",
	"367783e2-1083-4f6b-b8f3-6f70f00fb28a",
	"c42984ab-0a3d-4437-9e41-e88391303802",
	"86e322dc-1fed-4f10-add2-e431e9e2e63a",
	"d1feddf1-361f-4c4f-bb97-16b2a6d1868f",
	"139dc035-052f-4720-b4b6-532416450e7b",
	"23a790da-597a-4bd4-9ce6-d4a43245d357",
	"ebc267e6-c6d4-46ff-8d77-8a8648447eba",
	"14aab2ed-4524-4573-b379-d4d1f67e40cd",
	"ec9a099e-ba27-493d-b360-6237cb94fb5d",
	"e1b3a036-4a67-48d2-879b-f0a86c4b6bac",
	"4b0139e0-4382-4c1c-9ac3-a01f0ae626ff",
	"c6c551d2-c98b-4dcf-aa50-c1ffe6b71689",
	"80528d35-8b0c-4c30-86ae-d91f4f890e84",
	"7e1e46ef-8366-47b2-a2d1-3f14cffeb9bf",
	"82380258-472c-47ca-8908-d4a519fa9df5",
	"73337337-5ba7-4227-8557-0fa3809363b2",
	"0feab139-1dcf-4356-b4de-2c307972dcc8",
	"746f8613-5854-41e3-96af-aed8f01a4667",
	"05dbf433-767a-4132-a6d7-e3ebfd025a57",
	"6393a827-9972-4757-afad-3b04b04773e8",
	"e564c03d-f541-452f-9bb7-9b8d4fc02fb3",
	"650bc4cc-1d61-4ca0-842a-2ae29244145e",
	"b0bf5859-1515-4363-97d7-73e9c765922c",
	"f942ab0a-9f82-4342-8211-c5e96c8f1638",
	"b0c800a5-d34e-4903-b744-3990c4bf61a4",
	"df272ced-0605-4be2-822c-4cbe1a4ea8fc",
	"32d130c0-e5a2-4141-98ed-5a5ee31a1134",
	"3680b9cc-0913-45f1-b27d-6674dd5a3b58",
	"e9133e36-fea8-40f5-8463-c736bd14a6c7",
	"ddc6b9e3-85e2-42ad-918c-8083a1d178c9",
	"fe6870e0-23e7-46bb-a0b3-64bd5e6df8b4",
	"856de434-2e29-47a5-97c2-0a2533ab8ac6",
]
BOOK = "https://api.pixellab.ai/mcp/ui-assets/47cf7d99-19e5-4fbb-986e-20f690d255a8/download"
VFX_URL = "https://api.pixellab.ai/mcp/pixel-tools/%s/%s"
# fx key: (export id, file stem, origin x, origin y, tint with the spell colour)
VFX = {
	"burst": ("c13b24bb-c865-4ecc-9075-b7475ec329c5", "fk-spell-burst", 48, 48, True),
	"ring": ("aa0644de-3493-4076-8faa-58d4890f1e96", "fk-spell-ring", 40, 92, True),
	"zone": ("1f12fa01-da64-4c4a-a64f-994b228080de", "fk-spell-zone", 64, 80, True),
	"pillar": ("599eaee1-2475-40f0-885a-992f67282e20", "fk-spell-pillar", 48, 110, True),
	"shock": ("1a0abeba-c122-48ee-bec8-38141be23273", "fk-spell-shock", 56, 40, True),
	"cloud": ("2f664cb0-45d8-4dce-b745-fea5e933ee64", "fk-spell-cloud", 74, 74, True),
	"roots": ("1bc8dd2b-3e74-4fbf-b7b4-5787daf0e06b", "fk-spell-roots", 26, 30, False),
}


def get(url: str) -> bytes:
	return urllib.request.urlopen(url, timeout=60).read()


def grey(im: Image.Image) -> Image.Image:
	"""Luminance, stretched so the brightest pixel is white (the game multiplies it by the spell colour)."""
	im = im.convert("RGBA")
	px = im.load()
	lums = [0.299 * px[x, y][0] + 0.587 * px[x, y][1] + 0.114 * px[x, y][2]
			for y in range(im.height) for x in range(im.width) if px[x, y][3] > 0]
	top = max(lums) if lums else 255.0
	for y in range(im.height):
		for x in range(im.width):
			r, g, b, a = px[x, y]
			v = min(255, int((0.299 * r + 0.587 * g + 0.114 * b) / top * 255.0 * 1.1))
			px[x, y] = (v, v, v, a)
	return im


def main() -> None:
	spells = list(json.load(open(os.path.join(ROOT, "data/spells.json")))["spells"].keys())
	out = os.path.join(ROOT, "assets/ui/spells")
	os.makedirs(out, exist_ok=True)
	for i, s in enumerate(spells):
		Image.open(io.BytesIO(get(ICONS % ICON_IDS[i]))).convert("RGBA").save(os.path.join(out, s + ".png"))
	book = Image.open(io.BytesIO(get(BOOK))).convert("RGBA")
	book.crop(book.getbbox()).save(os.path.join(ROOT, "assets/ui/spellbook.png"))
	vdir = os.path.join(ROOT, "assets/vfx")
	os.makedirs(vdir, exist_ok=True)
	for key, (eid, stem, ox, oy, tint) in VFX.items():
		sheet = Image.open(io.BytesIO(get(VFX_URL % (eid, stem + ".png")))).convert("RGBA")
		meta = json.loads(get(VFX_URL % (eid, stem + ".json")))
		frames = []
		for f in meta["frames"]:
			r = f["frame"]
			frames.append((sheet.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])), f.get("duration", 80)))
		while len(frames) > 1 and frames[-1][0].getbbox() is None:
			frames.pop()
		w, h = frames[0][0].size
		strip = Image.new("RGBA", (w * len(frames), h))
		for n, (im, _) in enumerate(frames):
			strip.paste(grey(im) if tint else im, (n * w, 0))
		strip.save(os.path.join(vdir, "spell_%s.png" % key))
		json.dump({"frames": len(frames), "w": w, "h": h, "origin": [ox, oy], "tint": tint,
				"length": sum(d for _, d in frames) / 1000.0}, open(os.path.join(vdir, "spell_%s.json" % key), "w"))
		print(key, len(frames), "frames", w, "x", h)


if __name__ == "__main__":
	main()
