"""Printed surfaces: PCB silkscreens, instrument front panels, labels.
Pin names and positions come from data/components/*.json, so the print always
matches the electrical model.   Run:  python tools/make_faces.py"""
import os, json, glob, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT_P, OUT_F = os.path.join(R, "assets/textures/pcb"), os.path.join(R, "assets/textures/faces")
os.makedirs(OUT_P, exist_ok=True); os.makedirs(OUT_F, exist_ok=True)
FB, FR = "C:/Windows/Fonts/arialbd.ttf", "C:/Windows/Fonts/arial.ttf"
for alt in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]:
    if not os.path.exists(FB): FB = FR = alt
COMP = {}
for f in glob.glob(os.path.join(R, "data/components/*.json")):
    for d in json.load(open(f, encoding="utf8")): COMP[d["id"]] = d


def pins(cid):
    d = COMP[cid]; out = [(p["n"], p["p"][0], p["p"][2]) for p in d.get("pins", [])]
    for r in d.get("pinrows", []):
        for k, n in enumerate(r["names"]): out.append((n, r["at"][0] + k * r["step"][0], r["at"][2] + k * r["step"][1]))
    return out


class Canvas:
    """Drawing surface in millimetres with the origin at the part centre."""
    def __init__(s, w, h, ppm, bg):
        s.w, s.h, s.k = w, h, ppm; s.im = Image.new("RGB", (round(w * ppm), round(h * ppm)), bg); s.d = ImageDraw.Draw(s.im)
    def P(s, x, y): return ((x + s.w / 2) * s.k, (y + s.h / 2) * s.k)
    def rect(s, x, y, w, h, fill=None, line=None, lw=0.15, r=0):
        a, b = s.P(x - w / 2, y - h / 2), s.P(x + w / 2, y + h / 2)
        s.d.rounded_rectangle([*a, *b], r * s.k, fill=fill, outline=line, width=max(1, round(lw * s.k)))
    def circ(s, x, y, r, fill=None, line=None, lw=0.15):
        s.d.ellipse([*s.P(x - r, y - r), *s.P(x + r, y + r)], fill=fill, outline=line, width=max(1, round(lw * s.k)))
    def line(s, pts, c, lw=0.2): s.d.line([s.P(*p) for p in pts], fill=c, width=max(1, round(lw * s.k)), joint="curve")
    def text(s, x, y, t, size, c, rot=0, bold=True, anchor="mm"):
        f = ImageFont.truetype(FB if bold else FR, max(6, round(size * s.k)))
        if rot == 0: s.d.text(s.P(x, y), t, font=f, fill=c, anchor=anchor); return
        b = f.getbbox(t); im = Image.new("L", (b[2] + 8, b[3] + 8)); ImageDraw.Draw(im).text((4, 4), t, font=f, fill=255); im = im.rotate(rot, expand=True)
        px, py = s.P(x, y); s.im.paste(c, (round(px - im.width / 2), round(py - im.height / 2)), im)
    def save(s, path): s.im.save(path)


WHITE = (232, 236, 232)
def shade(c, f): return tuple(max(0, min(255, int(v * f))) for v in c)


