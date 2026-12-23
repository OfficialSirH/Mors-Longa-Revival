"""Put back parts whose chain repeats a SHAPE, so every shape of a road segment is spawned once (2026-11-26).

Usage (repo root): python tools/porting/fix_shape_ancestors.py [--dry-run]
Then: python tools/porting/segment_pieces.py ; python tools/porting/chunk_segments.py

Why (user, 2026-11-26: "those over-road billboards seem to spawn multiple in the same place"): split_heavy.py
(2026-11-14/15) moved static-looking children out of a segment's groups into prefabs/spawnables/roadsegments/parts/;
each part repeats its ancestor chain (start tags) so its content keeps its placement. When an ancestor is a shape
(a <vox> / <voxbox> / <voxagon> holding other elements: a gantry's beam with its lights and poles, a building model
with its windows), every such part spawns that shape again. Found: 109 shape elements in 2 to 9 copies, 74 of them
dynamic (L1 / L2 gantry beams x8, collapsing into a pile; M7 building3 x9; M6, B1, ...).

What it does, per segment: a part is "bad" when it holds a shape element that also exists in the segment file or in
another (not yet merged) part. The content of every bad part is merged back into the segment file as text, under the
deepest element of its chain that the segment file still has; elements the segment file lacks are inserted once
(several bad parts sharing a shape ancestor give one copy with all their children). The bad parts are listed in
tools/porting/parts_merged.txt, which segment_pieces.py skips (the files stay; nothing is deleted).

Check (fails before writing): afterwards every shape element key (its chain of start tags) occurs exactly once over
the segment file + its non-merged parts, and the set of shape keys is the same as before (nothing lost).
"""
import collections
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from split_decor import parse_spans

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SEG_DIR = os.path.join(ROOT, "prefabs", "spawnables", "roadsegments")
PART_DIR = os.path.join(SEG_DIR, "parts")
MERGED = os.path.join(ROOT, "tools", "porting", "parts_merged.txt")
SHAPES = ("vox", "voxbox", "voxagon")


def merged_list():
    if not os.path.exists(MERGED):
        return set()
    return {l.strip() for l in open(MERGED, encoding="utf-8") if l.strip() and not l.startswith("#")}


def nodes(text):
    """[(key, node)] in document order; key = tuple of start tags from the root."""
    out = []

    def walk(n, chain):
        for c in n.children:
            k = chain + (text[c.start:c.open_end],)
            out.append((k, c))
            walk(c, k)
    walk(parse_spans(text), ())
    return out


def shape_counts(seg_text, part_texts):
    cnt = collections.Counter()
    for t in [seg_text] + part_texts:
        for k, c in nodes(t):
            if c.name in SHAPES:
                cnt[k] += 1
    return cnt


class Ins:
    """An element to insert: its start tag, name, children (ordered, by key) and the text of a leaf."""
    def __init__(self, start, name, leaf):
        self.start, self.name, self.leaf = start, name, leaf
        self.kids = collections.OrderedDict()

    def render(self, indent):
        if not self.kids:
            return indent + self.leaf + "\n"
        start = self.start[:-2].rstrip() + ">" if self.start.endswith("/>") else self.start
        inner = "".join(k.render(indent + "\t") for k in self.kids.values())
        return indent + start + "\n" + inner + indent + "</%s>\n" % self.name


def fold_identical_siblings(text):
    """(2026-11-26) merge_joint_parts.py (2026-11-20) put parts back WITH their ancestor chain below the target
    group, so a shape ancestor came back as a second (third...) identical sibling of the original, each holding
    some of the children (RoadSegmentB1: tower1_2 x3; none of the 0172860 segment files had identical shape
    siblings). Fold them: the later copy's children move into the first, the later copy goes. Repeats until none."""
    folded = 0
    while True:
        pair = None

        def find(n):
            seen = {}
            for c in n.children:
                if c.name in SHAPES:
                    k = text[c.start:c.open_end]
                    if k in seen:
                        return seen[k], c
                    seen[k] = c
                r = find(c)
                if r:
                    return r
            return None
        pair = find(parse_spans(text))
        if not pair:
            return text, folded
        a, b = pair
        if b.end == b.open_end:
            inner = ""
        else:
            close_b = text.rfind("</" + b.name, b.start, b.end)
            inner = text[b.open_end:close_b]
        # remove b (whole lines)
        b_line = text.rfind("\n", 0, b.start) + 1
        b_end = text.find("\n", b.end - 1)
        b_end = len(text) if b_end < 0 else b_end + 1
        text = text[:b_line] + text[b_end:]
        if inner.strip():
            if a.end == a.open_end:     # self-closing first copy: open it
                start = text[a.start:a.open_end]
                text = text[:a.start] + start[:-2].rstrip() + ">" + inner.rstrip() + "\n</%s>" % a.name + text[a.end:]
            else:
                close_a = text.rfind("</" + a.name, a.start, a.end)
                line = text.rfind("\n", 0, close_a) + 1
                text = text[:line] + inner.strip("\n") + "\n" + text[line:]
        folded += 1


