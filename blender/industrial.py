"""Industrial and installation components. Local +y points out of the mounting plate.
Run:  blender -b --python blender/industrial.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *
ALL = []
def A(name): a = Asset(name, "components"); ALL.append(a); return a


def terminals(a, cid, r=3.2, only=None):
    """Clamp screws at the real pin positions."""
    for n, x, y, z in pins(cid):
        if only and n not in only: continue
        a.box((x, y - 5, z), (r * 2.4, 9, r * 2.6), "plastic_dark", 0.4); a.screw(x, y - 0.6, z, r)


def modular(name, w, d, h, tex, tw, td, mat="plastic_light", step=0.62):
    """DIN rail housing: low terminal shoulders, raised centre with a printed front."""
    a = A(name); a.box((0, h * step / 2, 0), (w, h * step, d), mat, 1.2, 2); a.box((0, h / 2, 0), (w - 0.6, h, d * 0.56), mat, 1.0, 2)
    if tex: a.quad((0, h + 0.05, 0), tw, td, "T_faces/" + tex)
    a.box((0, 2, 0), (w + 2, 3, 35), "galvanized"); return a


def indicator(a, nm, x, y, z, w=4, d=4, round_=False):
    a.node("dyn_" + nm, (x, y, z)); (a.cyl((x, y, z), w / 2, 1.2, "indicator", seg=16) if round_ else a.box((x, y, z), (w, 1.0, d), "indicator", 0.2)); a.node("body")


# supplies
for name, w, d, h, n in (("supply_3ph", 110, 100, 56, 5), ("supply_1ph", 100, 95, 46, 3)):
    a = A(name); a.box((0, h / 2, 0), (w, h, d), "plastic_light", 3, 2); a.quad((0, h + 0.05, 0), w - 6, d - 6, "T_faces/" + name); terminals(a, name, 4.2); a.cyl((0, h + 1, -6), 19, 2, "safety_yellow", seg=32, bevel=0.4)
    a.node("dyn_lever", (0, h + 2, -6)); a.cyl((0, h + 5, -6), 14, 7, "plastic_red", seg=28, bevel=1); a.box((0, h + 13, -6), (8, 12, 30), "plastic_red", 2, 2); a.box((0, h + 19.2, -16), (2, 0.5, 8), "plastic_white"); a.node("body")
    indicator(a, "ind_on", w / 2 - 14, h + 0.8, -d / 2 + 14, 8, 8, True)
a = modular("psu24", 55, 125, 100, "psu24", 52, 68, "alu", 0.66); a.nodes["body"]; terminals(a, "psu24", 3.4); indicator(a, "ind_on", 20, 100.6, -26, 4, 4, True)
for k in range(8): a.box((-20 + k * 5.7, 66.3, 44), (2.6, 0.4, 14), "ferrite")
for name, w, xs in (("mcb1", 17.5, [0]), ("mcb3", 52.5, [-17.5, 0, 17.5])):
    a = A(name)
    for x in xs: a.box((x, 22, 0), (17.3, 44, 85), "plastic_light", 0.8); a.box((x, 33, 0), (17.3, 66, 45), "plastic_light", 0.8); a.box((x, 66.05, 6), (12, 0.2, 13), "plastic_black")
    a.quad((0, 66.1, -13), w - 2, 16, "T_faces/" + ("mcb" if w < 20 else "mcb3")); terminals(a, name, 3.2)
    a.node("dyn_lever", (0, 64, 6)); [a.box((x, 70, 6), (8, 12, 6), "plastic_navy", 0.8) for x in xs]; w > 20 and a.box((0, 75, 6), (43, 4, 5), "plastic_navy", 0.8); a.node("body")
a = modular("contactor", 70, 86, 86, "contactor", 66, 48, "plastic_dark", 0.72); a.quad((0, 86.1, 0), 66, 46, "T_faces/contactor"); terminals(a, "contactor", 3.6); a.node("dyn_press", (0, 86, -8)); a.box((0, 87, -8), (22, 3, 12), "plastic_black", 0.5); a.box((0, 88.6, -8), (3, 0.3, 9), "safety_yellow"); a.node("body")
a = modular("aux_block", 36, 48, 45, "aux_block", 32, 24, "plastic_dark", 0.8); terminals(a, "aux_block", 3)
a = modular("overload_relay", 48, 86, 80, None, 0, 0, "plastic_dark", 0.72); a.quad((0, 80.1, 0), 46, 46, "T_faces/overload"); terminals(a, "overload_relay", 3.1); a.knob("setting", (-12, 80, 4), 6, 2.5, "y", "plastic_white", "plastic_light"); a.node("dyn_press", (12, 80, 4)); a.cyl((12, 81.6, 4), 4, 3.4, "plastic_blue", seg=20, bevel=0.4); a.node("body"); a.box((12, 80.6, -14), (7, 1.4, 5), "plastic_red", 0.3); indicator(a, "ind_trip", -12, 80.6, -14, 6, 4)
def pilot(name, mat, body="powder_grey"):
    a = A(name); a.box((0, 6, 4), (32, 12, 40), body, 2, 2); terminals(a, name if name in COMP else {"pb_green": "pb_start", "pb_red": "pb_stop"}.get(name, name), 2.6); a.lathe((0, 12, -4), [(14.6, 0), (14.6, 3), (12.6, 5), (11.2, 5), (11.2, 1)], "chrome", seg=32); return a
for name, m in (("pb_green", "plastic_green"), ("pb_red", "plastic_red")): a = pilot(name, m); a.node("dyn_press", (0, 14, -4)); a.cyl((0, 16.5, -4), 10.6, 7, m, seg=30, bevel=1.0); a.node("body")
a = pilot("pilot_lamp", "lens"); a.node("dyn_lens", (0, 14, -4)); a.lathe((0, 13, -4), [(11, 0), (11, 5), (9.6, 8), (5, 10), (0, 10.6)], "lens", seg=28); a.node("body")
a = A("estop"); a.box((0, 8, 4), (44, 16, 54), "safety_yellow", 2.4, 2); a.cyl((0, 17, -6), 20.5, 2, "safety_yellow", seg=36, bevel=0.4); terminals(a, "estop", 2.6); a.cyl((0, 22, -6), 9, 10, "plastic_black", seg=24); a.node("dyn_press", (0, 26, -6)); a.lathe((0, 26, -6), [(9, 0), (19, 4), (20, 8), (18, 13), (11, 16.5), (0, 17.6)], "plastic_red", seg=36); [a.box((14 * math.sin(math.radians(t)), 42.3, -6 - 14 * math.cos(math.radians(t))), (6, 0.5, 1.6), "plastic_white", rot=("y", -t)) for t in (0, 120, 240)]; a.node("body")
a = A("selector"); a.box((0, 6, 4), (36, 12, 42), "powder_grey", 2, 2); terminals(a, "selector", 2.5); a.lathe((0, 12, -4), [(14.6, 0), (14.6, 3), (12.6, 5), (0, 5)], "chrome", seg=32); a.node("dyn_lever", (0, 17, -4)); a.cyl((0, 19, -4), 11, 5, "plastic_black", seg=26, bevel=0.6); a.box((0, 25, -4), (7, 9, 21), "plastic_black", 1.4, 2); a.box((0, 29.7, -10), (1.8, 0.4, 7), "plastic_white"); a.node("body")
a = A("relay24"); a.box((0, 10, 0), (28, 20, 78), "plastic_dark", 1.0); [a.box((0, 24, s * 32), (34, 40, 12), "plastic_dark", 0.8) for s in (-1, 1)]; a.box((0, 45, 0), (26, 50, 40), "lens_clear", 1.0); a.box((-2, 40, 4), (16, 28, 24), "copper", 1.0); a.box((9, 44, 0), (2, 36, 26), "steel_plain"); terminals(a, "relay24", 2.8); indicator(a, "ind_on", 9, 70.6, -14, 4, 4, True); a.quad((-3, 70.1, 4), 18, 26, "T_faces/relay24")
a = A("motor3"); a.box((0, 15, 0), (80, 30, 70), "powder_navy", 3, 2); a.box((0, 31, 0), (76, 2, 66), "plastic_dark", 0.8); a.quad((0, 32.05, 0), 74, 64, "T_faces/motor_box"); terminals(a, "motor3", 4); a.cyl((0, 14, 40), 9, 14, "plastic_black", "z", 18, bevel=0.8); a.tube([(0, 14, 44), (0, 14, 70), (0, 6, 100), (0, 4, 160)], 5.5, "rubber", 10, 5); a.node("dyn_rotor", (26, 33, -20)); a.cyl((26, 33, -20), 8, 1.4, "plastic_white", seg=24); a.box((26, 33.9, -23), (2.4, 0.6, 8), "plastic_red"); a.box((26, 33.9, -17), (2.4, 0.6, 8), "plastic_black"); a.node("body")
a = A("terminal_block"); a.box((0, 2, 0), (52, 3, 35), "galvanized")
for k in range(6): x = -17.5 + 7 * k; a.box((x, 16, 0), (6.5, 32, 50), "plastic_beige" if k < 5 else "plastic_green", 0.5); a.box((x, 33, 0), (6.5, 6, 22), "plastic_beige" if k < 5 else "plastic_green", 0.5); a.box((x, 36.1, 0), (5, 0.3, 8), "plastic_white")
terminals(a, "terminal_block", 2.4)
a = A("limit_switch"); a.box((0, 13, 10), (38, 26, 56), "powder_grey", 2.5, 2); a.box((0, 26.5, 10), (34, 2, 50), "plastic_dark", 0.6); [a.screw(sx * 13, 27.8, 10 + sz * 20, 2.4) for sx in (-1, 1) for sz in (-1, 1)]; a.cyl((0, 16, -22), 8, 12, "steel_plain", "z", 20, bevel=0.6); terminals(a, "limit_switch", 2.5); a.node("dyn_lever", (0, 16, -28)); a.box((0, 26, -30), (6, 34, 4), "steel_plain", 0.8); a.cyl((0, 42, -33), 7, 6, "plastic_black", "z", 22, bevel=0.6); a.node("body")
a = A("prox_sensor"); a.cyl((0, 12, -8), 9, 52, "brass", "z", 28); [a.cyl((0, 12, -26 + k * 2.0), 9.5, 0.9, "brass", "z", 28) for k in range(20)]; a.cyl((0, 12, -35), 8.4, 3, "plastic_orange", "z", 28, bevel=0.5); [a.cyl((0, 12, z), 13, 4, "steel_plain", "z", 6) for z in (-16, 2)]; a.box((0, 3, -7), (30, 6, 10), "steel_plain", 0.5); a.tube([(0, 12, 18), (0, 11, 24), (0, 8, 28)], 3, "plastic_black", 10, 4); terminals(a, "prox_sensor", 2.5); indicator(a, "ind_on", 0, 21.4, 14, 4, 3)
a = A("plc"); a.box((0, 28, 0), (130, 56, 100), "plastic_dark", 2, 2); a.box((0, 37, 0), (128, 74, 62), "plastic_dark", 2, 2); a.quad((0, 74.05, 0), 126, 60, "T_faces/plc_front"); terminals(a, "plc", 3.0)
for k in range(8): indicator(a, "in%d" % k, -16 + k * 8, 74.6, 5, 3.6, 3)
for k in range(6): indicator(a, "out%d" % k, -16 + k * 8, 74.6, 17, 3.6, 3)
indicator(a, "ind_run", -42, 74.6, 12, 4, 3); indicator(a, "ind_pwr", -42, 74.6, 19, 4, 3); a.node("dyn_lever", (-52, 75, -18)); a.box((-52, 76, -18), (5, 4, 8), "plastic_orange", 0.5); a.node("body"); a.box((50, 74.5, 14), (13, 1, 12), "steel_plain", 0.3); a.box((50, 75.02, 14), (10, 0.1, 8), "plastic_black")
# installation
a = A("wall_switch"); a.box((0, 5, 0), (82, 9, 82), "plastic_white", 2.5, 3); terminals(a, "wall_switch_2way", 2.4); a.node("dyn_lever", (0, 9.5, -4)); a.box((0, 10.5, -4), (56, 5, 52), "plastic_white", 1.2, 2); a.box((0, 13.1, 12), (12, 0.2, 1.6), "plastic_grey"); a.node("body")
a = A("lamp_230"); a.lathe((0, 0, -8), [(44, 0), (44, 6), (30, 14), (22, 16), (22, 30), (0, 30)], "plastic_white", seg=36); terminals(a, "lamp_230", 3); a.node("dyn_lens", (0, 60, -8)); a.lathe((0, 28, -8), [(12, 0), (13, 8), (25, 24), (29, 38), (26, 52), (16, 62), (0, 66)], "lens", seg=28); a.node("body")
finish(ALL, "electroverse_industrial.blend")
