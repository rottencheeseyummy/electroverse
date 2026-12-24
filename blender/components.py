"""Electronic components, modules, boards and instruments.
Run:  blender -b --python blender/components.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *
P = 2.54; ALL = []
def A(name): a = Asset(name); ALL.append(a); return a


def axial(name, span, L, R, mat, bands=(), bulge=0.0):
    a = A(name); c = (span / 2, R + 0.9, 0); r = R; b = bulge
    a.lathe(c, [(r * 0.55, -L / 2), (r + b, -L / 2 + 0.5), (r + b, -L / 2 + 1.5), (r, -L / 2 + 2.0), (r, L / 2 - 2.0), (r + b, L / 2 - 1.5), (r + b, L / 2 - 0.5), (r * 0.55, L / 2)] if b else [(r * 0.8, -L / 2), (r, -L / 2 + 0.25), (r, L / 2 - 0.25), (r * 0.8, L / 2)], mat, "x", 18)
    for t, w, m in bands: a.cyl((c[0] + t * L, c[1], 0), r + (b if abs(t) > 0.3 else 0) + 0.03, w, m, "x", 18)
    for sg, x in ((1, 0), (-1, span)): a.tube([(c[0] - sg * L / 2 + 0.2 * sg, c[1], 0), (x + sg * 0.9, c[1], 0), (x + sg * 0.25, c[1] - 0.3, 0), (x, c[1] - 0.95, 0), (x, -5.5, 0)], 0.3, "solder", 6)
    return a


def board(name, w, d, y=2.0, t=1.6, tex=None, cx=0, cz=0, mat="plastic_dark"):
    a = A(name); a.box((cx, y + t / 2, cz), (w, t, d), mat); a.quad((cx, y + t + 0.03, cz), w, d, "T_pcb/" + (tex or name)); return a, y + t


def male(a, cid, y, right_angle=True):
    """Pin row at the board edge, ends bent up so that jumper wires can be plugged."""
    a.header([(x, z) for n, x, yy, z in pins(cid)], y - 0.4, 6.4)


def to92(name, n=3, flat=True):
    a = A(name); c = (P, 7.2, 0); poly = [(c[0] + 2.4 * math.cos(math.radians(t)), 2.4 * math.sin(math.radians(t))) for t in range(-220, 41, 20)]
    a.prism(poly, 4.9, 9.5, "silicon", bevel=0.15); a.legs([(k * P, 0) for k in range(n)], top=5.0, r=0.25); return a


# --- passive and basic parts --------------------------------------------------
a = A("breadboard"); a.box((0, 4.15, 0), (165.1, 8.3, 54.6), "plastic_white", 0.8); a.quad((0, 8.33, 0), 163.6, 53.1, "T_pcb/breadboard"); a.box((0, 8.0, 0), (163, 0.8, 1.6), "plastic_light")
for z in (-27.8, 27.8):
    for x in (-60, 0, 60): a.box((x, 4, z), (6, 5, 1.2), "plastic_white", 0.3)
axial("resistor", 4 * P, 6.4, 1.05, "resistor_body", [(-0.36, 0.55, "band1"), (-0.16, 0.55, "band2"), (0.04, 0.55, "band3"), (0.36, 0.55, "band4")], 0.22)
axial("diode", 4 * P, 5.2, 1.35, "silicon", [(0.32, 0.8, "plastic_light")]); axial("zener", 3 * P, 3.8, 0.95, "ceramic_orange", [(0.30, 0.6, "plastic_black")])
a = A("rheostat"); a.box((P, 4.2, 0), (6.8, 6.6, 6.8), "plastic_blue", 0.3); a.node("dyn_knob_pos", (P, 7.5, 0)); a.cyl((P, 7.9, 0), 2.6, 0.8, "plastic_white", bevel=0.15); a.box((P, 8.35, 0), (4.2, 0.12, 0.7), "steel_dark"); a.box((P, 8.36, 0), (0.7, 0.12, 4.2), "steel_dark"); a.node("body"); a.legs([(0, 0), (2 * P, 0)])
a = A("potentiometer"); c = 2 * P; a.cyl((c, 6.0, 0), 8.2, 7.0, "steel_plain", seg=28, bevel=0.6); a.box((c, 3.4, 0), (15, 1.6, 9), "ceramic", 0.2); a.cyl((c, 11.6, 0), 3.4, 4.4, "brass", seg=18); a.legs([(0, 0), (c, 0), (2 * c, 0)], top=3.2, r=0.45); a.knob("pos", (c, 13.8, 0), 6.0, 9, "y", "plastic_dark")
def led(name, legs):
    a = A(name); cx = (legs - 1) * P / 2; a.cyl((cx, 3.9, 0), 2.9, 1.0, "lens"); a.legs([(k * P, 0) for k in range(legs)], top=3.4, r=0.25)
    if legs == 2: a.box((cx - 0.55, 5.6, 0), (0.5, 2.6, 0.5), "steel_plain"); a.box((cx + 0.5, 5.9, 0), (1.1, 1.8, 0.6), "steel_plain")
    a.node("dyn_lens", (cx, 6, 0)); a.lathe((cx, 4.4, 0), [(2.5, 0), (2.5, 5.0)] + [(2.5 * math.cos(math.radians(t)), 5.0 + 2.5 * math.sin(math.radians(t))) for t in (20, 40, 60, 75)] + [(0, 7.5)], "lens", seg=20); a.node("body")
led("led", 2); led("rgb_led", 4)
a = A("capacitor_ceramic"); a.lathe((P, 4.4, 0), [(0.01, -1.1), (2.2, -1.1), (2.9, -0.5), (2.9, 0.5), (2.2, 1.1), (0.01, 1.1)], "cap_ceramic", "z", 18); a.tube([(P - 1.2, 3, 0), (P - 1.4, 1.6, 0), (0, 0.9, 0), (0, -5.5, 0)], 0.27, "solder", 6); a.tube([(P + 1.2, 3, 0), (P + 1.4, 1.6, 0), (2 * P, 0.9, 0), (2 * P, -5.5, 0)], 0.27, "solder", 6)
a = A("capacitor_electrolytic"); x = P / 2; a.lathe((x, 0.8, 0), [(3.6, 0), (4.0, 0.3), (4.0, 1.4), (3.7, 1.8), (4.0, 2.2), (4.0, 12.2), (3.6, 12.6)], "cap_sleeve", seg=24); a.cyl((x, 13.42, 0), 3.5, 0.1, "alu", seg=24)
for r in (0, 60, 120): a.box((x, 13.5, 0), (6.4, 0.1, 0.25), "steel_dark", rot=("y", r))
a.prism([(x + 4.05 * math.cos(math.radians(t)), 4.05 * math.sin(math.radians(t))) for t in range(-24, 25, 8)] + [(x + 3.5, 0)], 2.8, 12.9, "plastic_light"); a.box((x + 4.03, 8, 0), (0.12, 2.2, 0.6), "cap_sleeve"); a.legs([(0, 0), (P, 0)])
a = A("inductor"); x = 1.5 * P; a.cyl((x, 1.6, 0), 4.4, 1.6, "ferrite", seg=24, bevel=0.2); a.cyl((x, 9.0, 0), 4.4, 1.6, "ferrite", seg=24, bevel=0.2); a.lathe((x, 2.4, 0), [(3.0, 0)] + [(3.4 + 0.25 * (k % 2), 0.3 + k * 0.42) for k in range(14)] + [(3.0, 5.9)], "copper", seg=24); a.legs([(0, 0), (3 * P, 0)])
to92("npn")
a = A("hall_sensor"); a.prism([(P - 2, 1.0), (P + 2, 1.0), (P + 2, 0.2), (P + 1.4, -0.55), (P - 1.4, -0.55), (P - 2, 0.2)], 4.6, 7.8, "silicon"); a.legs([(k * P, 0) for k in range(3)], top=4.7, r=0.22)
a = A("nmos"); a.box((P, 9.5, 0.2), (10.2, 9.2, 4.2), "silicon", 0.25); a.prism([(P - 5.1, 14), (P - 5.1, 19.6), (P - 3.6, 20.4), (P + 3.6, 20.4), (P + 5.1, 19.6), (P + 5.1, 14)], -1.9, -0.7, "steel_plain", "z"); a.box((P, 9.4, -1.85), (10.0, 9.2, 0.5), "steel_plain"); a.cyl((P, 17.2, -0.66), 1.8, 0.1, "plastic_black", "z", 16); a.legs([(k * P, 0) for k in range(3)], top=5.2, r=0.4)
a = A("push_button"); c = (P, 0, 1.5 * P); a.box((c[0], 2.2, c[2]), (6.1, 3.4, 6.1), "plastic_black", 0.2); a.box((c[0], 4.0, c[2]), (6.1, 0.3, 6.1), "steel_plain", 0.1)
for sx in (-1, 1):
    for sz in (-1, 1): a.cyl((c[0] + sx * 2.3, 4.2, c[2] + sz * 2.3), 0.5, 0.3, "steel_dark", seg=10)
a.legs([(0, 0), (2 * P, 0), (0, 3 * P), (2 * P, 3 * P)], top=1.5, r=0.4); a.node("dyn_press", (c[0], 4.2, c[2])); a.cyl((c[0], 5.0, c[2]), 1.75, 1.7, "plastic_black", bevel=0.2); a.node("body")
a = A("toggle_switch"); a.box((P, 3.6, 0), (8.6, 5.6, 4.2), "plastic_black", 0.2); a.box((P, 6.5, 0), (8.6, 0.4, 4.3), "steel_plain", 0.1); a.node("dyn_lever", (P, 6.6, 0)); a.box((P, 9.2, 0), (2.0, 5.2, 2.0), "plastic_light", 0.3); a.node("body"); a.legs([(k * P, 0) for k in range(3)], top=1.2)
a = A("dip_switch"); c = (1.5 * P, 1.5 * P); a.box((c[0], 3.2, c[1]), (11.6, 4.6, 7.2), "plastic_red", 0.2); a.legs([(k * P, z) for k in range(4) for z in (0, 3 * P)], top=2)
for k in range(4): a.box((k * P, 5.45, c[1]), (1.5, 0.2, 3.8), "plastic_black"); a.node(f"dyn_bit{k + 1}", (k * P, 5.9, c[1])); a.box((k * P, 5.9, c[1]), (1.2, 0.9, 1.5), "plastic_white", 0.1); a.node("body")
a = A("fuse"); L = 8 * P; a.cyl((L / 2, 5.2, 0), 2.6, 15, "glass", "x", 20); a.tube([(3, 5.2, 0), (L / 2, 5.0, 0), (L - 3, 5.2, 0)], 0.12, "steel_plain", 6)
for x in (3.2, L - 3.2): a.cyl((x, 5.2, 0), 2.75, 5, "steel_plain", "x", 20, bevel=0.3); a.box((x, 2.6, 0), (3.2, 1.0, 6), "brass", 0.2); [a.box((x, 4.6, s * 3.0), (3.2, 4.6, 0.45), "brass", 0.1) for s in (-1, 1)]
a.box((L / 2, 1.3, 0), (22, 1.8, 7.4), "plastic_black", 0.3); a.legs([(0, 0), (L, 0)], top=1)
a = A("buzzer"); x = 1.5 * P; a.lathe((x, 0.8, 0), [(5.9, 0), (6.0, 0.4), (6.0, 7.8), (5.4, 8.5), (1.3, 8.5), (1.3, 6.5), (0, 6.5)], "plastic_black", seg=30); a.cyl((x, 9.33, -3.6), 0.9, 0.08, "plastic_light", seg=12); a.legs([(0, 0), (3 * P, 0)])
a = A("seven_segment"); c = (2 * P, 3 * P); a.box((c[0], 4.4, c[1]), (12.5, 6.8, 19), "plastic_black", 0.2); a.box((c[0], 7.82, c[1]), (12.1, 0.1, 18.6), "indicator"); a.legs([(k * P, z) for k in range(5) for z in (0, 6 * P)], top=1.4)
def seg(nm, x, z, w, d): a.node("dyn_seg_" + nm, (c[0] + x, 7.95, c[1] + z)); a.box((c[0] + x, 7.95, c[1] + z), (w, 0.12, d), "lens"); a.node("body")
for nm, x, z, w, d in (("a", 0, -6.4, 5.4, 1.2), ("g", 0, 0, 5.4, 1.2), ("d", 0, 6.4, 5.4, 1.2), ("f", -3.3, -3.2, 1.2, 5.2), ("b", 3.3, -3.2, 1.2, 5.2), ("e", -3.3, 3.2, 1.2, 5.2), ("c", 3.3, 3.2, 1.2, 5.2), ("dp", 5.1, 6.6, 1.2, 1.2)): seg(nm, x, z, w, d)
a = A("ldr"); x = P / 2; a.cyl((x, 7.6, 0), 2.5, 2.0, "ceramic", "y", 20); a.cyl((x, 8.7, 0), 2.35, 0.25, "epoxy_blue", seg=20)
for k in range(5): a.box((x + (0.35 if k % 2 else -0.35), 8.86, -1.4 + k * 0.7), (3.0, 0.08, 0.26), "ceramic_orange")
a.legs([(0, 0), (P, 0)], top=6.8, r=0.22)
a = A("relay"); a.box((7.6, 8.4, 3.81), (19.2, 15.2, 15.4), "plastic_blue", 0.4); a.box((7.6, 16.05, 3.81), (15, 0.1, 9), "plastic_white"); a.legs([(0, 0), (3 * P, 0), (0, 3 * P), (6 * P, 0), (6 * P, 3 * P)], top=1.5, r=0.4)

# --- power --------------------------------------------------------------------
a = A("battery"); a.box((0, 8.8, 3), (26, 17, 42), "plastic_navy", 1.6, 2); a.box((0, 8.8, 14), (26.2, 17.2, 14), "ceramic_orange", 1.6, 2); a.box((0, 8.8, -18.6), (25, 16.4, 1.6), "steel_plain", 0.6); a.lathe((-6.3, 8.8, -22), [(2.9, -2), (2.9, 1.5), (2.2, 2.4), (2.2, 2.6)], "chrome", "z", 16); a.lathe((6.3, 8.8, -22), [(4.0, -2), (3.5, 0.6), (4.2, 2.0)], "chrome", "z", 6)
for x, m in ((-6.3, "plastic_red"), (6.3, "plastic_black")): a.cyl((x, 14.5, -23), 4.4, 7, m, "y", 18, bevel=0.8); a.cyl((x, 18.05, -23), 1.6, 0.4, "brass", seg=12)
a = A("battery_holder"); a.box((0, 2, 0), (65, 4, 62), "plastic_black", 1.0)
for s in (-1, 1): a.box((s * 31.6, 8, 0), (1.8, 12, 62), "plastic_black", 0.4)
for k in range(4):
    z = -23.2 + k * 15.4; d = 1 if k % 2 else -1; a.cyl((0, 10, z), 7.1, 46, "plastic_dark", "x", 24, bevel=0.4); a.cyl((d * 14, 10, z), 7.15, 18, "ceramic_orange", "x", 24); a.cyl((d * 24.4, 10, z), 2.7, 2, "steel_plain", "x", 14)
    if k < 3: a.box((0, 5, z + 7.7), (58, 6, 1), "plastic_black")
a.box((30, 6.2, -31), (12, 7.4, 6), "plastic_black", 0.4); [a.screw(x, 9.6, -31, 1.9) for x in (27, 33)]; a.box((-20, 7, -32), (14, 7, 7), "plastic_black", 0.4); a.node("dyn_lever", (-20, 10.6, -32)); a.box((-20, 11, -32), (5, 1.8, 4), "plastic_red", 0.3)
a, y = board("usb_power", 22, 30); a.box((0, y + 1.6, -11.5), (9, 3.2, 7), "steel_plain", 0.7); a.box((0, y + 1.6, -15.02), (7.6, 1.8, 0.1), "plastic_black"); male(a, "usb_power", y); a.smd(-6, y, 0, "c"); a.smd(6, y, 0, "r"); a.node("dyn_ind_pwr", (6, y + 0.5, 4)); a.box((6, y + 0.4, 4), (1.6, 0.7, 0.9), "indicator")
a = A("ground"); a.box((0, 1.5, 0), (20, 3, 20), "plastic_dark", 0.8); a.lathe((0, 3, 0), [(7, 0), (7, 3), (5.5, 4), (5.5, 11), (4.6, 12), (2.2, 12), (2.2, 8)], "plastic_green", seg=24); a.cyl((0, 10, 0), 2.1, 8, "brass", seg=14); a.box((0, 3.05, 8.4), (6, 0.1, 0.8), "plastic_white"); a.box((0, 3.05, 7), (9, 0.1, 0.8), "plastic_white")
def conv(name, w, d, trim):
    a, y = board(name, w, d); a.cyl((-w * 0.32, y + 5, 0), 4.0, 10, "alu", seg=20, bevel=0.4); a.cyl((w * 0.32, y + 5, 0), 4.0, 10, "alu", seg=20, bevel=0.4); a.box((w * 0.05, y + 3.4, d * 0.16), (10, 6.8, 9), "ferrite", 0.8); a.chip((-w * 0.10, y, -d * 0.2), 8, 5, 2.6, 4); a.knob("volts", (w * 0.12, y + 6, -d * 0.30), 1.2, 1.2, "y", "brass", "brass"); a.box((w * 0.12, y + 3, -d * 0.30), (9.4, 6, 4.4), "plastic_blue", 0.2)
    for n, x, yy, z in pins(name): a.cyl((x, y + 0.6, z), 1.4, 1.2, "solder", seg=12, bevel=0.3)
    return a
conv("buck_converter", 43, 21, 1); conv("boost_converter", 36, 17, 1)
a = A("dcdc_isolated"); a.box((0, 6.5, 0), (32, 9.5, 20), "plastic_black", 0.6); a.quad((0, 11.28, 0), 1, 1, "plastic_black"); a.box((0, 11.3, 0), (24, 0.08, 8), "plastic_light"); [a.legs([(x, z)], y=0, top=2.4, r=0.5) or a.cyl((x, 3, z), 1.4, 2, "solder", seg=10) for n, x, yy, z in pins("dcdc_isolated")]
a = A("ideal_vsource"); a.box((0, 1.5, 0), (16, 3, 24), "plastic_dark", 0.6); a.lathe((0, 3, 0), [(6, 0), (6, 1.4), (5, 2), (0, 2)], "plastic_light", seg=28); [a.cyl((0, 4, z), 2, 3, m, seg=14) for z, m in ((-8, "plastic_red"), (8, "plastic_black"))]
def cabinet(name, w, h, d, tex, tw, th, mat="powder_grey"):
    """Instrument housing standing on the bench, front at z = d/2."""
    a = A(name); a.box((0, h / 2 + 4, -2), (w, h - 4, d - 8), mat, 2.0, 2); a.box((0, h / 2 + 4, d / 2 - 4), (w, h, 6), "plastic_dark", 2.0, 2); a.quad((0, h / 2 + 4, d / 2 - 0.95), tw, th, "T_faces/" + tex, "z")
    for x in (-w / 2 + 12, w / 2 - 12):
        for z in (-d / 2 + 14, d / 2 - 14): a.cyl((x, 2, z), 5, 4, "rubber", seg=14)
    for k in range(9):
        for sx in (-1, 1): a.box((sx * (w / 2 + 0.02), h * 0.6, -d * 0.32 + k * 7), (0.3, h * 0.42, 2.4), "ferrite")
    return a
FZ = lambda d: d / 2 - 1
a = cabinet("bench_psu", 130, 155, 215, "psu", 126, 150); f = FZ(215); cy = 155 / 2 + 4
for nm, y in (("dyn_screen_v", 25), ("dyn_screen_a", 49)): pass
a.node("dyn_screen", (0, cy + 38, f + 0.4)); a.box((0, cy + 38, f + 0.2), (104, 48, 0.4), "glass_dark"); a.node("body")
a.knob("volts", (-30, cy - 21, f), 10, 15); a.knob("limit", (30, cy - 21, f), 10, 15); a.box((-39, cy - 56, f + 0.8), (20, 14, 2), "plastic_black", 0.5); a.node("dyn_lever", (-39, cy - 56, f + 2)); a.box((-39, cy - 56, f + 3), (15, 10, 3), "plastic_red", 0.8); a.node("body")
a.node("dyn_ind_pwr", (-24, cy - 56, f + 1)); a.cyl((-24, cy - 56, f + 1), 2, 2, "indicator", "z", 14); a.node("body")
for n, x, y, z in pins("bench_psu"): a.post(x, y, f, {"-": "plastic_blue", "GND": "plastic_green", "+": "plastic_red"}[n])
a.tube([(-40, 160, 0), (-40, 172, 0), (40, 172, 0), (40, 160, 0)], 3, "plastic_black", 8)
a = cabinet("function_generator", 150, 70, 160, "function_gen", 146, 66); f = FZ(160); cy = 39; a.node("dyn_screen", (-32, cy + 10, f + 0.4)); a.box((-32, cy + 10, f + 0.2), (66, 22, 0.4), "glass_dark"); a.node("body"); a.knob("freq", (20, cy + 12, f), 7.5, 13); a.knob("vpp", (52, cy + 12, f), 7.5, 13); a.node("dyn_lever", (-55, cy - 14, f + 1)); a.box((-55, cy - 14, f + 2), (12, 8, 4), "plastic_green", 0.8); a.node("body")
for x, k in ((-32, "sine"), (-20, "square"), (-8, "triangle")): a.box((x, cy - 14, f + 1.5), (8, 6, 3), "plastic_grey", 0.6)
for n, x, y, z in pins("function_generator"): a.post(x, y, f, "plastic_red" if n == "OUT" else "plastic_black", 5.5)
a = cabinet("oscilloscope", 320, 150, 130, "scope", 316, 146, "powder_light"); f = FZ(130); cy = 79; a.node("dyn_screen", (-62, cy + 3, f + 0.5)); a.quad((-62, cy + 3, f + 0.5), 168, 108, "screen", "z"); a.node("body")
for x in (52, 92, 134): a.knob("s%d" % x, (x, cy, f), 7.5, 12); a.knob("p%d" % x, (x, cy - 27, f), 4.5, 9)
a.node("dyn_ind_run", (134, cy + 43, f + 1)); a.box((134, cy + 43, f + 1.2), (20, 9, 3), "indicator", 0.8); a.node("body")
for n, x, y, z in pins("oscilloscope"): a.cyl((x, y, f + 5), 6.5, 12, "steel_plain", "z", 20, bevel=0.5); a.cyl((x, y, f + 11.1), 3.4, 0.4, "plastic_white", "z", 16); a.cyl((x, y, f + 11.4), 1.0, 0.6, "gold", "z", 10); a.cyl((x, y, f + 1.5), 8.5, 2, {"CH1": "plastic_yellow", "CH2": "plastic_blue", "GND": "plastic_green"}[n], "z", 20)
a.tube([(-120, 152, -20), (-118, 172, -20), (118, 172, -20), (120, 152, -20)], 5, "plastic_dark", 10)
a = A("multimeter"); a.box((0, 17, 0), (82, 30, 165), "plastic_yellow", 7, 3); a.box((0, 19, 0), (75, 30, 157), "plastic_dark", 5, 2); a.quad((0, 34.05, 0), 74, 150, "T_faces/dmm"); a.node("dyn_screen", (0, 34.4, -52)); a.quad((0, 34.3, -52), 57, 27, "lens_clear"); a.node("body")
a.knob("mode", (0, 34, 5), 15, 9, "y", "plastic_black")
for n, x, y, z in pins("multimeter"): a.lathe((x, 33.6, z), [(6.2, 0), (6.2, 1.6), (3.0, 1.6), (3.0, -6)], "plastic_red" if n == "RED" else "plastic_black", seg=22); a.cyl((x, 31, z), 2.0, 4, "brass", seg=12)

# --- boards ---------------------------------------------------------------------
def arduino(name, w, mcu):
    a = A(name); a.box((0, 2.8, 0), (w, 1.6, 53.4), "plastic_teal"); a.quad((0, 3.63, 0), w, 53.4, "T_pcb/" + name); y = 3.6
    rows = COMP[name]["pinrows"]
    for r in rows: a.header([(r["at"][0] + k * r["step"][0], r["at"][2] + k * r["step"][1]) for k in range(len(r["names"]))], y, 6.4, True)
    a.box((-w / 2 + 2, y + 5.4, -13), (16, 10.8, 12), "steel_plain", 0.4); a.box((-w / 2 - 6.05, y + 5.4, -13), (0.1, 7.6, 8), "plastic_black"); a.box((-w / 2 + 5, y + 5.4, 18), (14, 10.8, 9), "plastic_black", 0.5); a.cyl((-w / 2 - 2.1, y + 6.2, 18), 3.0, 0.3, "ferrite", "x", 18)
    a.cyl((-w / 2 + 20, y + 3, 16), 3.2, 6, "alu", seg=18, bevel=0.3); a.cyl((-w / 2 + 28, y + 3, 16), 3.2, 6, "alu", seg=18, bevel=0.3); a.box((-w / 2 + 21, y + 1.8, -4), (11, 3.4, 4.2), "chrome", 1.4, 2)
    mcu(a, y); a.box((-w / 2 + 13, y + 1.6, -21.5), (6, 3, 6), "steel_plain", 0.3); a.node("dyn_press", (-w / 2 + 13, y + 3.4, -21.5)); a.cyl((-w / 2 + 13, y + 3.6, -21.5), 1.7, 1.4, "plastic_red", bevel=0.2); a.node("body")
    for k, (nm, x, z) in enumerate((("led", -8.6, -17), ("pwr", 24 if w < 90 else 30, -12), ("tx", -8.6, -13), ("rx", -8.6, -10.5))): a.node("dyn_ind_" + nm, (x, y + 0.5, z)); a.box((x, y + 0.45, z), (1.8, 0.8, 1.0), "indicator", 0.1); a.node("body")
    for x, z in ((-14, -14), (-14, -11), (-16, 9), (-13, 9), (8, -14), (11, -14)): a.smd(x, y, z, "r" if x > 0 else "c")
    for x in (w / 2 - 6, -w / 2 + 14): 
        for z in (-20, 20): a.cyl((x, 1, z), 2.4, 2, "rubber", seg=12)
def dip28(a, y): a.box((-5, y + 2.4, 4), (35.6, 3.6, 7), "plastic_black", 0.2); a.chip((-5, y + 3.2, 4), 35, 6.6, 3.4); [a.box((-5 + (k - 6.5) * P, y + 2.4, 4 + s * 3.9), (0.6, 4.6, 0.3), "solder") for k in range(14) for s in (-1, 1)]
arduino("arduino_uno", 74, dip28); arduino("arduino_mega", 106, lambda a, y: a.chip((0, y, 4), 14, 14, 1.4, 22))
a = A("esp32"); a.box((0, 2.3 + 1.6, 0), (51.5, 1.6, 28.3), "plastic_black"); y = 4.7; a.quad((0, y + 0.03, 0), 51.5, 28.3, "T_pcb/esp32"); a.header([(x, z) for n, x, yy, z in pins("esp32")][:15], 2.0, 9.0); a.header([(x, z) for n, x, yy, z in pins("esp32")][15:], 2.0, 9.0)
a.box((15, y + 1.7, 0), (18, 3.0, 16), "steel_plain", 0.3); a.box((25, y + 0.4, 0), (6, 0.8, 18), "plastic_black"); a.tube([(23.2, y + 0.95, -7), (26.6, y + 0.95, -7), (26.6, y + 0.95, -4), (23.6, y + 0.95, -4), (23.6, y + 0.95, -1), (26.6, y + 0.95, -1), (26.6, y + 0.95, 2), (23.6, y + 0.95, 2), (23.6, y + 0.95, 7)], 0.35, "gold", 4)
a.box((-23.5, y + 1.4, 0), (6, 2.6, 7.6), "steel_plain", 0.4); a.chip((-9, y, 0), 6, 6, 0.9, 7); a.box((-2, y + 0.9, 5), (3.4, 1.6, 6), "silicon", 0.1)
for z, nm in ((-7.5, "dyn_press"), (7.5, "boot")): a.box((-21, y + 1, z), (3.6, 2, 4.4), "steel_plain", 0.2); a.node(nm if nm.startswith("dyn") else "body", (-21, y + 2, z)); a.cyl((-21, y + 2.2, z), 0.9, 0.6, "plastic_black", seg=12); a.node("body")
for nm, z in (("pwr", -4), ("led", 4)): a.node("dyn_ind_" + nm, (3.5, y + 0.4, z)); a.box((3.5, y + 0.4, z), (1.6, 0.7, 0.9), "indicator"); a.node("body")

# --- outputs --------------------------------------------------------------------
a, y = board("lcd1602", 80, 36); a.box((0, y + 3.6, 0), (71.5, 7.2, 25), "steel_dark", 0.4); a.box((0, y + 7.22, 0), (64.5, 0.1, 16), "plastic_black"); a.node("dyn_screen", (0, y + 7.4, 0)); a.quad((0, y + 7.4, 0), 62, 14, "screen"); a.node("body"); male(a, "lcd1602", y)
a, y = board("oled", 27, 28); a.box((0, y + 0.8, 1.5), (26.6, 1.5, 19), "glass_dark", 0.2); a.node("dyn_screen", (0, y + 1.7, 0.5)); a.quad((0, y + 1.65, 0.5), 22, 11, "screen"); a.node("body"); male(a, "oled", y)
a = A("servo"); a.box((0, 11.5, 0), (22.8, 23, 12.4), "plastic_blue", 0.4); a.box((0, 17, 0), (32.4, 2.4, 12.2), "plastic_blue", 0.3); a.cyl((5.4, 25, 0), 5.8, 4, "plastic_blue", seg=24); a.cyl((-1.5, 25, 0), 2.8, 4, "plastic_blue", seg=18); a.cyl((5.4, 28.4, 0), 2.3, 3, "plastic_white", seg=14)
a.node("dyn_horn", (5.4, 30, 0)); a.prism([(5.4 - 3.4, 3.2), (5.4 + 3.4, 3.2), (5.4 + 2.0, -16), (5.4 - 2.0, -16)], 29.4, 30.8, "plastic_white", bevel=0.2); a.cyl((5.4, 30.4, 0), 3.6, 2.6, "plastic_white", seg=18); [a.cyl((5.4, 30.85, -5 - k * 2.6), 0.5, 0.1, "plastic_black", seg=8) for k in range(4)]; a.node("body")
for (n, x, yy, z), m in zip(pins("servo"), ("ceramic_orange", "plastic_red", "plastic_yellow")): a.tube([(x * 0.6 - 9, 4, 5.8), (x - 5, 2.5, 10), (x, 2.2, 14)], 0.65, {"GND": "resistor_body", "VCC": "plastic_red", "SIG": "plastic_orange"}[n], 6, 5)
a.box((0, 2.2, 17), (7.8, 2.6, 7), "plastic_black", 0.3); a.header([(x, z) for n, x, yy, z in pins("servo")], 2.4, 4)
a = A("dc_motor"); a.cyl((0, 13, -2), 12, 30, "steel_plain", "z", 28, bevel=1.0); a.cyl((0, 13, 13.5), 9, 2.4, "plastic_white", "z", 24, bevel=0.4); a.cyl((0, 13, -18), 4.5, 3, "steel_plain", "z", 18, bevel=0.4); a.box((0, 2.2, -2), (30, 3, 24), "plastic_dark", 0.6); [a.box((s * 12.6, 6, -2), (2.2, 8, 20), "plastic_dark", 0.4) for s in (-1, 1)]
a.node("dyn_rotor", (0, 13, -22)); a.cyl((0, 13, -22), 1.1, 10, "chrome", "z", 12); a.lathe((0, 13, -25), [(7.5, -1.6), (7.5, -0.9), (6.6, 0), (7.5, 0.9), (7.5, 1.6)], "plastic_yellow", "z", 24); a.box((0, 17.2, -26.7), (1.4, 4.6, 0.3), "plastic_red"); a.node("body")
for n, x, yy, z in pins("dc_motor"): a.box((x, 8, 15.4), (2.6, 6, 0.5), "brass"); a.cyl((x, 8.6, 16), 1.6, 1.6, "plastic_red" if n == "+" else "plastic_black", "z", 12)
a = A("dc_fan")
for s in (-1, 1): a.box((s * 24, 25, 0), (2, 50, 15), "plastic_black", 0.4); a.box((0, 25 + s * 24, 0), (50, 2, 15), "plastic_black", 0.4); [a.prism([(s * 25, 25 + t * 25), (s * 25, 25 + t * 14), (s * 14, 25 + t * 25)], -7.5, 7.5, "plastic_black", "z") for t in (-1, 1)]
a.cyl((0, 25, -5), 9, 4, "plastic_black", "z", 24); [a.box((x, 25 + yy, -5.5), (w, h, 2.4), "plastic_black", 0.3) for x, yy, w, h in ((-16, 0, 16, 3), (16, 0, 16, 3), (0, 16, 3, 16), (0, -16, 3, 16))]
a.node("dyn_rotor", (0, 25, 2)); a.cyl((0, 25, 2), 9.4, 9, "plastic_dark", "z", 24, bevel=0.6); a.cyl((0, 25, 6.6), 6, 0.2, "plastic_light", "z", 20)
for k in range(7): t = 360 / 7 * k; r = math.radians(t); a.box((15.4 * math.cos(r), 25 + 15.4 * math.sin(r), 2), (13.5, 9.0, 1.0), "plastic_dark", 0.2, rot=("z", -t)) if False else a.prism([(9 * math.cos(r - .22), 25 + 9 * math.sin(r - .22)), (22 * math.cos(r - .34), 25 + 22 * math.sin(r - .34)), (22.4 * math.cos(r + .1), 25 + 22.4 * math.sin(r + .1)), (9 * math.cos(r + .3), 25 + 9 * math.sin(r + .3))], 1.0, 2.6, "plastic_dark", "z")
a.node("body"); a.box((0, 3.6, 27), (14, 6, 6), "plastic_black", 0.4); [a.tube([(x * 0.4, 5, 7), (x, 3, 14), (x, 3.4, 25)], 0.8, m, 6, 5) for (n, x, yy, z), m in zip(pins("dc_fan"), ("plastic_red", "plastic_black"))]; a.header([(x, z) for n, x, yy, z in pins("dc_fan")], 4.4, 3)
a = A("water_pump"); a.cyl((0, 17, 0), 12, 22, "plastic_white", seg=26, bevel=1.4); a.cyl((0, 30, 0), 10, 5, "plastic_white", seg=26, bevel=0.8); a.cyl((0, 3.4, 0), 11, 6.4, "plastic_grey", seg=26); a.cyl((13, 27, 0), 3.2, 16, "plastic_white", "x", 16); a.tube([(18, 27, 0), (30, 28, 0), (38, 38, -6), (34, 52, -18)], 3.6, "lens_clear", 10, 6); a.node("dyn_rotor", (0, 6, 0)); [a.box((0, 6, 0), (18, 5, 1.2), "plastic_blue", rot=("y", k * 60)) for k in range(3)]; a.node("body")
for (n, x, yy, z), m in zip(pins("water_pump"), ("plastic_red", "plastic_black")): a.tube([(x * 0.6, 24, 11), (x, 12, 15), (x, 5, 18)], 0.9, m, 6, 5); a.cyl((x, 4.5, 18), 1.6, 5, m, "y", 12)
a, y = board("relay_module", 27, 52); a.box((2, y + 8, -4), (15.4, 15, 19), "plastic_blue", 0.4); a.box((2, y + 15.55, -4), (10, 0.1, 13), "plastic_white"); a.box((0, y + 5, -21), (16, 10, 8), "plastic_blue", 0.4); [a.screw(x, y + 9.4, z, 1.9) for n, x, yy, z in pins("relay_module")[3:]]; a.header([(x, z) for n, x, yy, z in pins("relay_module")[:3]], y, 6.4); a.chip((-3, y, 13), 5, 6, 3, 2)
for nm, x in (("pwr", -9), ("on", 9)): a.node("dyn_ind_" + nm, (x, y + 0.5, 15)); a.box((x, y + 0.5, 15), (1.8, 0.9, 1.1), "indicator"); a.node("body")
a = A("lamp"); a.cyl((0, 4, 3), 24, 8, "plastic_black", seg=36, bevel=1.0); a.cyl((0, 12, 0), 8, 9, "brass", seg=24); [a.screw(x, 8, z, 3) for n, x, yy, z in pins("lamp")]; a.node("dyn_lens", (0, 28, 0)); a.lathe((0, 16, 0), [(6, 0), (6.4, 3), (11, 10), (12.4, 17), (11, 23), (7, 27.4), (0, 29)], "lens_clear", seg=24); a.node("dyn_filament", (0, 28, 0)); a.tube([(-3, 18, 0), (-5, 30, 0), (-3, 33, 0), (-1, 31, 0), (1, 33, 0), (3, 31, 0), (5, 30, 0), (3, 18, 0)], 0.35, "steel_plain", 6); a.node("body")

# --- sensors --------------------------------------------------------------------
def dht(name, w, h, d, m):
    a, y = board("dht22" if False else name, w, d, tex="dht22"); a.box((0, y + h / 2, -3), (w - 2.4, h, d * 0.72), m, 0.6)
    for r in range(4):
        for k in range(5): a.box((-(w - 6) / 2 + k * (w - 6) / 4, y + h + 0.03, -3 - d * 0.24 + r * d * 0.16), ((w - 6) / 6, 0.08, d * 0.10), "ferrite")
    male(a, name, y)
dht("dht22", 18, 7.6, 32, "plastic_white"); dht("dht11", 14, 5.6, 28, "epoxy_blue")
a, y = board("sensor_board", 14, 16); a.box((0, y + 1, -3.4), (4.4, 1.8, 4.4), "plastic_white", 0.2); a.cyl((0, y + 1.95, -3.4), 1.5, 0.2, "glass_dark", seg=16); a.smd(-4, y, 1.5, "c"); a.smd(4, y, 1.5, "r"); male(a, "humidity_sensor", y)
a = A("hcsr04"); a.box((0, 12, 3), (45, 20, 1.6), "plastic_blue", 0.2); a.quad((0, 12, 3.85), 45, 20, "T_pcb/hcsr04", "z")   # stands upright and looks along -z
for s in (-1, 1): a.lathe((s * 13, 12, 2.2), [(8, 0), (8, -12), (7.2, -12.2), (7.2, -11.2), (0, -11.2)], "alu", "z", 30); a.cyl((s * 13, 12, -9.2), 6.8, 0.5, "ferrite", "z", 26)
a.box((0, 18, 0.6), (9, 3.6, 3.4), "chrome", 1.2, 2); a.box((0, 3, 8), (10.6, 2.6, 2.6), "plastic_black", 0.2); [a.box((x, 3, 9.5), (0.64, 0.64, 12), "gold") for n, x, yy, z in pins("hcsr04")]
a, y = board("pir", 32, 24); a.box((0, y + 1.5, -1), (22, 3, 22), "dome", 0.4); a.lathe((0, y + 3, -1), [(11, 0), (11, 2)] + [(11 * math.cos(math.radians(t)), 2 + 11 * math.sin(math.radians(t))) for t in (15, 30, 45, 60, 75)] + [(0, 13)], "dome", seg=12); a.node("dyn_ind_on", (12.6, y + 0.5, -8)); a.box((12.6, y + 0.5, -8), (1.8, 0.9, 1.1), "indicator"); a.node("body"); [a.cyl((x, y + 1.4, 8), 2.2, 2.6, "plastic_orange", seg=12) for x in (-11, 11)]; male(a, "pir", y)
a, y = board("ir_obstacle", 14, 36)
for x, m in ((-3.4, "lens_clear"), (3.4, "silicon")): a.lathe((x, y + 3.4, -17), [(2.5, -5), (2.5, 2), (1.8, 3.8), (0, 4.4)], m, "z", 16) if False else a.sphere((x, y + 3, -20), 2.5, m, 16); a.cyl((x, y + 3, -17), 2.5, 6, m, "z", 16)
a.box((0, y + 2.4, -2), (6.5, 4.6, 6.5), "plastic_blue", 0.2); a.cyl((0, y + 4.8, -2), 1.7, 0.4, "brass", seg=12); a.chip((0, y, 6), 5, 4, 1.4, 4)
for nm, x in (("pwr", -4.5), ("on", 4.5)): a.node("dyn_ind_" + nm, (x, y + 0.5, 10.5)); a.box((x, y + 0.5, 10.5), (1.6, 0.8, 1.0), "indicator"); a.node("body")
male(a, "ir_obstacle", y)
a = A("soil_moisture"); a.prism([(-11.5, -49), (11.5, -49), (11.5, 40), (3, 49), (-3, 49), (-11.5, 40)], 2, 3.6, "plastic_black"); a.quad((0, 3.63, -20), 22.6, 57, "T_pcb/soil_moisture"); a.chip((0, 3.6, -34), 5, 4, 1.4, 4); a.box((0, 3.66, 18), (17, 0.05, 40), "plastic_dark"); a.header([(x, z) for n, x, yy, z in pins("soil_moisture")], 3.2, 6.4)
a, y = board("rain_sensor", 40, 66)
for k in range(9): a.box((0, y + 0.06, -28 + k * 5), (35, 0.08, 1.8), "solder"); a.box((-17 if k % 2 else 17, y + 0.06, -25.5 + k * 5 if k < 8 else 12), (1.8, 0.08, 5), "solder")
a.box((-10, y + 2.4, 22), (6.5, 4.6, 6.5), "plastic_blue", 0.2); a.chip((4, y, 22), 5, 4, 1.4, 4); a.node("dyn_ind_pwr", (13, y + .5, 22)); a.box((13, y + 0.5, 22), (1.8, 0.8, 1.0), "indicator"); a.node("body"); male(a, "rain_sensor", y)
a, y = board("gas_mq2", 22, 36); a.lathe((0, y, -5), [(9.4, 0), (9.4, 3), (8.6, 3.6), (8.6, 14), (7, 15.6), (0, 15.6)], "steel_plain", seg=28); a.cyl((0, y + 15.7, -5), 6.4, 0.2, "steel_dark", seg=24); a.box((-6, y + 2.4, 10), (6.5, 4.6, 6.5), "plastic_blue", 0.2); a.node("dyn_ind_pwr", (6, y + .5, 11)); a.box((6, y + 0.5, 11), (1.8, 0.8, 1.0), "indicator"); a.node("body"); male(a, "gas_mq2", y)
a, y = board("rfid_rc522", 40, 60); [a.tube([(-r, y + .05, -12 - r), (r, y + .05, -12 - r), (r, y + .05, -12 + r), (-r, y + .05, -12 + r), (-r, y + .05, -12 - r)], 0.35, "copper", 4) for r in (17, 15.6, 14.2)]; a.chip((0, y, 14), 6, 6, 1, 7); a.box((-11, y + 1.6, 14), (4.4, 3, 11), "chrome", 1.2, 2); a.node("dyn_ind_pwr", (11, y + .5, 18)); a.box((11, y + 0.5, 18), (1.8, 0.8, 1.0), "indicator"); a.node("body"); male(a, "rfid_rc522", y)

finish(ALL, "electroverse_components.blend")
