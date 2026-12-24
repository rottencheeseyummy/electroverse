"""Furniture, room equipment and hand-held objects. Origin on the floor centre; wall items on the wall plane, facing +z.
Run:  blender -b --python blender/props.py"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *
ALL = []; rnd = random.Random(7)
def A(name): a = Asset(name, "props"); ALL.append(a); return a
C, S = lambda t: math.cos(math.radians(t)), lambda t: math.sin(math.radians(t))


def sockets(a, x0, y, z, n, pitch=60):
    for k in range(n):
        x = x0 + k * pitch; a.box((x, y, z), (50, 50, 6), "plastic_white", 2); a.lathe((x, y, z + 3), [(19, 0), (19, 1), (17, 1), (16.5, -2.5), (0, -2.5)], "plastic_light", "z", 24)
        for s in (-1, 1): a.cyl((x + s * 9.5, y, z + 0.9), 2.6, 0.6, "ferrite", "z", 12)


def frame_legs(a, w, d, h, t=40, mat="powder_grey", foot=True):
    for sx in (-1, 1):
        for sz in (-1, 1): a.box((sx * (w / 2 - t / 2), h / 2, sz * (d / 2 - t / 2)), (t, h, t), mat, 2); foot and a.cyl((sx * (w / 2 - t / 2), 8, sz * (d / 2 - t / 2)), t * 0.55, 16, "rubber", seg=12)
    for sz in (-1, 1): a.box((0, h - t / 2, sz * (d / 2 - t / 2)), (w - 2 * t, t, t * 0.7), mat, 2)
    for sx in (-1, 1): a.box((sx * (w / 2 - t / 2), h - t / 2, 0), (t * 0.7, t, d - 2 * t), mat, 2); a.box((sx * (w / 2 - t / 2), 140, 0), (t * 0.7, t, d - 2 * t), mat, 2)


# --- benches and desks -----------------------------------------------------------
a = A("workbench"); W, D, H = 1800, 800, 760; frame_legs(a, W - 40, D - 60, H - 30, 45, "powder_navy"); a.box((0, H - 17, 0), (W, 30, D), "laminate", 3, 2); a.box((0, H - 17, D / 2 + 1), (W, 30, 4), "plastic_dark", 1); a.box((0, H + 0.2, 60), (1500, 3, 620), "esd_mat", 1)
a.box((0, 220, -D / 2 + 60), (W - 140, 22, 300), "powder_light", 2)
for sx in (-1, 1): a.box((sx * (W / 2 - 40), H + 340, -D / 2 + 30), (40, 700, 40), "powder_navy", 2); a.box((sx * (W / 2 - 40), H + 520, -D / 2 + 140), (30, 24, 260), "powder_navy", 2)
a.box((0, H + 540, -D / 2 + 150), (W - 20, 22, 280), "laminate", 2); a.box((0, H + 110, -D / 2 + 34), (W - 90, 100, 50), "alu", 3); sockets(a, -600, H + 110, -D / 2 + 62, 6); sockets(a, 300, H + 110, -D / 2 + 62, 5)
a.box((0, H + 516, -D / 2 + 210), (1300, 24, 70), "powder_light", 3); a.node("lamp", (0, H + 502, -D / 2 + 210)); a.box((0, H + 502.5, -D / 2 + 210), (1260, 4, 50), "lamp_emit"); a.node("body")
a.box((W / 2 - 240, H - 150, 60), (400, 220, 560), "powder_light", 3); [a.box((W / 2 - 240, H - 90 - k * 105, 343), (390, 98, 8), "powder_navy", 2) or a.box((W / 2 - 240, H - 80 - k * 105, 352), (150, 10, 14), "alu", 3) for k in range(2)]
a.col((0, H - 17, 0), (W, 34, D)); a.col((0, H / 2, -D / 2 + 60), (W, H, 100)); a.col((0, H + 540, -D / 2 + 150), (W, 24, 280)); a.col((W / 2 - 240, H - 150, 60), (400, 230, 560)); [a.col((sx * (W / 2 - 40), H / 2, 0), (50, H, D)) for sx in (-1, 1)]
a = A("student_desk"); frame_legs(a, 1300, 600, 735, 32); a.box((0, 745, 0), (1400, 24, 700), "wood", 3, 2); a.box((0, 520, -300), (1240, 300, 12), "powder_grey", 2); a.col((0, 380, 0), (1400, 760, 700))
a = A("computer_desk"); frame_legs(a, 1500, 720, 735, 40, "powder_dark"); a.box((0, 745, 0), (1600, 26, 800), "laminate", 3, 2); a.box((0, 520, -340), (1420, 300, 14), "powder_dark", 2); a.box((0, 900, -392), (1600, 320, 24), "fabric", 6, 2); a.box((0, 700, -300), (1200, 60, 90), "galvanized", 2); a.col((0, 380, 0), (1600, 760, 800)); a.col((0, 900, -392), (1600, 320, 24))
def chair(name, fab):
    a = A(name)
    for k in range(5): t = 72 * k + 18; a.tube([(0, 95, 0), (150 * C(t), 85, 150 * S(t)), (280 * C(t), 62, 280 * S(t))], 15, "plastic_black", 8); a.cyl((290 * C(t), 28, 290 * S(t)), 27, 40, "rubber", "x", 14, bevel=6)
    a.cyl((0, 200, 0), 27, 230, "chrome", seg=16); a.cyl((0, 380, 0), 19, 160, "chrome", seg=16); a.box((0, 445, 0), (260, 40, 240), "plastic_black", 8); a.box((0, 492, 10), (480, 70, 460), fab, 28, 3); a.tube([(0, 440, -110), (0, 440, -230), (0, 520, -262), (0, 760, -262)], 17, "plastic_black", 10, 5); a.box((0, 800, -232), (430, 480, 52), fab, 24, 3, rot=("x", -7))
    for s in (-1, 1): a.tube([(s * 200, 450, 0), (s * 268, 460, 0), (s * 272, 660, -10)], 12, "plastic_black", 8, 4); a.box((s * 272, 672, 10), (60, 26, 250), "plastic_black", 10, 2)
    a.col((0, 280, 0), (480, 540, 460)); a.col((0, 800, -240), (420, 480, 60))
chair("office_chair", "fabric"); chair("office_chair_dark", "fabric_dark")
a = A("lab_stool"); [a.tube([(80 * C(t), 600, 80 * S(t)), (190 * C(t), 20, 190 * S(t))], 12, "powder_dark", 8) for t in (45, 135, 225, 315)]; a.tube([(158 * C(t), 220, 158 * S(t)) for t in range(0, 361, 20)], 9, "chrome", 8); a.cyl((0, 625, 0), 175, 45, "plastic_black", seg=32, bevel=14); a.col((0, 320, 0), (300, 640, 300))
a = A("reception_desk"); a.box((0, 520, 0), (2600, 1040, 90), "wood", 4); a.box((0, 1080, -40), (2700, 40, 340), "laminate", 5, 2); a.box((0, 740, -420), (2600, 30, 760), "laminate", 4); [a.box((s * 1280, 520, -400), (40, 1040, 800), "wood", 3) for s in (-1, 1)]; a.box((0, 540, 47), (2300, 500, 10), "wall_accent", 2); a.box((0, 60, 48), (2600, 120, 6), "alu"); a.box((0, 260, 56), (2300, 10, 8), "lamp_emit"); a.col((0, 550, -20), (2700, 1100, 340)); a.col((0, 370, -420), (2600, 750, 760))
a = A("sofa"); a.box((0, 230, 0), (1800, 180, 800), "fabric", 30, 2); a.box((0, 560, -330), (1800, 520, 170), "fabric", 40, 3, rot=("x", -6)); [a.box((s * 880, 380, 20), (150, 420, 820), "fabric", 34, 3) for s in (-1, 1)]; [a.box((s * 400, 380, 60), (780, 150, 640), "fabric_dark", 34, 3) for s in (-1, 1)]; [a.cyl((sx * 780, 70, sz * 320), 18, 140, "chrome", seg=12) for sx in (-1, 1) for sz in (-1, 1)]; a.col((0, 260, 0), (1900, 520, 860)); a.col((0, 560, -330), (1800, 520, 170))
a = A("coffee_table"); a.box((0, 400, 0), (1000, 30, 550), "wood", 6, 2); [a.tube([(sx * 440, 390, sz * 220), (sx * 470, 0, sz * 245)], 14, "powder_dark", 10) for sx in (-1, 1) for sz in (-1, 1)]; a.box((-220, 420, 40), (210, 8, 297), "paper", 1, rot=("y", 12)); a.box((-190, 427, 20), (210, 6, 297), "wall_accent", 1, rot=("y", -8)); a.col((0, 210, 0), (1000, 420, 550))
a = A("lectern"); a.box((0, 20, 0), (620, 40, 480), "powder_dark", 6); a.box((0, 540, 0), (120, 1040, 200), "powder_dark", 8); a.box((0, 1090, 20), (640, 34, 480), "wood", 6, 2, rot=("x", 14)); a.box((0, 1000, 243), (640, 160, 16), "wall_accent", 3); a.col((0, 550, 0), (640, 1100, 480))

# --- computers -------------------------------------------------------------------
a = A("monitor"); a.box((0, 10, 0), (240, 14, 190), "plastic_black", 5, 2); a.box((0, 130, -40), (60, 240, 24), "plastic_dark", 6, 2); a.box((0, 295, -18), (560, 340, 22), "plastic_black", 6, 2); a.box((0, 295, -34), (380, 220, 26), "plastic_black", 10, 2); a.node("dyn_screen", (0, 299, -5.8)); a.quad((0, 299, -5.8), 540, 304, "screen", "z"); a.node("body"); a.node("dyn_ind_pwr", (255, 133, -6)); a.box((255, 133, -6), (8, 3, 2), "led_green"); a.node("body"); a.col((0, 260, -20), (560, 420, 60))
a = A("keyboard"); a.box((0, 9, 0), (440, 14, 135), "plastic_black", 4, 2, rot=("x", 3))
for r in range(6):
    x = -211; z = -52 + r * 20.5 + (3 if r else 0); ks = [18] * 21 if r else [18] * 20
    if r == 5: ks = [24, 24, 24, 118, 24, 24, 24, 24] + [18] * 6
    for i, k in enumerate(ks):
        if x + k > 212: break
        a.box((x + k / 2, 18.2 - (z * 0.045), z), (k - 2.2, 7, 16.6 if r else 13), "plastic_dark", 1.4, rot=("x", 3)); x += k + 0.9 + (6 if i in (14, 17) else 0)
a = A("mouse"); a.lathe((0, 2, 0), [(1, 0), (30, 0), (32, 6), (30, 18), (22, 28), (10, 33), (0, 34)], "plastic_black", seg=28); a.cyl((0, 33, -16), 6, 7, "plastic_grey", "x", 16); a.box((0, 33.6, -10), (0.8, 3, 26), "ferrite"); [setattr(v, "co", Vector((v.co.x, v.co.y * 1.75, v.co.z))) for v in a.nodes["body"]["bm"].verts]
a = A("pc_tower"); a.box((0, 215, 0), (190, 410, 430), "powder_dark", 6, 2); a.box((0, 215, 217), (186, 406, 12), "plastic_black", 5, 2); [a.box((0, 90 + k * 14, 224), (130, 6, 2), "ferrite") for k in range(12)]; a.box((0, 370, 224), (150, 18, 2), "plastic_dark", 1); a.cyl((0, 320, 224), 13, 4, "chrome", "z", 24, bevel=0.8); a.node("dyn_ind_pwr", (0, 320, 226.4)); a.lathe((0, 320, 226.2), [(6, 0), (8, 0), (8, 0.8), (6, 0.8)], "led_green", "z", 24); a.node("body"); [a.box((-30 + k * 20, 285, 224), (13, 6, 2), "steel_plain") for k in range(4)]; [a.cyl((sx * 75, 5, sz * 180), 14, 10, "rubber", seg=12) for sx in (-1, 1) for sz in (-1, 1)]; a.box((96, 230, 0), (3, 330, 330), "glass_dark", 1); a.col((0, 210, 0), (200, 420, 440))
a = A("wifi_router"); a.box((0, 16, 0), (220, 26, 140), "plastic_black", 8, 3); [a.tube([(x, 20, -62), (x, 60, -66), (x * 1.08, 190, -70)], 5.5, "plastic_black", 10) for x in (-90, -30, 30, 90)]; [a.box((0, 29.2, -40 + k * 10), (150, 0.6, 3), "plastic_dark") for k in range(6)]
for k in range(5): a.node("dyn_ind_%d" % k, (-40 + k * 20, 29.6, 52)); a.box((-40 + k * 20, 29.4, 52), (8, 1, 3), "led_green"); a.node("body")
a = A("broker_server"); a.box((0, 45, 0), (300, 88, 260), "powder_dark", 4, 2); a.box((0, 45, 131), (296, 84, 6), "plastic_black", 2); [a.box((-60 + k * 9, 45, 134.4), (4, 56, 1.5), "ferrite") for k in range(22)]; [a.box((-120, 62 - k * 17, 134.5), (34, 9, 2), "steel_dark", 1) for k in range(3)]; a.node("dyn_ind_pwr", (-94, 62, 135)); [a.box((-94, 62 - k * 17, 135), (5, 5, 1.5), "led_green") for k in range(3)]; a.node("body"); a.col((0, 45, 0), (300, 90, 266))
a = A("projector"); a.box((0, -190, 0), (320, 110, 250), "plastic_white", 14, 3); a.cyl((60, -190, 128), 40, 14, "plastic_dark", "z", 28, bevel=2); a.cyl((60, -190, 136), 30, 3, "glass_dark", "z", 28); a.cyl((0, -70, 0), 16, 140, "powder_light", seg=14); a.cyl((0, -5, 0), 60, 10, "powder_light", seg=24); [a.box((-70, -225 + k * 12, 126), (120, 4, 2), "ferrite") for k in range(6)]

# --- workshop equipment ------------------------------------------------------------
a = A("soldering_station"); a.box((-60, 50, 0), (110, 90, 140), "plastic_dark", 6, 2); a.box((-60, 62, 71), (86, 34, 2), "glass_dark", 1); a.node("dyn_screen", (-60, 62, 72.4)); a.quad((-60, 62, 72.3), 70, 26, "screen", "z"); a.node("body"); a.knob("temp", (-60, 26, 70), 12, 12); a.box((70, 8, 10), (110, 14, 130), "plastic_black", 4, 2); a.cyl((92, 22, 44), 26, 22, "steel_plain", seg=24); a.sphere((92, 28, 44), 23, "ceramic_orange", 16, 0.5)
a.lathe((52, 52, 0), [(14, -34), (17, -30), (17, 30), (19, 34)], "steel_plain", "y", 18); [a.tube([(52 + 17 * C(t + k * 60), 20 + k * 11, 17 * S(t + k * 60)) for t in range(0, 61, 20)], 1.4, "steel_plain", 6) for k in range(6)]
a.node("dyn_iron", (52, 60, 0)); a.lathe((52, 40, 0), [(0.4, -20), (2.0, -8), (2.6, 0), (2.6, 40), (6, 44), (8, 50), (11, 60), (10, 130), (8, 142), (4, 146)], "plastic_navy", "y", 18); a.lathe((52, 40, 0), [(0.5, -20.3), (2.2, -8), (2.8, 0), (2.8, 41)], "steel_plain", "y", 16); a.node("body"); a.tube([(52, 184, 0), (56, 230, -10), (20, 250, -70), (-30, 140, -95), (-60, 60, -72)], 3.5, "rubber", 8, 6)
a = A("solder_spool"); a.lathe((0, 20, 0), [(9, -18), (30, -18), (30, -15), (18, -15), (18, 15), (30, 15), (30, 18), (9, 18)], "plastic_blue", "y", 28); a.lathe((0, 20, 0), [(18, -15)] + [(25 + 0.8 * (k % 2), -14.5 + k * 1.45) for k in range(21)] + [(18, 15)], "solder", "y", 28)
a = A("toolbox"); a.prism([(-230, 0), (230, 0), (230, 170), (120, 210), (-120, 210), (-230, 170)], -105, 105, "powder_red", "z", 4); a.box((0, 172, 0), (464, 6, 214), "steel_dark", 1); a.tube([(-90, 205, 0), (-86, 250, 0), (86, 250, 0), (90, 205, 0)], 8, "plastic_black", 10, 5); [a.box((s * 120, 165, 108), (34, 46, 8), "chrome", 2) for s in (-1, 1)]; a.box((0, 90, 106), (150, 34, 2), "plastic_yellow", 1); a.col((0, 105, 0), (460, 210, 210))
a = A("control_cabinet"); W, H, D = 1300, 1000, 260; y0 = 820   # open panel on a stand, mounting plate at z = 0
for sx in (-1, 1): a.box((sx * (W / 2 - 25), y0 / 2, -80), (50, y0, 80), "powder_dark", 3); a.box((sx * (W / 2 - 25), 25, -40), (60, 50, 640), "powder_dark", 5); [a.cyl((sx * (W / 2 - 25), 10, z), 26, 20, "rubber", seg=14) for z in (-320, 240)]
a.box((0, 300, -80), (W - 60, 50, 50), "powder_dark", 3); a.box((0, y0 + H / 2, -90), (W, H, 8), "powder_grey", 1); a.box((0, y0 + H / 2, -4), (W - 60, H - 60, 6), "galvanized", 1)
for sx in (-1, 1): a.box((sx * (W / 2 - 4), y0 + H / 2, 20), (8, H, 230), "powder_grey", 1)
for sy in (0, 1): a.box((0, y0 + sy * H, 20), (W, 8, 230), "powder_grey", 1)
a.box((-W / 2 - 14, y0 + H / 2, 440), (16, H, 620), "powder_grey", 3); a.box((-W / 2 - 4, y0 + H / 2, 700), (12, 130, 30), "plastic_black", 3); a.quad((0, y0 + H + 0, 136), 1, 1, "powder_grey", "z")
for k in range(3): a.box((0, y0 + 170 + k * 330, 1), (W - 120, 35, 7), "galvanized", 1)
for z in (-440, -160, 170, 440): a.box((0, y0 + H / 2 - z, 16), (W - 112, 44, 34), "plastic_grey", 2); a.box((0, y0 + H / 2 - z, 34), (W - 112, 48, 3), "plastic_light", 1)   # must match PanelRouting
for sx in (-1, 1): a.box((sx * 616, y0 + H / 2, 16), (34, 924, 33.6), "plastic_grey", 2); a.box((sx * 616, y0 + H / 2, 34), (37, 928, 3.2), "plastic_light", 1)
a.col((0, y0 + H / 2, -50), (W, H, 90)); a.col((-W / 2 - 14, y0 + H / 2, 440), (18, H, 620)); a.col((0, 300, -60), (W, 700, 200)); [a.col((sx * (W / 2 - 25), 25, -40), (60, 50, 640)) for sx in (-1, 1)]
a = A("install_wall"); W, H = 1700, 1300; y0 = 700; a.box((0, y0 + H / 2, -14), (W, H, 22), "plywood", 2)
for sx in (-1, 1): a.box((sx * (W / 2 + 25), (y0 + H) / 2, -14), (50, y0 + H, 50), "alu", 3); a.box((sx * (W / 2 + 25), 25, 0), (60, 50, 700), "alu", 4)
a.box((0, y0 - 25, -14), (W, 50, 50), "alu", 3); a.box((0, y0 + H + 25, -14), (W + 100, 50, 50), "alu", 3); a.box((0, y0 + H + 25, 13), (460, 40, 3), "hazard"); a.col((0, y0 + H / 2, -20), (W + 100, H + 100, 50)); a.col((0, 350, -20), (W + 100, 700, 60)); [a.col((sx * (W / 2 + 25), 25, 0), (60, 50, 700)) for sx in (-1, 1)]
a = A("electrical_panel"); a.box((0, 1000, 0), (800, 1900, 400), "powder_grey", 5, 2); a.box((0, 40, 0), (790, 80, 390), "powder_dark", 3); a.box((0, 1000, 206), (760, 1850, 14), "powder_grey", 4, 2); [a.box((372, y, 214), (14, 90, 10), "steel_dark", 2) for y in (300, 1000, 1700)]; a.box((-330, 1040, 220), (30, 180, 20), "plastic_black", 5, 2); a.quad((0, 1500, 213.6), 170, 148, "T_faces/warning", "z")
for k, (x, m) in enumerate(((-120, "led_green"), (0, "indicator"), (120, "indicator"))): a.lathe((x, 1720, 213), [(17, 0), (17, 5), (13, 8), (0, 10)], m, "z", 22)
a.cyl((0, 1300, 214), 52, 6, "safety_yellow", "z", 32); a.cyl((0, 1300, 230), 34, 28, "plastic_red", "z", 28, bevel=3); a.box((0, 1300, 252), (18, 74, 22), "plastic_red", 4, 2); a.col((0, 1000, 0), (800, 2000, 430))
a = A("distribution_box"); a.box((0, 0, 60), (400, 560, 120), "plastic_white", 6, 2); a.box((0, 0, 124), (370, 530, 10), "plastic_light", 5, 2); [a.box((0, 130 - k * 150, 130), (310, 60, 4), "glass_dark", 1) for k in range(3)]; a.quad((0, -215, 129.6), 80, 70, "T_faces/warning", "z")
a = A("motor_big"); a.box((0, 20, 0), (420, 40, 560), "powder_dark", 5); y = 200; a.cyl((0, y, 20), 118, 270, "powder_navy", "z", 40, bevel=4)
for k in range(30): t = k * 12; a.box((132 * C(t), y + 132 * S(t), 20), (30, 5, 230), "powder_navy", rot=("z", -t))
for z in (-122, 162): a.cyl((0, y, z), 136, 22, "powder_navy", "z", 40, bevel=5)
a.lathe((0, y, 172), [(130, 0), (130, 60), (118, 76), (0, 76)], "powder_dark", "z", 40); [a.cyl((0, y, 249), r, 1.4, "ferrite", "z", 32) for r in (90,)]; a.box((0, y + 160, 30), (120, 70, 130), "powder_navy", 5, 2); a.box((0, y + 197, 30), (128, 8, 138), "powder_dark", 3)
for sx in (-1, 1): a.box((sx * 105, 62, 20), (60, 60, 240), "powder_navy", 5); [a.cyl((sx * 118, 46, z), 14, 14, "steel_plain", seg=6) for z in (-70, 110)]
a.node("dyn_rotor", (0, y, -170)); a.cyl((0, y, -170), 19, 96, "chrome", "z", 24); a.lathe((0, y, -190), [(78, -26), (78, -20), (70, -14), (70, 14), (78, 20), (78, 26)], "powder_red", "z", 36); [a.box((44 * C(t), y + 44 * S(t), -217), (30, 10, 3), "plastic_white", rot=("z", -t)) for t in (0,)]; [a.cyl((44 * C(t), y + 44 * S(t), -216.6), 13, 2, "ferrite", "z", 16) for t in (90, 180, 270)]; a.node("body"); a.col((0, 180, 0), (420, 380, 560))
a = A("conveyor"); a.box((0, 700, 0), (1800, 90, 340), "alu", 3); a.box((0, 752, 0), (1760, 8, 260), "rubber", 1); [a.cyl((s * 880, 716, 0), 38, 262, "rubber", "z", 24) for s in (-1, 1)]; [a.box((0, 790, s * 150), (1700, 10, 12), "steel_plain", 1) for s in (-1, 1)]; [a.tube([(x, 740, s * 172), (x, 790, s * 172), (x, 790, s * 154)], 5, "steel_plain", 8) for x in (-700, 0, 700) for s in (-1, 1)]; [a.box((sx * 760, 330, sz * 140), (45, 660, 45), "alu", 2) for sx in (-1, 1) for sz in (-1, 1)]; [a.box((0, 200, sz * 140), (1480, 40, 40), "alu", 2) for sz in (-1, 1)]; a.box((760, 640, 210), (180, 130, 110), "powder_navy", 5); a.col((0, 380, 0), (1840, 760, 360))
a.node("dyn_piece", (-700, 756, 0)); a.box((-700, 806, 0), (130, 100, 130), "ceramic_orange", 4); a.box((-700, 857, 0), (30, 2, 130), "plastic_light"); a.node("body")

# --- storage and wall items ----------------------------------------------------------
a = A("storage_rack"); W, D, H = 1800, 500, 2000
for sx in (-1, 1):
    for sz in (-1, 1): a.box((sx * (W / 2 - 20), H / 2, sz * (D / 2 - 20)), (40, H, 40), "powder_navy", 2)
bins = ("plastic_blue", "plastic_red", "plastic_yellow", "plastic_green", "plastic_grey")
for k in range(4):
    y = 180 + k * 560; a.box((0, y, 0), (W - 10, 30, D), "galvanized", 2)
    if k == 3: break
    x = -W / 2 + 130; m = bins[k]
    while x < W / 2 - 100:
        w = 190; a.prism([(-190, 15), (190, 15), (215, 90), (180, 200), (-190, 200)], x - w / 2 + 6, x + w / 2 - 6, m, "x", 3) if False else a.box((x, y + 105, 10), (w - 14, 170, 380), m, 6, 2); a.box((x, y + 110, 203), (w - 70, 50, 3), "paper"); a.box((x, y + 192, 30), (w - 34, 6, 320), "ferrite"); x += w + 5
[a.box((-560 + k * 540, 1960, 0), (440, 190, 400), "ceramic", 4) for k in range(3)]; a.col((0, H / 2, 0), (W, H + 60, D))
a = A("parts_drawers"); a.box((0, 450, 0), (900, 900, 420), "powder_navy", 4)
for r in range(6):
    for c in range(5): x, y = -352 + c * 176, 100 + r * 142; a.box((x, y, 212), (166, 130, 8), "plastic_light", 3); a.box((x, y + 12, 217), (110, 34, 2), "paper"); a.box((x, y - 34, 224), (60, 12, 18), "plastic_navy", 3)
a.col((0, 450, 0), (900, 900, 440))
a = A("whiteboard"); a.box((0, 0, 12), (2440, 1240, 18), "alu", 4); a.quad((0, 0, 21.6), 2380, 1180, "T_faces/whiteboard", "z"); a.box((0, -630, 50), (1200, 14, 80), "alu", 3); [a.cyl((-200 + k * 90, -612, 50), 9, 70, m, "x", 12) for k, m in enumerate(("plastic_blue", "plastic_red", "plastic_green"))]; a.box((240, -606, 50), (110, 32, 50), "fabric_dark", 4)
a = A("projection_screen"); a.box((0, 0, 30), (3000, 90, 90), "powder_light", 12, 2); a.node("dyn_screen", (0, -950, 40)); a.quad((0, -930, 40), 2800, 1575, "paper", "z"); a.node("body"); a.box((0, -930, 38.5), (2900, 1680, 1.5), "plastic_black"); a.box((0, -1775, 40), (2920, 26, 26), "powder_light", 6)
a = A("poster_frame"); a.box((0, 0, 8), (450, 624, 14), "plastic_black", 3); a.node("dyn_print", (0, 0, 15.4)); a.quad((0, 0, 15.4), 420, 594, "paper", "z"); a.node("body")
a = A("room_sign"); a.box((0, 0, 6), (420, 130, 10), "powder_navy", 3); a.box((-200, 0, 11.4), (12, 118, 1), "plastic_teal")
a = A("door_leaf"); a.box((525, 1040, 0), (1050, 2080, 44), "door", 3); a.box((525, 160, 0), (1040, 240, 47), "steel", 1); a.box((800, 1500, 0), (180, 700, 47), "door_frame", 2); a.box((800, 1500, 0), (150, 670, 49), "glass")
for s in (-1, 1): a.cyl((980, 1030, s * 27), 26, 8, "steel_plain", "z", 24, bevel=1); a.tube([(980, 1030, s * 28), (980, 1030, s * 62), (965, 1030, s * 66), (860, 1030, s * 66)], 9, "steel_plain", 12)
a.col((525, 1040, 0), (1050, 2080, 48))
a = A("entrance_door"); [a.box((s * 480, 1200, 0), (940, 2380, 40), "glass", 2) for s in (-1, 1)]; [a.box((s * 480, y, 0), (950, 90, 50), "powder_dark", 3) for s in (-1, 1) for y in (50, 2345)]; [a.box((s * 480 + t * 450, 1200, 0), (60, 2380, 50), "powder_dark", 3) for s in (-1, 1) for t in (-1, 1)]; [a.tube([(s * 90, 800, 26), (s * 90, 800, 60), (s * 90, 1500, 60), (s * 90, 1500, 26)], 12, "steel_plain", 12) for s in (-1, 1)]; a.col((0, 1200, 0), (1960, 2400, 60))
a = A("ceiling_light"); a.box((0, -20, 0), (1200, 40, 300), "powder_light", 3); a.node("lamp", (0, -41, 0)); a.box((0, -41.5, 0), (1160, 3, 262), "lamp_emit"); a.node("body")
a = A("workshop_light"); a.box((0, -330, 0), (1300, 60, 180), "powder_light", 10, 2); [a.tube([(s * 500, 0, 0), (s * 500, -300, 0)], 3, "steel_plain", 6) for s in (-1, 1)]; a.node("lamp", (0, -361, 0)); a.box((0, -361.5, 0), (1260, 3, 140), "lamp_emit"); a.node("body")
a = A("fire_extinguisher"); a.cyl((0, 260, 90), 75, 420, "powder_red", seg=28, bevel=24); a.cyl((0, 490, 90), 26, 50, "steel_dark", seg=16); a.box((0, 530, 110), (28, 26, 120), "plastic_black", 5); a.tube([(0, 500, 110), (60, 480, 150), (88, 300, 130), (86, 140, 120)], 11, "rubber", 10, 6); a.box((0, 280, 166), (90, 150, 2), "paper", 1); a.box((0, 300, 8), (60, 200, 14), "steel_dark", 2); a.col((0, 260, 90), (170, 540, 170))
a = A("wall_socket"); a.box((0, 0, 5), (150, 80, 10), "plastic_white", 3, 2); sockets(a, -36, 0, 9, 2, 72)
a = A("trash_bin"); a.lathe((0, 0, 0), [(120, 0), (150, 330), (158, 335), (158, 345), (146, 345), (118, 12), (0, 12)], "plastic_dark", seg=28); a.col((0, 170, 0), (290, 340, 290))
a = A("cable_tray"); [a.box((0, 0, s * 100), (4000, 50, 3), "galvanized") for s in (-1, 1)]; [a.box((-1900 + k * 200, -22, 0), (24, 4, 200), "galvanized") for k in range(20)]; [a.tube([(-2000, -14, z), (2000, -14, z)], 9, m, 8) for z, m in ((-50, "plastic_black"), (-28, "plastic_blue"), (0, "plastic_grey"), (24, "plastic_black"), (52, "plastic_orange"))]; [a.tube([(x, 0, s * 98), (x, 200, s * 98)], 4, "steel_plain", 6) for x in (-1500, 0, 1500) for s in (-1, 1)]
a = A("wall_clock"); a.cyl((0, 0, 14), 160, 28, "plastic_black", "z", 48, bevel=4); a.cyl((0, 0, 28.6), 148, 1, "paper", "z", 48); [a.box((128 * S(30 * k), 128 * C(30 * k), 29.4), (6, 24, 0.8), "plastic_black", rot=("z", 30 * k)) for k in range(12)]; a.node("dyn_hour", (0, 0, 31)); a.box((0, 38, 31), (9, 84, 1.4), "plastic_black"); a.node("dyn_minute", (0, 0, 33)); a.box((0, 54, 33), (6, 120, 1.4), "plastic_black"); a.node("body"); a.cyl((0, 0, 34), 8, 5, "plastic_red", "z", 16)
def leaf(a, x, y, z, yaw, L, w, droop, mat): # curved leaf made of a folded strip
    P = [(L * t, L * (0.75 * t - droop * t * t), w * math.sin(math.pi * min(1, t * 0.92 + 0.08)) ** 0.8) for t in [k / 7 for k in range(8)]]; bm = a.n["bm"]; o = a.n["o"]; rows = []
    for u, h, ww in P: rows.append([bm.verts.new(bl((x + u * C(yaw) - s * ww * S(yaw), y + h + abs(s) * ww * 0.25, z + u * S(yaw) + s * ww * C(yaw))) - o) for s in (-0.5, 0, 0.5)])
    fs = [bm.faces.new([p[k], p[k + 1], q[k + 1], q[k]]) for p, q in zip(rows, rows[1:]) for k in range(2)]; fs += [bm.faces.new([bm.verts.new(v.co - Vector((0, 0, 0.0006))) for v in reversed(f.verts)]) for f in list(fs)]; a._finish(fs, mat)
a = A("plant_big"); a.lathe((0, 0, 0), [(150, 0), (190, 380), (200, 384), (200, 420), (176, 420), (170, 370), (0, 370)], "plastic_white", seg=32); a.cyl((0, 372, 0), 168, 8, "soil", seg=28); [leaf(a, 0, 390, 0, k * 137.5, 420 + 260 * rnd.random(), 120, 0.15 + 0.5 * rnd.random(), "leaf" if k % 3 else "leaf_light") for k in range(26)]; [a.tube([(0, 380, 0), (20 * C(k * 120), 700, 20 * S(k * 120))], 7, "leaf", 6) for k in range(3)]; [leaf(a, 15 * C(k * 40), 640 + k * 8, 15 * S(k * 40), k * 137.5, 380, 110, 0.2 + .4 * rnd.random(), "leaf") for k in range(12)]; a.col((0, 210, 0), (400, 420, 400))

# --- hand-held objects that influence the sensors ---------------------------------------
a = A("plant_pot"); a.lathe((0, 0, 0), [(38, 0), (52, 78), (58, 78), (58, 94), (50, 94), (47, 76), (0, 76)], "terracotta", seg=30); a.node("dyn_soil", (0, 78, 0)); a.cyl((0, 78, 0), 48, 6, "soil", seg=26); a.node("body"); [leaf(a, 0, 80, 0, k * 137.5, 70 + 50 * rnd.random(), 26, 0.1 + 0.6 * rnd.random(), "leaf_light" if k % 2 else "leaf") for k in range(18)]
a = A("flashlight"); a.lathe((0, 17, 0), [(0, -75), (13, -75), (14, -70), (14, 20), (20, 40), (20, 58), (18, 60), (16, 56), (0, 50)], "plastic_black", "z", 24); a.node("dyn_lens", (0, 17, 56)); a.cyl((0, 17, 55), 16.5, 2, "lens_clear", "z", 24); a.node("body"); a.box((0, 32, -10), (7, 4, 14), "plastic_red", 1)
a = A("rfid_card"); a.box((0, 0.8, 0), (85.6, 1.0, 54), "plastic_white", 0.3); a.box((0, 1.34, -17), (85, 0.1, 12), "plastic_navy"); a.box((-26, 1.34, 8), (13, 0.1, 10), "gold"); a.box((14, 1.34, 10), (40, 0.1, 3), "plastic_grey")
a = A("magnet"); a.prism([(26 * C(t), 26 * S(t) + 0) for t in range(180, 361, 15)] + [(26, 26), (14, 26)] + [(14 * C(t), 14 * S(t)) for t in range(360, 179, -15)] + [(-14, 26), (-26, 26)], 0, 12, "plastic_red", "y", 0.6); [a.box((s * 20, 6, 33), (12, 12, 14), "steel_plain", 0.6) for s in (-1, 1)]
a = A("target_block"); a.box((0, 60, 0), (120, 120, 30), "wood", 3); a.box((0, 4, 0), (120, 8, 70), "wood", 2); a.cyl((0, 64, 15.4), 34, 0.8, "plastic_red", "z", 32); a.cyl((0, 64, 15.9), 22, 0.8, "plastic_white", "z", 32); a.cyl((0, 64, 16.4), 10, 0.8, "plastic_red", "z", 24)
a = A("watering_can"); a.lathe((0, 0, 0), [(60, 0), (64, 4), (56, 120), (50, 126), (46, 120), (54, 8), (0, 8)], "plastic_green", seg=30); a.tube([(56, 30, 0), (100, 60, 0), (150, 140, 0)], 9, "plastic_green", 12, 4); a.lathe((152, 142, 0), [(9, 0), (22, 14), (0, 16)], "plastic_green", "x", 18); a.tube([(-50, 112, 0), (-110, 130, 0), (-112, 60, 0), (-60, 24, 0)], 7, "plastic_green", 10, 6); a.cyl((0, 100, 0), 53, 1, "water", seg=28)
a = A("heat_gun"); a.lathe((0, 150, 0), [(0, -80), (30, -80), (34, -70), (34, 40), (22, 60), (18, 110), (16, 110), (16, 70), (0, 66)], "plastic_yellow", "z", 26); a.lathe((0, 150, 62), [(18.4, 0), (18.4, 52), (16.5, 52), (16.5, 0)], "steel_plain", "z", 22); a.box((0, 76, -30), (34, 130, 44), "plastic_black", 10, 3, rot=("x", 10)); a.box((0, 112, -4), (14, 30, 10), "plastic_red", 3)
for nm, m in (("red", "plastic_red"), ("black", "plastic_black"), ("blue", "plastic_blue")):   # meter probes: tip at the origin
    a = A("probe_" + nm); a.lathe((0, 0, 0), [(0.2, 0), (0.9, 3), (1.0, 16)], "gold", seg=10); a.lathe((0, 0, 0), [(2.2, 15), (3.0, 18), (3.2, 30), (6.5, 32), (6.5, 34), (4.2, 36), (4.8, 60), (4.4, 95), (2.4, 104), (1.9, 110)], m, seg=16)
finish(ALL, "electroverse_props.blend", 3.0)