def fix_segment(seg, merged, dry):
    seg_path = os.path.join(SEG_DIR, seg + ".xml")
    seg_text, folded = fold_identical_siblings(open(seg_path, encoding="utf-8").read())
    if folded:
        print("%-16s %3d identical shape siblings folded" % (seg, folded))
        ET.fromstring(seg_text)
    part_paths = sorted(p for p in glob.glob(os.path.join(PART_DIR, seg + "_[0-9]*.xml"))
                        if os.path.basename(p) not in merged)
    part_texts = {p: open(p, encoding="utf-8").read() for p in part_paths}
    before = shape_counts(seg_text, list(part_texts.values()))
    dups = {k for k, v in before.items() if v > 1}
    if not dups:
        if folded and not dry:
            open(seg_path, "w", encoding="utf-8", newline="\n").write(seg_text)
        return []
    seg_nodes = nodes(seg_text)
    seg_map = {}
    for k, c in seg_nodes:
        seg_map.setdefault(k, c)
    bad = [p for p in part_paths if any(k in dups for k, c in nodes(part_texts[p]) if c.name in SHAPES)]
    # insertion trees, one per existing segment element (target)
    targets = collections.OrderedDict()   # key -> OrderedDict(child key -> Ins)
    for p in bad:
        t = part_texts[p]
        index = {}

        def walk(n, chain, parent_ins):
            for c in n.children:
                k = chain + (t[c.start:c.open_end],)
                if parent_ins is None and k in seg_map:
                    walk(c, k, None)           # still on the segment's own chain
                    continue
                if parent_ins is None:
                    holder = targets.setdefault(chain, collections.OrderedDict())
                else:
                    holder = parent_ins.kids
                ins = holder.get(k)
                if ins is None:
                    ins = Ins(t[c.start:c.open_end], c.name, t[c.start:c.end])
                    holder[k] = ins
                elif not c.children:
                    continue                    # the same leaf from another part: already there
                walk(c, k, ins)
        walk(parse_spans(t), (), None)
    # text edits: insert before each target's closing tag (or open a self-closing target)
    edits = []
    for tk, kids in targets.items():
        node = seg_map[tk]
        line_start = seg_text.rfind("\n", 0, node.start) + 1
        indent = re.match(r"[ \t]*", seg_text[line_start:]).group(0) + "\t"
        body = "".join(i.render(indent) for i in kids.values())
        if node.end == node.open_end:          # self-closing: <x .../> -> <x ...> body </x>
            start = seg_text[node.start:node.open_end]
            new = start[:-2].rstrip() + ">\n" + body + indent[:-1] + "</%s>" % node.name
            edits.append((node.start, node.end, new))
        else:
            close = seg_text.rfind("</" + node.name, node.start, node.end)
            close_line = seg_text.rfind("\n", 0, close) + 1
            edits.append((close_line, close_line, body))
    new_text = seg_text
    for a, b, s in sorted(edits, reverse=True):
        new_text = new_text[:a] + s + new_text[b:]
    ET.fromstring(new_text)                      # still well-formed
    remaining = [part_texts[p] for p in part_paths if p not in bad]
    after = shape_counts(new_text, remaining)
    assert set(after) == set(before), "%s: shapes lost or added (%d before, %d after)" % (seg, len(before), len(after))
    still = [k for k, v in after.items() if v > 1]
    assert not still, "%s: %d shapes still spawned more than once" % (seg, len(still))
    print("%-16s %3d duplicated shapes -> 0; %2d parts merged back under %d elements" % (seg, len(dups), len(bad),
          len(targets)))
    if not dry:
        open(seg_path, "w", encoding="utf-8", newline="\n").write(new_text)
    return [os.path.basename(p) for p in bad]


def main():
    dry = "--dry-run" in sys.argv
    merged = merged_list()
    new = []
    for path in sorted(glob.glob(os.path.join(SEG_DIR, "RoadSegment*.xml"))):
        new += fix_segment(os.path.basename(path)[:-4], merged, dry)
    print("%d parts merged back%s" % (len(new), " (dry run, nothing written)" if dry else ""))
    if not dry and new:
        with open(MERGED, "a", encoding="utf-8", newline="\n") as f:
            f.write("# (2026-11-26) parts whose chain repeated a shape, put back by fix_shape_ancestors.py\n")
            for n in new:
                f.write(n + "\n")


if __name__ == "__main__":
    main()
