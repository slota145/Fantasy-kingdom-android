#!/usr/bin/env python3
"""Pixel-art icons of province traits (data/traits.json) in the fairytale palette.

Run: python3 tools/make_trait_icons.py   -> assets/ui/traits/<key>.png (20x20: the outlined icon on a round
parchment badge, so it reads on any terrain; the map draws them 2x).
Each icon is a 14x14 grid of palette letters ('.' = transparent); the outline is added automatically.
"""
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "ui" / "traits"
OUTLINE = (0x2a, 0x20, 0x50, 255)   # ink, never black
PAL = {
	"w": "#fff8cf", "y": "#fde27a", "g": "#f2bd3a", "o": "#cf8a1c", "n": "#8a4a12",   # gold
	"c": "#c4daf0", "b": "#5f7bb0", "s": "#8fb0da", "B": "#2f50c0", "C": "#86b4f2",   # steel / blue
	"r": "#d8323c", "R": "#a81e34", "p": "#f0584a",                                   # red
	"m": "#d070e0", "M": "#9a38b8", "l": "#f2b0f4",                                   # violet
	"e": "#56b440", "E": "#2a8444", "L": "#94dc58",                                   # leaf
	"t": "#a8683e", "T": "#7a4630", "u": "#c98e52",                                   # wood
	"k": "#aaa4c6", "K": "#7c74a0", "W": "#f6f4fa", "q": "#d6d2e6",                   # stone
	"h": "#e2c49e", "H": "#b8907e",                                                   # plaster
}

ICONS = {
	"gems": [
		"..............",
		"....yyyyyy....",
		"...cwccwccb...",
		"..cwccwccbbb..",
		".CCCCCCCCBBBB.",
		"..CCcCCCBBBB..",
		"...CCcCCBBB...",
		"....CCcBBB....",
		".....CcBB.....",
		"......BB......",
		"..m.......l...",
		".mlm.....lml..",
		"..m.......l...",
		"..............",
	],
	"spices": [
		"..............",
		".....TTTT.....",
		"....tuuuut....",
		".....TTTT.....",
		"....hhhhhh....",
		"...hhHHHHhh...",
		"..hhgggggghh..",
		"..hgoooooogh..",
		"..hgoroorogh..",
		"..hgoooroogh..",
		"..hhgggggghh..",
		"...hhhhhhhh...",
		"....HHHHHH....",
		"..............",
	],
	"silk": [
		"..............",
		"..............",
		"...MMMMMMMM...",
		"..MmmmmmmmlM..",
		"..Mmmlmmmmm...",
		"..MmmmmmlmmM..",
		"..Mmmmmmmmm...",
		"..MMMMMMMMMM..",
		"..TTt....TTt..",
		".........m....",
		"..........ml..",
		"...........m..",
		"..............",
		"..............",
	],
	"incense": [
		"......q.......",
		".....q..q.....",
		"......q.q.....",
		".....q.q......",
		"......q.......",
		".....yyy......",
		"...ggwyygg....",
		"..goooooooo...",
		"..oonnnnnoo...",
		"...ooooooo....",
		"....nnnnn.....",
		"....n...n.....",
		"...nnn.nnn....",
		"..............",
	],
	"fertile": [
		"..............",
		"...y..y..y....",
		"..yg.yg.yg....",
		"..gy.gy.gy....",
		"..yg.yg.yg....",
		"..gy.gy.gy....",
		"...gy.gy.g....",
		"...o..o..o....",
		"....o.o.o.....",
		"....rrrrr.....",
		".....ooo......",
		".....o.o......",
		"....o...o.....",
		"..............",
	],
	"gold_vein": [
		"..............",
		"....KKKK......",
		"...KkkkkKK....",
		"..KkkygkkkK...",
		"..KkgwykkkK...",
		".KkkkkkkgykK..",
		".KkkkkkgwykK..",
		".KkygkkkkkkK..",
		".KgwykkkkkK...",
		"..KkkkkkKK....",
		"...KKKKK......",
		"..............",
		"..............",
		"..............",
	],
	"mana_spring": [
		"......l.......",
		".....lml......",
		"......l.......",
		"......C.......",
		".....CcC......",
		"....CccsC.....",
		"...CcwccsC....",
		"...CcccssC....",
		"...CccssBC....",
		"....CssBC.....",
		".....CCC......",
		"...KkkkkkK....",
		"..KkkkkkkkK...",
		"..............",
	],
	"old_forest": [
		"......E.......",
		".....EeE......",
		"....EeLeE.....",
		"...EeLeeeE....",
		"...EeeeLeE....",
		"..EeLeeeeeE...",
		"..EeeeeLeeE...",
		".EeLeeeeeeeE..",
		".EEEeeeLeEEE..",
		"...EEEEEEE....",
		"......T.......",
		".....tTt......",
		"....tTTTt.....",
		"..............",
	],
	"stud_farm": [
		"..............",
		"...ssssssss...",
		"..sccsccsccs..",
		"..sc......cs..",
		".scc......ccs.",
		".sc........cs.",
		".sc........cs.",
		".scc......ccs.",
		"..sc......cs..",
		"..ss......ss..",
		"..............",
		"..TtTtTtTtTt..",
		"..T...T....T..",
		"..............",
	],
	"natural_fortress": [
		"..............",
		"..BBBBBBBBBB..",
		"..BcccCCCCCB..",
		"..BcwcCCCCCB..",
		"..BcccCyCCCB..",
		"..BCCCyyyCCB..",
		"..BCCCCyCCCB..",
		"...BCCCyCCB...",
		"...BCCCCCCB...",
		"....BCCCCB....",
		".....BCCB.....",
		"......BB......",
		"..............",
		"..............",
	],
	"master_forge": [
		"..........p...",
		"........p..y..",
		"..KKKKKKKK.p..",
		".KqWWqqqqqK...",
		"..KkqkkkkK....",
		"....KkkK......",
		"....KkkK......",
		"...KkkkkK.....",
		"..KkkkkkkK....",
		"..KKKKKKKK....",
		"...TT..TT.....",
		"..TttTTttT....",
		"..............",
		"..............",
	],
	"ruins": [
		"..............",
		"...hhh........",
		"..hWWWh..hh...",
		"...qWq...hq...",
		"...qWq...qq...",
		"...qWq........",
		"...qWq..hh....",
		"...qWq..qq....",
		"...qWq..qq....",
		"..hWWWh.qq.e..",
		".hHHHHHHHHHEe.",
		".HHHHHHHHHHHH.",
		"..............",
		"..............",
	],
	"holy_site": [
		"......w.......",
		"......y.......",
		"...y.ywy.y....",
		"....ywwwy.....",
		"..yywwwwwyy...",
		"....ywwwy.....",
		"...y.ywy.y....",
		"......y.......",
		".....hhh......",
		"....hWWWh.....",
		"...hWqWqWh....",
		"...hWqWqWh....",
		"..HHHHHHHHH...",
		"..............",
	],
}