def pcb(nm, w, h, col, plist, title="", parts=(), labels=True, seed=1, ppm=24, holes=(), side=None, off=(0, 0)):
    c = Canvas(w, h, ppm, col); rnd = random.Random(seed); tr = shade(col, 1.22)
    plist = [(n, x - off[0], y - off[1]) for n, x, y in plist]
    for _ in range(int(w * h / 22)):                       # copper traces under the solder mask
        x, y = rnd.uniform(-w / 2, w / 2), rnd.uniform(-h / 2, h / 2); pts = [(x, y)]; a = rnd.choice([0, 1, 2, 3])
        for _ in range(rnd.randint(2, 4)):
            l = rnd.uniform(2, 11); dx, dy = [(1, 0), (0, 1), (.7, .7), (.7, -.7)][a]; s = rnd.choice([-1, 1]); x += dx * l * s; y += dy * l * s; pts.append((x, y)); a = (a + rnd.choice([1, 2])) % 4
        c.line(pts, tr, rnd.choice([0.2, 0.25, 0.4]))
        c.circ(x, y, 0.42, shade(col, 1.4)); c.circ(x, y, 0.17, shade(col, 0.4))
    for x, y, pw, ph, kind in parts:                       # pads and outlines below the 3D parts
        c.rect(x, y, pw + 1.0, ph + 1.0, None, WHITE, 0.16)
        if kind == "ic":
            for k in range(int(pw / 1.27)):
                for sy in (-1, 1): c.rect(x - pw / 2 + 0.8 + k * 1.27, y + sy * (ph / 2 + 0.9), 0.6, 1.4, (196, 200, 205))
        elif kind == "smd":
            for sx in (-1, 1): c.rect(x + sx * pw / 2, y, 0.8, ph, (196, 200, 205))
    for x, y, r in holes: c.circ(x, y, r + 0.9, (205, 190, 130)); c.circ(x, y, r, (25, 25, 25))
    for n, x, y in plist:
        c.circ(x, y, 0.95, (214, 180, 90)); c.circ(x, y, 0.45, (30, 28, 24))
    if labels:
        xs = [p[1] for p in plist]; vertical = plist and max(xs) - min(xs) < 1
        for n, x, y in plist:
            t = n[:-1] if n in ("GND2", "GND3") else n
            if vertical: c.text(x + (3.4 if x < 0 else -3.4), y, t, 1.5, WHITE)
            else:
                up = (y > 0) if side is None else side
                o = 2.6 if len(t) <= 2 else 3.7
                c.text(x, max(-h / 2 + 3, min(h / 2 - 3, y + (-o if up else o))), t, 1.25 if len(t) < 4 else 1.05, WHITE, 90 if len(t) > 2 else 0)
    if title: c.text(0, 0, title, min(2.6, w / max(6, len(title)) * 1.5), WHITE)
    c.rect(0, 0, w - 0.4, h - 0.4, None, shade(col, 0.8), 0.2)
    c.save(f"{OUT_P}/{nm}.png")


def breadboard():
    W, H, k = 165.1, 54.6, 24; c = Canvas(W, H, k, (238, 238, 232)); P = 2.54; g = (120, 124, 126)
    Z = {"a": -13.97, "b": -11.43, "c": -8.89, "d": -6.35, "e": -3.81, "f": 3.81, "g": 6.35, "h": 8.89, "i": 11.43, "j": 13.97}
    def hole(x, y): c.rect(x, y, 1.25, 1.25, (196, 197, 192), None, r=0.2); c.rect(x, y, 0.82, 0.82, (28, 28, 28), None, r=0.12)
    for col in range(1, 64):
        x = (col - 32) * P
        for z in Z.values(): hole(x, z)
        if col == 1 or col % 5 == 0:
            for y in (-16.3, 16.3): c.text(x, y, str(col), 1.7, g, 90)
    for r, z in Z.items():
        for x in (-80.9, 80.9): c.text(x, z, r, 1.9, g)
    c.rect(0, 0, W, 3.0, (214, 214, 208))
    for y in (-18.9, 18.9): c.line([(-W / 2, y), (W / 2, y)], (205, 205, 199), 0.3)
    for zp, zn in ((-21.59, -24.13), (21.59, 24.13)):
        for n in range(50):
            x = -P * 29 + P * (n + n // 5); hole(x, zp); hole(x, zn)
        inner = 1 if zp > 0 else -1
        c.line([(-76, zp - inner * 1.65), (76, zp - inner * 1.65)], (205, 52, 44), 0.45); c.line([(-76, zn + inner * 1.45), (76, zn + inner * 1.45)], (44, 84, 190), 0.45)
        for x in (-79, 79):
            c.text(x, zp, "+", 3.0, (205, 52, 44)); c.text(x, zn, "–", 3.0, (44, 84, 190))
    c.save(f"{OUT_P}/breadboard.png")


def face(nm, w, h, bg, ppm=8):
    c = Canvas(w, h, ppm, bg); c.nm = nm; return c
def done(c): c.save(f"{OUT_F}/{c.nm}.png")
def ticks(c, x, y, r, a0=-225, a1=45, n=10, col=(220, 225, 228), l=2.0, lw=0.3):
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n); c.line([(x + r * math.cos(a), y + r * math.sin(a)), (x + (r + l) * math.cos(a), y + (r + l) * math.sin(a))], col, lw)


