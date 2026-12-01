#!/usr/bin/env python3
"""Turns a PixelLab character (the unzipped /mcp/characters/<id>/download) into a battle sheet the game reads
like a SpriteKiln export (BattleSheet): <out>/<name>.png (row 0 = idle, row 1 = attack, south-east only) and
<out>/<name>.json (meta.size + spritekiln.{frame_size, pivot, directions, animations}) and <out>/<name>.tres
(SpriteFrames with idle_se / attack_se, like a SpriteKiln export: menus such as the recruit preview play it).

A soft purple ground shadow is drawn under the feet (SpriteKiln sprites carry one; PixelLab's do not); the feet are
also the sprite's pivot. Every unit's arguments: tools/pixellab_units.tsv (tools/pixellab_regen.sh rebuilds them all).

Usage: tools/pixellab_sheet.py <unzipped dir> <out dir> <name> \
           [--idle idle] [--attack attack] [--idle-ms 150] [--attack-ms 80,110,160,50,80,100,120,130] \
           [--hit 4] [--windup 2] [--event hit] [--feet x,y]
       tools/pixellab_sheet.py --tres <out dir> <name>     # only (re)write the .tres from an existing .json
"""
import argparse
import glob
import json
import os
import sys

from PIL import Image, ImageDraw


def frames(root: str, anim: str) -> list:
    paths = sorted(glob.glob(os.path.join(root, "**", "animations", anim, "south-east", "frame_*.png"), recursive=True))
    if not paths:
        raise SystemExit(f"no south-east frames for animation '{anim}' under {root}")
    return [Image.open(p).convert("RGBA") for p in paths]


def feet(ims: list, share: float = 0.6) -> tuple:
    """Where the feet are: the bottom of the pixels that stay put (opaque in at least `share` of all the idle and
    attack frames) and the horizontal middle of their lowest 6 rows. Weapons, tails, whips and chained balls swing
    away during the attack, so they do not pull the shadow off the feet the way the lowest pixels of one frame do."""
    w, h = ims[0].size
    count = [0] * (w * h)
    for im in ims:
        for i, v in enumerate(im.getchannel("A").tobytes()):
            if v > 40:
                count[i] += 1
    need = share * len(ims)
    still = [c >= need for c in count]
    if not any(still):
        still = [c > 0 for c in count]
    bottom = max(i // w for i, s in enumerate(still) if s)
    xs = [x for y in range(max(0, bottom - 5), bottom + 1) for x in range(w) if still[y * w + x]]
    return (min(xs) + max(xs)) / 2.0, bottom


def with_shadow(im: Image.Image, cx: float, cy: float) -> Image.Image:
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    rx, ry = im.width * 0.2, im.width * 0.07
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(40, 20, 60, 90))
    sh.alpha_composite(im)
    return sh


def write_tres(out: str, name: str) -> None:
    """SpriteFrames of the sheet (idle_se loops, attack_se once); durations in seconds at speed 1."""
    with open(os.path.join(out, name + ".json")) as f:
        data = json.load(f)
    fs = data["spritekiln"]["frame_size"]
    subs, anims = [], []
    for clip, loop in (("idle", True), ("attack", False)):
        se = data["spritekiln"]["animations"][clip]["directions"]["se"]
        frames = []
        for n, ms in zip(se["frames"], se["durations"]):
            r = data["frames"][n]["frame"]
            sid = "AtlasTexture_%d" % len(subs)
            subs.append('[sub_resource type="AtlasTexture" id="%s"]\natlas = ExtResource("1_atlas")\n'
                        'region = Rect2(%d, %d, %d, %d)\n' % (sid, r["x"], r["y"], fs, fs))
            frames.append('{\n"duration": %s,\n"texture": SubResource("%s")\n}' % (round(ms / 1000.0, 3), sid))
        anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s_se",\n"speed": 1.0\n}'
                     % (", ".join(frames), "true" if loop else "false", clip))
    png = "res://" + os.path.relpath(os.path.join(out, name + ".png")).replace(os.sep, "/")
    text = ('[gd_resource type="SpriteFrames" load_steps=%d format=3]\n\n' % (len(subs) + 2)
            + '[ext_resource type="Texture2D" path="%s" id="1_atlas"]\n\n' % png
            + "\n".join(subs) + "\n[resource]\nanimations = [" + ", ".join(anims) + "]\n")
    with open(os.path.join(out, name + ".tres"), "w") as f:
        f.write(text)