def hex_rgba(h: str) -> tuple:
	h = h.lstrip("#")
	return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def main() -> None:
	render(ICONS, OUT)


def render(icons: dict, out: Path) -> None:
	"""Draws every 14x14 icon of `icons` on its badge into out/<key>.png (also used by make_upgrade_icons.py)."""
	out.mkdir(parents=True, exist_ok=True)
	for key, rows in icons.items():
		assert len(rows) == 14 and all(len(r) == 14 for r in rows), key
		img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
		for y, row in enumerate(rows):
			for x, ch in enumerate(row):
				if ch != ".":
					img.putpixel((x + 1, y + 1), hex_rgba(PAL[ch]))
		px = img.load()
		solid = {(x, y) for y in range(16) for x in range(16) if px[x, y][3] > 0}
		for x, y in [(x, y) for y in range(16) for x in range(16)]:
			if (x, y) in solid:
				continue
			if any((x + dx, y + dy) in solid for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
				px[x, y] = OUTLINE
		badge = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
		bp = badge.load()
		for y in range(20):
			for x in range(20):
				d = ((x - 9.5) ** 2 + (y - 9.5) ** 2) ** 0.5
				if d <= 8.6:
					bp[x, y] = hex_rgba("#f6e4c2") if y < 12 else hex_rgba("#e2c49e")
				elif d <= 9.8:
					bp[x, y] = OUTLINE
		badge.alpha_composite(img, (2, 2))
		badge.save(out / f"{key}.png")
	print(f"{len(icons)} icons -> {out}")


if __name__ == "__main__":
	main()
