#!/usr/bin/env python3
"""Counts pixels in the faction-colour key band (saturated magenta, hue 0.815-0.88, saturation >= 0.5).

The team-key shader repaints that band to the owner's colour, so a town
marker must have its flag in the `team` ramp and nothing else in that band.
Shader: assets/shaders/team_key.gdshader. Usage (repo root): tools/scan_team_key.py assets/spritekiln/castle_orcs/castle_orcs.png [...]   (needs Pillow)
"""
import colorsys
import sys

from PIL import Image

for path in sys.argv[1:]:
    img = Image.open(path).convert("RGBA")
    n = 0
    for r, g, b, a in img.getdata():
        if a >= 128:
            h, s, _v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 0.815 < h < 0.88 and s >= 0.5:
                n += 1
    print(f"{path}: {n} key pixels")
