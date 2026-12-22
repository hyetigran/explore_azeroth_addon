"""PROTOTYPE (throwaway, issue #8): audit every vendored Target Point against its own outline.

OpenMap defines x,y as "the middle of the ground that explores it" and `outline` as "that ground's
edges". So a Target Point outside its own outline is, by the dataset's own definition, not standing
on the ground that explores the piece. This measures that, offline, over all 549 pieces.

Run: lua5.5 tools/prototype-target-point-audit/dump.lua > pieces.json
     python3 tools/prototype-target-point-audit/audit.py pieces.json
"""
import json, math, sys
from collections import defaultdict

B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
IDX = {c: i for i, c in enumerate(B64)}

def decode(outline):
    """-> list of loops, each a list of (x, y) in zone-map normalized coords."""
    loops = []
    for chunk in outline.split(" "):
        if not chunk:
            continue
        assert len(chunk) % 4 == 0, f"bad loop length {len(chunk)}"
        pts = []
        for i in range(0, len(chunk), 4):
            n_x = IDX[chunk[i]] * 64 + IDX[chunk[i + 1]]
            n_y = IDX[chunk[i + 2]] * 64 + IDX[chunk[i + 3]]
            pts.append((n_x / 4095 * 1.25 - 0.125, n_y / 4095 * 1.25 - 0.125))
        loops.append(pts)
    return loops

def inside_even_odd(loops, px, py):
    """Even-odd ray cast across every loop at once: handles holes and islands alike."""
    crossings = 0
    for pts in loops:
        n = len(pts)
        for i in range(n):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % n]
            if (y1 > py) != (y2 > py):
                xint = x1 + (py - y1) * (x2 - x1) / (y2 - y1)
                if xint > px:
                    crossings += 1
    return crossings % 2 == 1

def seg_dist(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    if dx == 0 and dy == 0:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))

def clearance(loops, px, py):
    best = float("inf")
    for pts in loops:
        n = len(pts)
        for i in range(n):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % n]
            best = min(best, seg_dist(px, py, x1, y1, x2, y2))
    return best

def area(loops):
    """Even-odd net area: outer loops minus holes, via signed shoelace magnitudes."""
    total = 0.0
    for pts in loops:
        s = 0.0
        n = len(pts)
        for i in range(n):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % n]
            s += x1 * y2 - x2 * y1
        total += abs(s) / 2
    return total

def main(path):
    pieces = json.load(open(path))
    rows, outside, no_outline = [], [], []
    for p in pieces:
        if not p["outline"]:
            no_outline.append(p)
            continue
        loops = decode(p["outline"])
        a = area(loops)
        inside = inside_even_odd(loops, p["x"], p["y"])
        c = clearance(loops, p["x"], p["y"])
        row = dict(p, loops=len(loops), pts=sum(len(l) for l in loops), inside=inside,
                   clearance=c, area=a, ratio=(c / math.sqrt(a) if a > 0 else 0.0))
        rows.append(row)
        if not inside:
            outside.append(row)

    print(f"pieces              : {len(pieces)}")
    print(f"  with an outline   : {len(rows)}")
    print(f"  no outline (indoor): {len(no_outline)}  -> {[ (q['art'], q['key']) for q in no_outline ]}")
    print()
    print(f"Target Point OUTSIDE its own outline: {len(outside)} / {len(rows)}"
          f"  ({100*len(outside)/len(rows):.2f}%)")
    print()

    rows.sort(key=lambda r: r["ratio"])
    print("=== 20 tightest points (clearance / sqrt(area)); low = hugging an edge ===")
    for r in rows[:20]:
        print(f"  art {r['art']:>4} {r['key']:<18} inside={str(r['inside']):<5} "
              f"clr={r['clearance']:.5f} area={r['area']:.6f} ratio={r['ratio']:.4f} "
              f"loops={r['loops']} areas={r['areaIDs']}")
    print()
    print("=== multi-loop pieces (a hole or an archipelago; both make a centroid suspect) ===")
    multi = sorted((r for r in rows if r["loops"] > 1), key=lambda r: -r["loops"])
    print(f"  {len(multi)} of {len(rows)} pieces have >1 loop")
    for r in multi[:12]:
        print(f"  art {r['art']:>4} {r['key']:<18} loops={r['loops']:<3} inside={r['inside']} "
              f"ratio={r['ratio']:.4f}")
    print()
    print("=== smallest grounds by outline area (a sliver is hard to stand in) ===")
    for r in sorted(rows, key=lambda r: r["area"])[:12]:
        print(f"  art {r['art']:>4} {r['key']:<18} area={r['area']:.7f} clr={r['clearance']:.5f} "
              f"inside={r['inside']}")
    print()
    by_art = defaultdict(lambda: [0, 0])
    for r in rows:
        by_art[r["art"]][0] += 1
        if not r["inside"]:
            by_art[r["art"]][1] += 1
    bad = {a: v for a, v in by_art.items() if v[1]}
    print(f"=== arts with any outside point: {len(bad)} ===")
    for a, (tot, n) in sorted(bad.items(), key=lambda kv: -kv[1][1]):
        print(f"  art {a}: {n}/{tot}")

if __name__ == "__main__":
    main(sys.argv[1])