def faces():
    L, DK, CY = (222, 227, 230), (38, 44, 52), (70, 190, 215)
    c = face("psu", 126, 150, DK, 10); c.rect(0, -38, 108, 52, (12, 16, 20), (90, 98, 106), 0.5, 2); c.text(0, -68, "ELECTRO  PS-3005", 5.2, L); c.text(-44, -58, "VOLTAGE", 2.8, CY); c.text(-44, -33.5, "CURRENT", 2.8, CY)
    c.text(-30, 4, "VOLTAGE", 3.2, L); c.text(30, 4, "CURRENT", 3.2, L); ticks(c, -30, 21, 11); ticks(c, 30, 21, 11); c.text(-39, 45.5, "OUTPUT", 3, L)
    c.rect(24, 56, 66, 28, None, (100, 108, 116), 0.4, 2)
    for x, t, k in ((6, "–", (90, 140, 230)), (25, "GND", (90, 200, 120)), (44, "+", (235, 80, 70))): c.text(x, 67, t, 4 if len(t) == 1 else 3, k)
    c.text(24, 45, "0-30 V   0-5 A   DC", 2.4, L); done(c)
    c = face("function_gen", 146, 66, DK, 10); c.rect(-32, -10, 70, 26, (10, 18, 16), (90, 98, 106), 0.5, 2); c.text(-32, -28, "FG-2100  FUNCTION GENERATOR", 3.4, L); c.text(20, -28, "FREQ", 2.8, L); c.text(52, -28, "AMPL", 2.8, L)
    ticks(c, 20, -12, 8.5, l=1.6); ticks(c, 52, -12, 8.5, l=1.6); c.text(-55, 25, "OUTPUT", 2.6, L); c.text(40, 25.5, "OUT 50Ω", 2.6, L); c.text(62, 25.5, "GND", 2.6, L); c.text(-20, 25, "SINE  /  SQUARE  /  TRIANGLE", 2.4, L); done(c)
    c = face("scope", 316, 146, (206, 210, 211), 6); c.rect(-62, -3, 176, 118, (24, 28, 34), (120, 126, 130), 0.8, 4); c.text(-62, -67, "ELECTRO  DSO-2102   100 MHz  DIGITAL OSCILLOSCOPE", 4.4, (40, 48, 58)); t = (40, 48, 58)
    for x, n, k in ((52, "CH1", (214, 170, 20)), (92, "CH2", (30, 140, 190))): c.rect(x, 2, 36, 70, None, k, 0.8, 3); c.text(x, -28, n, 5, k); c.text(x, -18, "VOLTS/DIV", 2.8, t); ticks(c, x, 0, 10, col=t); c.text(x, 18, "POSITION", 2.8, t)
    c.rect(134, 2, 34, 70, None, (110, 116, 122), 0.8, 3); c.text(134, -28, "HORIZ", 4.4, t); c.text(134, -18, "SEC/DIV", 2.8, t); ticks(c, 134, 0, 10, col=t); c.text(134, 18, "TRIGGER", 2.8, t); c.text(41, 69, "CH1", 3, t); c.text(75, 69, "CH2", 3, t); c.text(105, 69, "GND", 3, t); c.text(134, -52, "RUN / STOP", 3, t); done(c)
    c = face("dmm", 74, 150, (32, 35, 40), 12); c.rect(0, -52, 60, 30, (150, 165, 140), (15, 16, 18), 1.0, 2); c.text(0, -71.5, "ELECTRO  DM-6000", 3.6, (240, 196, 40)); names = ["OFF", "V⎓", "V~", "mA", "A", "Ω", "•)))", "⯈|"]; names = ["OFF", "V=", "V~", "mA", "A", "OHM", "CONT", "DIODE"]
    for k, n in enumerate(names):
        a = math.radians(-90 + (k - 3.5) * 36 - 0); c.text(26 * math.cos(a), 5 + 25 * math.sin(a), n, 3.2, (240, 196, 40) if n == "OFF" else L); c.line([(17 * math.cos(a), 5 + 17 * math.sin(a)), (19.6 * math.cos(a), 5 + 19.6 * math.sin(a))], L, 0.5)
    c.text(-9, 68, "COM", 3, L); c.text(9, 68, "VΩmA", 3, (235, 80, 70)); c.text(0, 48.5, "CAT III 600 V", 2.6, (240, 196, 40)); done(c)
    # industrial labels
    G = (214, 217, 216); T = (40, 44, 48)
    c = face("plc_front", 126, 60, (62, 68, 76), 14); c.text(4, -22, "ELECTRO  EL-1200", 5.4, L); c.text(4, -15, "24 V DC / RELAY   8 DI   6 DO", 3.0, L); c.text(-52, 12, "RUN", 2.6, L); c.text(-52, 19, "PWR", 2.6, L); c.text(-52, -25, "RUN", 2.4, L); c.text(-52, -10, "STOP", 2.4, L)
    for k in range(8): c.text(-16 + k * 8, 0.5, "I%d" % k, 2.6, L)
    for k in range(6): c.text(-16 + k * 8, 12, "Q%d" % k, 2.6, L)
    c.text(50, 3, "PROFINET", 2.2, L); done(c)
    def lab(nm, w, h, lines, cid=None, bg=G, sz=3.2, dy=5.2, ppm=12, oy=0):
        c = face(nm, w, h, bg, ppm)
        for k, t in enumerate(lines): c.text(0, oy + (k - (len(lines) - 1) / 2) * sz * 1.5, t, sz if k else sz * 1.15, T)
        if cid:
            for n, x, y in pins(cid): c.text(x, y + (dy if y < 0 else -dy), n, 2.6, T)
        done(c)
    lab("psu24", 52, 122, ["ELECTRO", "24 V  5 A", "IN 100-240 V~", "OUT 24 V DC"], "psu24", (188, 192, 194), oy=8); lab("contactor", 66, 84, ["LC-D09", "AC-3 4 kW", "Coil A1-A2"], "contactor", (66, 72, 80) if False else G, 3.0, oy=14)
    lab("overload", 46, 78, ["LRD-08", "CLASS 10"], "overload_relay", G, 2.8, oy=6); lab("relay24", 34, 72, ["RSB2", "24 V DC", "8 A"], "relay24", G, 3, oy=0); lab("aux_block", 34, 43, ["LADN11"], "aux_block", G, 2.6)
    lab("supply_3ph", 104, 94, ["MAINS SUPPLY", "400 V 3~ 50 Hz"], "supply_3ph", (233, 196, 30), 4.4, oy=-34); lab("supply_1ph", 94, 90, ["DISTRIBUTION", "230 V~ 50 Hz"], "supply_1ph", (228, 230, 230), 4.2, oy=-34)
    lab("motor_box", 74, 64, ["M 3~", "1.5 kW  400 V Y", "3.4 A  1430/min"], "motor3", G, 3.4, oy=-10); lab("mcb", 16, 40, ["C", "230/400 V~", "6 kA"], None, G, 2.0); lab("mcb3", 50, 40, ["C 3P", "400 V~  6 kA"], None, G, 2.8)
    c = face("warning", 60, 52, (246, 196, 20), 14); c.d.polygon([c.P(0, -21), c.P(24, 20), c.P(-24, 20)], outline=(15, 15, 15), width=26); c.d.polygon([c.P(2, -10), c.P(-6, 5), c.P(-0.5, 5), c.P(-3, 16), c.P(7, 0), c.P(1, 0), c.P(6, -10)], fill=(15, 15, 15)); done(c)
    # wall posters: reference charts that are useful at the bench
    c = face("poster_resistor", 420, 594, (246, 246, 242), 2.4); n = (28, 48, 78); c.rect(0, -265, 420, 64, n); c.text(0, -265, "RESISTOR COLOUR CODE", 24, (255, 255, 255))
    cols = [("black", 0, "#111"), ("brown", 1, "#7a3b10"), ("red", 2, "#c0221c"), ("orange", 3, "#e07818"), ("yellow", 4, "#e8c81c"), ("green", 5, "#2b8a3c"), ("blue", 6, "#2050b0"), ("violet", 7, "#7a3a9a"), ("grey", 8, "#808080"), ("white", 9, "#fafafa")]
    for k, (nm, d, h) in enumerate(cols): c.rect(-60, -196 + k * 42, 240, 36, h, (60, 60, 60), 0.6); c.text(-150 + 230 + 60, -196 + k * 42, f"{d}      x10^{d}", 17, n, bold=False); c.text(-60, -196 + k * 42, nm, 16, (20, 20, 20) if d in (4, 9, 3, 8) else (255, 255, 255))
    c.text(0, 238, "4 bands: digit · digit · multiplier · tolerance", 13, n, bold=False); c.text(0, 262, "gold 5 %   silver 10 %", 13, n, bold=False); done(c)
    c = face("poster_ohm", 420, 594, (246, 246, 242), 2.4); c.rect(0, -265, 420, 64, n); c.text(0, -265, "OHM'S LAW & POWER", 25, (255, 255, 255))
    for k, t in enumerate(["U = R · I", "I = U / R", "R = U / I", "P = U · I", "P = I² · R", "Series:  R = R1 + R2", "Parallel:  1/R = 1/R1 + 1/R2", "RC:  τ = R · C"]): c.text(0, -190 + k * 54, t, 27 if k < 5 else 21, n)
    c.text(0, 258, "LED resistor:  R = (U - Uf) / I", 17, (180, 40, 30)); done(c)
    c = face("poster_safety", 420, 594, (246, 196, 20), 2.4); c.rect(0, -265, 420, 64, (20, 20, 20)); c.text(0, -265, "5 SAFETY RULES", 28, (246, 196, 20))
    for k, t in enumerate(["1  Disconnect", "2  Secure against reconnection", "3  Verify absence of voltage", "4  Earth and short-circuit", "5  Cover adjacent live parts"]): c.rect(0, -170 + k * 78, 380, 62, (255, 250, 230), (20, 20, 20), 1.2, 6); c.text(-175, -170 + k * 78, t, 20, (20, 20, 20), anchor="lm")
    c.text(0, 240, "VIRTUAL TRAINING ENVIRONMENT", 15, (20, 20, 20)); c.text(0, 264, "Never work on real mains without qualification", 13, (20, 20, 20), bold=False); done(c)
    c = face("poster_pinout", 420, 594, (246, 246, 242), 2.4); c.rect(0, -265, 420, 64, n); c.text(0, -265, "ARDUINO UNO PINS", 26, (255, 255, 255))
    for k, t in enumerate(["D0 / D1   Serial RX / TX", "D3 5 6 9 10 11   PWM", "D13   on-board LED", "A0 - A5   10-bit analog in", "A4 / A5   I2C SDA / SCL", "5V   max. 500 mA from USB", "GPIO   max. 20 mA per pin", "Always share GND"]): c.text(-185, -196 + k * 52, t, 19, n, bold=False, anchor="lm")
    c.text(0, 252, "5 V logic - ESP32 uses 3.3 V", 18, (180, 40, 30)); done(c)
    c = face("whiteboard", 1800, 1000, (247, 249, 249), 0.9); b = (30, 60, 150); c.text(-760, -400, "Series circuit", 70, b, anchor="lm"); c.line([(-760, -250), (-560, -250)], b, 6); c.rect(-460, -250, 200, 60, None, b, 6); c.line([(-360, -250), (-160, -250), (-160, 100), (-760, 100), (-760, -250)], b, 6)
    c.text(-460, -330, "R1", 55, b); c.rect(-160, -60, 60, 180, None, b, 6); c.text(-70, -60, "R2", 55, b); c.line([(-820, -80), (-700, -80)], (200, 40, 40), 8); c.line([(-790, -40), (-730, -40)], (200, 40, 40), 14); c.text(-650, -60, "5 V", 55, (200, 40, 40))
    for k, t in enumerate(["I = U / (R1 + R2)", "U2 = U · R2 / (R1 + R2)", "P = U · I"]): c.text(60, -300 + k * 130, t, 62, (30, 120, 60), anchor="lm")
    c.text(-760, 320, "Always: current limit first, then output ON!", 62, (200, 40, 40), anchor="lm"); done(c)


