"""Raise the hidden-floor plates to the original floors' height (2026-11-27, user: "Yes, fix it").

Usage (repo root): python tools/porting/fix_plate_height.py [--dry-run]
Then: python tools/porting/segment_pieces.py ; python tools/porting/chunk_segments.py

Why: lighten_terrain.py (2026-11-14) put each plate at y = top - thick * 0.1, taking a .vox model's origin as its
bottom. Measured in game (2026-11-27, RoadSegmentM6's bedrock vs its plates, same place): the engine centres a vox
model on its height too (floor(thick / 2) voxels below the origin): a 2-voxel plate at y 0 spans -0.1..+0.1, the
original voxagon (extrude 2) 0..+0.2. So every plate with thick >= 2 sat floor(thick / 2) * 10 cm too low (all
6468 / 2 = 3234 bedrock plates: 10 cm). Plates of thick 1 were right.

What it does: every <vox ... file=".../plate_<colour>_<nx>x<nz>x<thick>.vox"> in the segment files and their parts
at y 0 (where lighten_terrain.py put every plate: top - thick * 0.1 with top = thick * 0.1) gets pos y =
floor(thick / 2) * 0.1. Idempotent: plates no longer at y 0 are left alone.
"""
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FILES = (glob.glob(os.path.join(ROOT, "prefabs/spawnables/roadsegments/RoadSegment*.xml"))
         + glob.glob(os.path.join(ROOT, "prefabs/spawnables/roadsegments/parts/*.xml")))
PLATE = re.compile(r'<vox pos="([-\d.]+) ([-\d.]+) ([-\d.]+)"( file="MOD/assets/vox/terrainpieces/tiles/'
                   r'plate_\d+_\d+x\d+x(\d+)\.vox"[^>]*?)(/?)>')


def fmt(v):
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def main():
    dry = "--dry-run" in sys.argv
    total = files = 0
    for path in sorted(FILES):
        text = open(path, encoding="utf-8").read()
        count = [0]

        def repl(m):
            x, y, z, rest, thick, close = m.group(1), m.group(2), m.group(3), m.group(4), int(m.group(5)), m.group(6)
            if thick < 2 or float(y) != 0.0:
                return m.group(0)
            count[0] += 1
            return '<vox pos="%s %s %s"%s%s>' % (x, fmt((thick // 2) * 0.1), z, rest, close)
        new = PLATE.sub(repl, text)
        if count[0]:
            files += 1
            total += count[0]
            if not dry:
                open(path, "w", encoding="utf-8", newline="\n").write(new)
    print("%d plates raised in %d files%s" % (total, files, " (dry run)" if dry else ""))


if __name__ == "__main__":
    main()
