"""Facility shell from data/world/facility.json: walls with openings, floors, ceilings, frames.
Run:  blender -b --python blender/building.py"""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *
F = json.load(open(os.path.join(ROOT, "data/world/facility.json"), encoding="utf8")); H, T = F["height"], F["wall"]; K = 1000
a = Asset("facility", "building")
KINDS = {"w": (0.95, 2.45), "d": (0, 2.15), "e": (0, 2.4), "o": (0, 2.6), "g": (0.95, 2.35)}   # sill, head


def seg(w, u0, u1, y0, y1, th, mat, off=0.0, bevel=0, col=False):
    """Box between u0..u1 along the wall and y0..y1 in height."""
    if u1 - u0 < 0.004 or y1 - y0 < 0.004: return
    u, y, at = (u0 + u1) / 2 * K, (y0 + y1) / 2 * K, (w["at"] + off) * K; du, dy, dt = (u1 - u0) * K, (y1 - y0) * K, th * K
    c, s = ((u, y, at), (du, dy, dt)) if w["axis"] == "x" else ((at, y, u), (dt, dy, du))
    a.box(c, s, mat, bevel)
    if col: a.col(c, s)


for wi, w in enumerate(F["walls"]):
    cur = w["from"]; ops = sorted(w["open"], key=lambda o: o[1]); outer = w["at"] in (-9.4, 9.4) and w["axis"] == "x" or w["at"] in (0, 40) and w["axis"] == "z"
    chunks = []                                             # solid piers between openings, split for culling
    for k, u0, u1 in ops: chunks.append((cur, u0)); cur = u1
    chunks.append((cur, w["to"]))
    for ci, (u0, u1) in enumerate(chunks):
        a.node(f"wall_{wi}_{ci}", ((u0 + u1) / 2 * K, 0, w["at"] * K) if w["axis"] == "x" else (w["at"] * K, 0, (u0 + u1) / 2 * K))
        ext = T / 2 if w["axis"] == "z" else 0             # x walls run through, z walls butt against them
        s0, s1 = u0 + (ext if u0 == w["from"] and u0 not in (-9.4,) else 0), u1 - (ext if u1 == w["to"] and u1 not in (9.4,) else 0)
        seg(w, s0, s1, 0, H, T, "wall", col=True)
        for sd in (-1, 1): seg(w, s0, s1, 0, 0.09, 0.014, "skirting", sd * (T / 2 + 0.007))
        if ci < len(ops):
            k, o0, o1 = ops[ci]; sill, head = KINDS[k]; seg(w, o0, o1, head, H, T, "wall", col=True)
            if sill: seg(w, o0, o1, 0, sill, T, "wall", col=True); [seg(w, o0, o1, 0, 0.09, 0.014, "skirting", sd * (T / 2 + 0.007)) for sd in (-1, 1)]
            fr, ft = ("window_frame", 0.05) if k in "wg" else ("door_frame", 0.05); d = T + 0.03
            seg(w, o0, o0 + ft, sill, head, d, fr, bevel=3); seg(w, o1 - ft, o1, sill, head, d, fr, bevel=3); seg(w, o0 + ft, o1 - ft, head - ft, head, d, fr, bevel=3)
            if k in "wg":
                seg(w, o0 + ft, o1 - ft, sill, sill + ft, d, fr, bevel=3); n = 2 if o1 - o0 < 2.5 else 3
                for j in range(1, n): m = o0 + (o1 - o0) * j / n; seg(w, m - 0.02, m + 0.02, sill + ft, head - ft, 0.06, fr)
                if k == "w": seg(w, o0 - 0.04, o1 + 0.04, sill - 0.03, sill + 0.005, 0.2, "laminate", (0.1 if w["at"] <= 0 else -0.1), 4)
                a.node(f"glass_{wi}_{ci}", (0, 0, 0)); seg(w, o0 + ft, o1 - ft, sill + ft, head - ft, 0.008, "glass", col=True)
for r in F["rooms"]:
    x0, z0, x1, z1 = r["rect"]; c = ((x0 + x1) / 2 * K, (z0 + z1) / 2 * K); w, d = (x1 - x0) * K, (z1 - z0) * K
    a.node("floor_" + r["id"], (c[0], 0, c[1])); a.box((c[0], -50, c[1]), (w, 100, d), r["floor"]); a.col((c[0], -50, c[1]), (w, 100, d))
    a.node("ceil_" + r["id"], (c[0], H * K, c[1])); a.box((c[0], H * K + 25, c[1]), (w, 50, d), "ceiling")
# accent walls behind the front of each room
a.node("accents", (0, 0, 0))
for x, z0, z1, sd, m in ((8, -9.3, -1.5, 1, "wall_accent"), (17, -9.3, -1.5, 1, "wall_dado"), (26, -9.3, -1.5, 1, "wall_accent"), (10, 1.5, 9.3, -1, "wall_accent"), (17, 1.5, 9.3, -1, "wall_dado"), (25, 1.5, 9.3, -1, "wall_accent"), (31, 1.5, 9.3, 1, "wall_dado"), (0, -4.1, -1.5, 1, "wall_accent")): a.box(((x + sd * (T / 2 + 0.003)) * K, 1650, (z0 + z1) / 2 * K), (6, 3080, (z1 - z0) * K), m)
a.node("roof", (20000, H * K + 300, 0)); a.box((20000, H * K + 200, 0), (40600, 280, 19400), "concrete"); a.node("ground", (20000, -200, 0)); a.box((20000, -160, 0), (160000, 100, 160000), "concrete")
# corridor guidance strip and hazard marking in the workshop
a.node("marks", (0, 0, 0)); a.box((35500, 1, 4300), (8400, 2, 100), "hazard"); a.box((28000, 1, 3400), (5400, 2, 100), "hazard"); [a.box((20000, 1, z), (39600, 2, 60), "wall_accent") for z in (-1150, 1150)]
finish([a], "electroverse_building.blend")