if __name__ == "__main__":
    breadboard(); faces()
    BL, GR, RD, BK, PU = (18, 74, 128), (22, 92, 62), (150, 32, 30), (24, 26, 30), (70, 34, 110)
    U = [(-5, 4, 35.5, 9, "ic"), (-22, 3, 7, 7, "ic")]
    pcb("arduino_uno", 74, 53.4, (12, 108, 122), pins("arduino_uno"), "", U, seed=4, holes=[(-23, -23.5, 1.6), (29, -7.5, 1.6), (29, 20.5, 1.6), (-21.5, 24.5, 1.6)])
    pcb("arduino_mega", 106, 53.4, (12, 108, 122), pins("arduino_mega")[:41], "", [(0, 4, 14, 14, "ic"), (-34, 3, 7, 7, "ic")], seed=5)
    for nm in ("arduino_uno", "arduino_mega"):
        im = Image.open(f"{OUT_P}/{nm}.png"); d = ImageDraw.Draw(im); f = ImageFont.truetype(FB, 78); f2 = ImageFont.truetype(FB, 40)
        x0 = im.width * (0.60 if nm.endswith("uno") else 0.60); d.text((x0, im.height * 0.27), "UNO" if nm.endswith("uno") else "MEGA", font=f, fill=WHITE); d.text((x0, im.height * 0.27 - 46), "ELECTRO-DUINO", font=f2, fill=WHITE); im.save(f"{OUT_P}/{nm}.png")
    pcb("esp32", 51.5, 28.3, BK, pins("esp32"), "", [(-2, 0, 4, 4, "ic")], seed=6)
    M = [("lcd1602", 80, 36, GR, ""), ("oled", 27, 28, BL, ""), ("relay_module", 27, 52, BL, ""), ("dht22", 18, 32, BL, ""), ("sensor_board", 14, 16, RD, "", "humidity_sensor"), ("hcsr04", 45, 20, BL, ""), ("pir", 32, 24, GR, ""),
         ("ir_obstacle", 14, 36, BL, ""), ("rain_sensor", 40, 66, RD, ""), ("gas_mq2", 22, 36, BL, "MQ-2"), ("rfid_rc522", 40, 60, BL, "RFID-RC522"), ("buck_converter", 43, 21, BL, ""), ("boost_converter", 36, 17, BL, ""), ("usb_power", 22, 30, RD, ""), ("soil_moisture", 23, 98, BK, "")]
    for k, m in enumerate(M): pcb(m[0], m[1], m[2], m[3], pins(m[5] if len(m) > 5 else m[0]), m[4], seed=20 + k, ppm=26)
    print("faces:", len(os.listdir(OUT_F)), "pcb:", len(os.listdir(OUT_P)))
