#!/usr/bin/env python3
"""Lists battle sprites of non-Light races with pixels in the team-recolour band (saturated hue 0.55-0.72).

The battle shader recolours that blue to crimson for the enemy, but only on Kingdom of Light units; other races
should not wear it anyway. Usage (repo root): tools/scan_team_blue.py   (needs Pillow)
"""
import colorsys
import json

from PIL import Image

units = json.load(open("data/units.json", encoding="utf-8"))
for key, d in units.items():
    if key.startswith("_") or d.get("race") in ("light", "none", None):
        continue
    try:
        img = Image.open(d["sheet"].replace("res://", "") + ".png").convert("RGBA")
    except OSError:
        print(f"{key}: sprite missing")
        continue
    n = 0
    for r, g, b, a in img.getdata():
        if a >= 128:
            h, s, _v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 0.55 < h < 0.72 and s > 0.45:
                n += 1
    if n:
        print(f"{key}: {n} blue pixels")
print("scan done")
