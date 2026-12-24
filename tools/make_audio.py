"""Synthesises every sound of the game (original material, no samples).
Run: python tools/make_audio.py  ->  assets/audio/*.wav"""
import numpy as np, wave, os
from scipy.signal import butter, sosfilt
SR = 44100; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/audio"); os.makedirs(OUT, exist_ok=True); rng = np.random.default_rng(5)
t = lambda d: np.arange(int(SR * d)) / SR
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], "bandpass", fs=SR, output="sos"), x)
def lp(x, f, o=2): return sosfilt(butter(o, f, "lowpass", fs=SR, output="sos"), x)
noise = lambda d: rng.standard_normal(int(SR * d))
def save(name, x, peak=0.8, loop=False):
    if loop:                                                  # crossfade the ends for a seamless loop
        n = int(SR * 0.25); f = np.linspace(0, 1, n); y = x[:-n].copy(); y[:n] = x[:n] * np.sqrt(f) + x[-n:] * np.sqrt(1 - f); x = y
    else: n = min(200, len(x)); x[-n:] *= np.linspace(1, 0, n)
    x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
def tick(d, f, dec, nz=0.6, hi=9000): T = t(d); return np.sin(2 * np.pi * f * T) * np.exp(-T * dec) + nz * bp(noise(d), f * 0.8, hi) * np.exp(-T * dec * 1.6)
def mix(*ps):
    n = max(int(o * SR) + len(x) for o, x, g in ps); y = np.zeros(n)
    for o, x, g in ps: i = int(o * SR); y[i:i + len(x)] += x * g
    return y
save("relay", mix((0, tick(.06, 2600, 110), 1), (.004, tick(.08, 900, 70, .4), .7)), .7); save("relay_off", mix((0, tick(.05, 1900, 120), .8), (.006, tick(.07, 700, 80, .4), .6)), .6)
save("contactor", mix((0, tick(.12, 180, 38, 1.2, 4000), 1), (.012, tick(.14, 95, 26, .8, 2000), 1), (.02, tick(.05, 1500, 90), .5)), .9); save("contactor_off", mix((0, tick(.1, 240, 45, 1.0, 4000), 1), (.02, tick(.12, 130, 30, .6, 1800), .7)), .8)
save("switch", mix((0, tick(.03, 2200, 180), .7), (.012, tick(.05, 1300, 120, .8), 1)), .6); save("button", mix((0, tick(.03, 1500, 170, .7), 1), (.05, tick(.03, 2100, 200, .6), .5)), .5); save("knob", tick(.025, 3000, 260, .5), .35); save("breaker", mix((0, tick(.09, 420, 60, 1.1, 6000), 1), (.01, tick(.06, 1700, 110), .8)), .8); save("estop", mix((0, tick(.1, 300, 50, 1.0, 5000), 1), (.03, tick(.05, 1200, 100), .6)), .8)
save("insert", mix((0, bp(noise(.09), 1500, 6000) * np.hanning(int(SR * .09)), .5), (.06, tick(.04, 1700, 150, .5), 1)), .5); save("place", mix((0, tick(.12, 210, 45, .7, 2500), 1)), .5); save("wire", mix((0, tick(.03, 2800, 200, .5), .8), (.05, tick(.04, 1900, 150, .4), .6)), .45); save("pickup", bp(noise(.16), 400, 2600) * np.hanning(int(SR * .16)), .3)
for k in range(4): save("key%d" % (k + 1), mix((0, tick(.03, 1700 + 260 * k, 190, 1.0, 8000), 1), (.045, tick(.025, 2300 + 200 * k, 240, .7), .35)), .35)
save("click", mix((0, tick(.015, 3200, 380, .8), 1), (.05, tick(.012, 2600, 420, .7), .5)), .3)
for k in range(4): T = t(.16); save("step%d" % (k + 1), lp(noise(.16), 420 + 60 * k) * np.exp(-T * 34) + .3 * bp(noise(.16), 900, 2400) * np.exp(-T * 60), .4)
def tones(fs, d, dec, gap): return mix(*[(i * gap, np.sin(2 * np.pi * f * t(d)) * np.exp(-t(d) * dec) * (1 - np.exp(-t(d) * 400)), 1) for i, f in enumerate(fs)])
save("success", tones([523.25, 659.25, 783.99, 1046.5], .55, 6, .10), .45); save("circuit_on", tones([659.25, 987.77], .35, 9, .08), .35); save("error", tones([311.1, 233.1], .3, 9, .13), .45); save("notify", tones([880, 1174.7], .25, 14, .07), .3); save("levelup", tones([392, 523.25, 659.25, 783.99, 1046.5, 1318.5], .7, 4.5, .11), .5)
T = t(.7); save("burn", bp(noise(.7), 1200, 7000) * np.exp(-T * 4) * (0.5 + 0.5 * (rng.random(len(T)) > .4)), .6); T = t(.35); save("pop", lp(noise(.35), 2500) * np.exp(-T * 30) + .6 * np.sin(2 * np.pi * 110 * T) * np.exp(-T * 18), .8)
T = t(.7); save("door_open", bp(noise(.7), 150, 900) * np.hanning(len(T)) * .5 + mix((0, tick(.06, 800, 90), 1), (.64, np.zeros(int(SR * .06)), 0))[:len(T)], .4); save("door_close", mix((.42, tick(.2, 120, 26, 1.2, 1200), 1), (0, bp(noise(.5), 150, 700) * np.hanning(int(SR * .5)), .35), (.45, tick(.05, 900, 100), .5)), .55)
T = t(.5); save("sizzle", bp(noise(.5), 2500, 9000) * np.exp(-T * 5), .4)
# loops
T = t(2.25); save("tone_1k", np.sign(np.sin(2 * np.pi * 1000 * T)) * .5 + .3 * np.sin(2 * np.pi * 2000 * T), .35)
T = t(4.25); save("pc_fan", lp(noise(4.25), 700) * .7 + .10 * np.sin(2 * np.pi * 118 * T) + .06 * np.sin(2 * np.pi * 236 * T), .35, True); save("psu_fan", lp(bp(noise(4.25), 180, 1600), 1300) + .12 * np.sin(2 * np.pi * 172 * T), .35, True)
save("motor_small", sum(np.sin(2 * np.pi * f * T + p) * g for f, g, p in ((100, .5, 0), (200, .4, 1), (400, .5, 2), (700, .25, .4), (1100, .12, 1.2))) + .35 * bp(noise(4.25), 600, 3000), .4, True)
save("motor3", sum(np.sin(2 * np.pi * f * T + p) * g for f, g, p in ((24, .3, 0), (48, .5, 1), (100, 1, 0), (200, .6, .7), (300, .35, 1.9), (600, .2, .2))) + .5 * bp(noise(4.25), 200, 1800), .6, True)
save("mains_hum", sum(np.sin(2 * np.pi * f * T) * g for f, g in ((100, 1), (200, .4), (300, .25), (500, .1))), .3, True)
T = t(8.25); save("ambience", lp(noise(8.25), 260) * (1 + .15 * np.sin(2 * np.pi * T / 4)) + .5 * bp(noise(8.25), 300, 900) * .3 + .05 * np.sin(2 * np.pi * 100 * T), .3, True); save("belt", bp(noise(4.25), 90, 600) * (1 + .3 * np.sin(2 * np.pi * 3 * t(4.25))), .3, True)
print(len(os.listdir(OUT)), "files")