def main() -> None:
    if len(sys.argv) == 4 and sys.argv[1] == "--tres":
        write_tres(sys.argv[2], sys.argv[3])
        return
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("name")
    ap.add_argument("--idle", default="idle")
    ap.add_argument("--attack", default="attack")
    ap.add_argument("--idle-ms", type=int, default=150)
    ap.add_argument("--attack-ms", default="80,110,160,50,80,100,120,130")
    ap.add_argument("--hit", type=int, default=4)
    ap.add_argument("--windup", type=int, default=2)
    ap.add_argument("--event", default="hit", help="the gameplay event at --hit (hit / release / cast)")
    ap.add_argument("--feet", default="", help="x,y of the feet in the frame when the automatic guess is off")
    a = ap.parse_args()

    idle = frames(a.src, a.idle)
    atk = frames(a.src, a.attack)
    size = idle[0].width
    if a.feet:
        cx, bottom = (float(v) for v in a.feet.split(","))
    else:
        cx, bottom = feet(idle + atk)
    pivot = (cx, bottom - 1.0)
    ams = [int(x) for x in a.attack_ms.split(",")]
    if len(ams) != len(atk):   # spread the default length over the clip's frames
        total = sum(ams)
        ams = [round(total / len(atk))] * len(atk)
    cols = max(len(idle), len(atk))
    sheet = Image.new("RGBA", (cols * size, 2 * size), (0, 0, 0, 0))
    names = {}
    for row, (clip, ims) in enumerate((("idle", idle), ("attack", atk))):
        names[clip] = []
        for i, im in enumerate(ims):
            sheet.alpha_composite(with_shadow(im, pivot[0], pivot[1]), (i * size, row * size))
            names[clip].append(f"{clip}_se_{i}")
    os.makedirs(a.out, exist_ok=True)
    sheet.save(os.path.join(a.out, a.name + ".png"))
    frames_json = {}
    for row, clip in enumerate(("idle", "attack")):
        for i, n in enumerate(names[clip]):
            frames_json[n] = {"frame": {"x": i * size, "y": row * size, "w": size, "h": size},
                              "duration": a.idle_ms if clip == "idle" else ams[i]}
    data = {
        "frames": frames_json,
        "meta": {"app": "pixellab (tools/pixellab_sheet.py)", "image": a.name + ".png",
                 "size": {"w": cols * size, "h": 2 * size}, "scale": "1"},
        "spritekiln": {
            "format": 1, "name": a.name, "frame_size": size, "pivot": {"x": pivot[0], "y": pivot[1]},
            "directions": ["se"], "view": "topdown",
            "animations": {
                "idle": {"loop": True, "directions": {"se": {"row": 0, "frames": names["idle"],
                         "durations": [a.idle_ms] * len(idle), "events": {}}}},
                "attack": {"loop": False, "directions": {"se": {"row": 1, "frames": names["attack"],
                           "durations": ams, "events": {str(a.windup): ["windup"], str(a.hit): [a.event]}}}},
            },
        },
    }
    with open(os.path.join(a.out, a.name + ".json"), "w") as f:
        json.dump(data, f, indent=1)
    write_tres(a.out, a.name)
    print(f"{a.name}: {size}px, idle {len(idle)}, attack {len(atk)}, pivot {pivot}")


if __name__ == "__main__":
    main()
