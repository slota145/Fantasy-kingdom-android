#!/usr/bin/env python3
"""Pixel-art icons of unit upgrades from technologies and the Forge (Research.unit_upgrades).

Run: python3 tools/make_upgrade_icons.py   -> assets/ui/upgrades/<key>.png (20x20 badges, like the trait icons;
the UI draws them 1.5-2x). Same palette letters as tools/make_trait_icons.py ('.' = transparent).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_trait_icons import render  # noqa: E402

OUT = Path(__file__).resolve().parent.parent / "assets" / "ui" / "upgrades"

ICONS = {
	"melee": [   # a sword: sharper blades of the infantry
		"............wc",
		"...........wcb",
		"..........wcb.",
		".........wcb..",
		"........wcb...",
		".......wcb....",
		"......wcb.....",
		"..g..wcb......",
		"..yg.cb.......",
		"...ygb........",
		"...nTy........",
		"..nT..y.......",
		".nT...........",
		"oo............",
	],
	"ranged": [   # a burning arrow: the archers' damage
		"..........y...",
		".........ygo..",
		"........ygpo..",
		".......wygo...",
		"......wcbo....",
		".....tcb......",
		"....tT........",
		"...tT.........",
		"..tT..........",
		".tT...........",
		"rtT...........",
		"Rr............",
		".R............",
		"..............",
	],
	"cavalry": [   # a lance with a pennant: the cavalry's charge
		"............wc",
		"..........wcb.",
		"........rRcb..",
		".......rrRb...",
		"........Rt....",
		".......tT.....",
		"......tT......",
		".....tT.......",
		"....tT........",
		"...tT.........",
		"..gy..........",
		".tg...........",
		"tT............",
		"..............",
	],
	"armor": [   # a steel shield: armour
		"..............",
		"..cwwwwwwwwc..",
		".cwccccccccbc.",
		".cwcssssssbbc.",
		".cwcsCCCCsbbc.",
		".cwcsCyyCsbbc.",
		".cwcsCyyCsbbc.",
		".ccwsCCCCsbbc.",
		"..ccsssssbbc..",
		"..ccbssssbbc..",
		"...ccbsbbbc...",
		"....ccbbbc....",
		"......cc......",
		"..............",
	],
	"health": [   # a heart: more health (heavy cavalry)
		"..............",
		"..pppp..pppp..",
		".pwpppprpppRp.",
		".pwppppppppRR.",
		".ppppppppppRR.",
		".pppppppppRRR.",
		"..pppppppRRR..",
		"...pppppRRR...",
		"....ppRRRR....",
		".....pRRR.....",
		"......RR......",
		"..............",
		"..............",
		"..............",
	],
	"heal": [   # a glowing cross: stronger healing
		"..............",
		".....yyyy.....",
		".....ywwg.....",
		".....ywwg.....",
		".....ywwg.....",
		".yyyyywwgyyyy.",
		".ywwwwwwwwwwg.",
		".ywwwwwwwwwwg.",
		".ggggywwgggg..",
		".....ywwg.....",
		".....ywwg.....",
		".....ywwg.....",
		".....gggg.....",
		"..............",
	],
	"rune": [   # a glowing rune stone: the runic shield
		"..............",
		"....kkkkkk....",
		"...kWqqqqqk...",
		"..kWqqCqqqKk..",
		"..kqqCBCqqKk..",
		"..kqqqCqqqKk..",
		"..kqqqCqqqKk..",
		"..kqqCqCqqKk..",
		"..kqCqqqCqKk..",
		"..kqqqqqqqKk..",
		"..kKKKKKKKKk..",
		"...kkkkkkkk...",
		"..............",
		"..............",
	],
	"holy": [   # a sun: more damage against the undead and demons (crusade)
		"......y.......",
		"..y...y...y...",
		"...y..y..y....",
		"....yyyyy.....",
		"...ywwwwgy....",
		"yyyywwwwwgyyyy",
		"...ywwwwwgy...",
		"...yggggggy...",
		"....yyyyyy....",
		"...y..y..y....",
		"..y...y...y...",
		"......y.......",
		"..............",
		"..............",
	],
}


if __name__ == "__main__":
	for k, rows in ICONS.items():
		assert len(rows) == 14 and all(len(r) == 14 for r in rows), (k, [len(r) for r in rows])
	render(ICONS, OUT)
