"""Writes levels/spawn_fillers.xml, or checks that it still has enough bodies.

    python tools/porting/spawn_fillers.py           # write the file
    python tools/porting/spawn_fillers.py --check   # compare its body count with the largest prefab the mod spawns

Why (2026-12-23, docs/CHANGES.md "Same voxels on host and clients"): Teardown's Spawn removes the overlapping voxels of a
new body or keeps them by the tag "nomerge" of an unrelated body, the one at the same place in the scene's list of bodies
(for the 5th spawned body: the 5th body of the scene). Players' characters have such bodies, and the list differs between
host and clients, so the same Spawn left different voxels on each and clients crashed. A level's own bodies come first in
that list on every machine: with enough untagged ones that are never deleted, every Spawn meets those.
Run --check after adding a prefab with several hundred bodies.
"""
import functools
import os
import sys
import xml.etree.ElementTree as ET

COUNT = 512
OUT = "levels/spawn_fillers.xml"
SPAWNED = "prefabs/spawnables"
SHAPES = ("vox", "voxbox", "compound", "voxagon", "voxscript")


@functools.lru_cache(None)
def bodies(path, depth=0):
    """How many bodies a Spawn of this prefab makes at most: <body>, props and wheels, instances included."""
    if depth > 14 or not os.path.isfile(path):
        return 0
    n = 0
    for e in ET.parse(path).getroot().iter():
        if e.tag in ("body", "wheel") or (e.tag in SHAPES and e.get("prop") == "true"):
            n += 1
        elif e.tag == "instance" and (e.get("file") or "").upper().startswith("MOD/"):
            n += bodies(e.get("file")[4:], depth + 1)
    return n


def main():
    if not os.path.isdir(SPAWNED):
        sys.exit("run it from the repo root")
    if "--check" not in sys.argv:
        with open(OUT, "w", encoding="utf-8", newline="\n") as f:
            f.write('<prefab version="1.6.0">\n\t<group name="spawn fillers: keep first in the level, see tools/porting/spawn_fillers.py">\n')
            f.write('\t\t<body tags="spawnfiller nodelete"/>\n' * COUNT)
            f.write("\t</group>\n</prefab>\n")
        print(f"{OUT}: {COUNT} bodies")
    have = sum(1 for _ in ET.parse(OUT).getroot().iter("body"))
    sizes = sorted(((bodies(os.path.join(d, f).replace("\\", "/")), os.path.join(d, f).replace("\\", "/")) for d, _, fs in os.walk(SPAWNED) for f in fs if f.endswith(".xml")), reverse=True)
    print(f"{have} fillers; largest spawned prefab: {sizes[0][0]} bodies ({sizes[0][1]})")
    if have < sizes[0][0]:
        sys.exit("NOT ENOUGH: raise COUNT and write the file again")


if __name__ == "__main__":
    main()
