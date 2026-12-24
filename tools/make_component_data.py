"""Writes data/components/*.json (positions in mm).
Run:  python tools/make_component_data.py data/components"""
import json, os, sys
OUT = sys.argv[1]
P = 2.54
def par(v, unit="", mn=None, mx=None, label="", choices=None, step=None):
    d = {"v": v, "label": label}
    if unit: d["unit"] = unit
    if mn is not None: d["min"] = mn
    if mx is not None: d["max"] = mx
    if choices: d["choices"] = choices
    if step: d["step"] = step
    return d
def fp(names, offs):
    return [{"n": n, "p": [round(o[0]*P, 2), 0, round(o[1]*P, 2)]} for n, o in zip(names, offs)]
def bb(id, name, cat, desc, ref, model, names, offs, size, params=None, level=1, **kw):
    d = dict(id=id, name=name, category=cat, desc=desc, ref=ref, model=model, level=level, mount="breadboard",
             pins=fp(names, offs), footprint=[list(o) for o in offs], size=size, params=params or {})
    d.update(kw); return d
def row(names, x, z, dx, dz=0, y=6.0):
    return {"names": names, "at": [x, y, z], "step": [dx, dz]}
def bench(id, name, cat, desc, ref, model, rows, size, params=None, level=1, **kw):
    d = dict(id=id, name=name, category=cat, desc=desc, ref=ref, model=model, level=level, mount="bench",
             pinrows=rows, size=size, params=params or {})
    d.update(kw); return d
def panel(id, name, desc, ref, model, rows, size, params=None, level=5, cat="Industrial", **kw):
    d = bench(id, name, cat, desc, ref, model, rows, size, params, level, **kw); d["mount"] = "panel"; return d
E12 = [10, 22, 47, 100, 150, 220, 330, 470, 680, 1000, 2200, 3300, 4700, 10000, 22000, 47000, 100000, 220000, 1000000]
mom = lambda n, l: {"name": n, "type": "momentary", "label": l}
tog = lambda n, l: {"name": n, "type": "toggle", "label": l}
knob = lambda n, l, mn=0, mx=1, st=0.01, u="": {"name": n, "type": "knob", "label": l, "min": mn, "max": mx, "step": st, "unit": u}
sel = lambda n, l, o: {"name": n, "type": "select", "label": l, "options": o}

basic = [
 dict(id="breadboard", name="Breadboard 830", category="Prototyping", desc="Solderless breadboard with 63 columns, two rows of five common holes and four supply rails.", ref="BB", model="breadboard", level=1, mount="bench", pins=[], size=[165.1, 8.5, 54.6], params={}, symbol="breadboard"),
 bb("resistor", "Resistor", "Basic", "Limits current. Ohm's law: V = I x R. The colour bands show the nominal value.", "R", "resistor", ["1","2"], [(0,0),(4,0)], [12.6, 3, 2.6],
    {"ohms": par(330, "Ω", 1, 10e6, "Resistance", E12), "tolerance": par(5, "%", 0, 20, "Tolerance", [0,1,5,10]), "power": par(0.25, "W", 0.125, 10, "Power rating", [0.25,0.5,1,2,5])}, symbol="resistor"),
 bb("rheostat", "Variable resistor", "Basic", "Two-terminal trimmer. Turn the screw to change its resistance.", "RV", "rheostat", ["1","2"], [(0,0),(2,0)], [7, 7, 7],
    {"ohms": par(1000, "Ω", 100, 1e6, "Maximum resistance", [1000,5000,10000,50000,100000]), "tolerance": par(0,"%",0,20,"Tolerance"), "power": par(0.25,"W",0.1,2,"Power rating")}, controls=[knob("pos","Position")], symbol="rheostat"),
 bb("potentiometer", "Potentiometer", "Basic", "Voltage divider with a sliding contact (W).", "RV", "potentiometer", ["1","W","3"], [(0,0),(2,0),(4,0)], [12, 14, 12],
    {"ohms": par(10000, "Ω", 100, 1e6, "Track resistance", [1000,5000,10000,50000,100000])}, controls=[knob("pos","Shaft position")], symbol="potentiometer"),
 bb("led", "LED 5 mm", "Basic", "Light emitting diode. The longer leg is the anode (A). Needs a series resistor.", "D", "led", ["A","K"], [(0,0),(1,0)], [5.8, 12, 5.8],
    {"color": par("red", "", None, None, "Colour", ["red","orange","yellow","green","blue","white"]), "imax": par(0.03, "A", 0.005, 0.1, "Maximum current")}, symbol="led"),
 bb("rgb_led", "RGB LED", "Basic", "Three LED dies in one package with a common pin (K).", "D", "rgb_led", ["R","K","G","B"], [(0,0),(1,0),(2,0),(3,0)], [5.8, 12, 5.8],
    {"type": par("Common cathode","",None,None,"Type",["Common cathode","Common anode"])}, level=2, symbol="box"),
 bb("diode", "Diode 1N4007", "Basic", "Conducts from anode (A) to cathode (K, ring).", "D", "diode", ["A","K"], [(0,0),(4,0)], [9, 3, 3],
    {"vf": par(0.7,"V",0.2,1.2,"Forward voltage at 10 mA"), "pmax": par(1.0,"W",0.1,5,"Power rating"), "vr": par(1000,"V",20,1000,"Reverse voltage"), "rs": par(0.05,"Ω",0.01,5,"Series resistance")}, level=2, symbol="diode"),
 bb("zener", "Zener diode", "Basic", "Holds a nearly constant reverse voltage. Needs a series resistor.", "DZ", "diode", ["A","K"], [(0,0),(3,0)], [6, 2.4, 2.4],
    {"vz": par(5.1,"V",2.4,33,"Zener voltage",[3.3,4.7,5.1,6.2,9.1,12]), "vf": par(0.7,"V",0.2,1.2,"Forward voltage"), "pmax": par(0.5,"W",0.1,5,"Power rating"), "rs": par(2,"Ω",0.1,20,"Dynamic resistance")}, level=2, symbol="zener", extra={"zener": True}),
 bb("capacitor_ceramic", "Ceramic capacitor", "Basic", "Small non-polarised capacitor for filtering and decoupling.", "C", "capacitor", ["+","-"], [(0,0),(2,0)], [6, 8, 3],
    {"uf": par(0.1,"µF",0.0001,10,"Capacitance",[0.001,0.01,0.1,1]), "vmax": par(50,"V",6,1000,"Voltage rating",[25,50,100]), "v_init": par(0,"V",-50,50,"Initial voltage")}, level=2, symbol="capacitor"),
 bb("capacitor_electrolytic", "Electrolytic capacitor", "Basic", "Polarised capacitor. The stripe marks the negative leg.", "C", "capacitor", ["+","-"], [(0,0),(1,0)], [8, 14, 8],
    {"uf": par(100,"µF",0.47,10000,"Capacitance",[1,10,47,100,220,470,1000,2200]), "vmax": par(25,"V",6.3,100,"Voltage rating",[6.3,10,16,25,50]), "v_init": par(0,"V",0,50,"Initial voltage")}, level=2, symbol="capacitor_pol", extra={"polar": True}),
 bb("inductor", "Inductor", "Basic", "Stores energy in a magnetic field and opposes current changes.", "L", "inductor", ["1","2"], [(0,0),(3,0)], [9, 9, 9],
    {"mh": par(10,"mH",0.01,1000,"Inductance",[0.1,1,10,100]), "dcr": par(0.8,"Ω",0.01,100,"DC resistance"), "isat": par(1,"A",0.05,20,"Saturation current")}, level=2, symbol="inductor"),
 bb("npn", "NPN transistor 2N2222", "Basic", "Bipolar transistor. A small base current controls the collector current.", "Q", "bjt", ["E","B","C"], [(0,0),(1,0),(2,0)], [5, 9, 4],
    {"beta": par(200,"",20,800,"Current gain"), "icmax": par(0.6,"A",0.1,5,"Maximum collector current"), "pmax": par(0.5,"W",0.1,5,"Power rating")}, level=2, symbol="npn", extra={"npn": True}),
 bb("pnp", "PNP transistor 2N2907", "Basic", "PNP transistor for high-side switching.", "Q", "bjt", ["E","B","C"], [(0,0),(1,0),(2,0)], [5, 9, 4],
    {"beta": par(180,"",20,800,"Current gain"), "icmax": par(0.6,"A",0.1,5,"Maximum collector current"), "pmax": par(0.4,"W",0.1,5,"Power rating")}, level=2, mesh="npn", symbol="pnp", extra={"npn": False}),
 bb("nmos", "MOSFET IRLZ44N", "Basic", "Logic-level N-channel MOSFET for switching motors and other heavy loads.", "Q", "mosfet", ["G","D","S"], [(0,0),(1,0),(2,0)], [10, 19, 4.6],
    {"vth": par(1.8,"V",0.5,5,"Threshold voltage"), "k": par(10,"A/V²",0.1,50,"Gain factor")}, level=2, symbol="nmos", extra={"nmos": True}),
 bb("push_button", "Push button", "Basic", "Tactile switch. Both legs of one side (A1-A2, B1-B2) are always connected.", "SW", "button", ["A1","B1","A2","B2"], [(0,0),(2,0),(0,3),(2,3)], [6.2, 6, 6.2], controls=[mom("press","Press")], symbol="button", extra={"optional_pins": True}),
 bb("toggle_switch", "Toggle switch", "Basic", "Single pole, double throw. The common contact C touches 1 or 2.", "SW", "toggle", ["1","C","2"], [(0,0),(1,0),(2,0)], [8.6, 11, 4.4], controls=[tog("on","Lever")], symbol="spdt", extra={"optional_pins": True}),
 bb("dip_switch", "DIP switch 4x", "Basic", "Four independent on/off switches in one package.", "SW", "dip_switch", ["1A","2A","3A","4A","1B","2B","3B","4B"], [(0,0),(1,0),(2,0),(3,0),(0,3),(1,3),(2,3),(3,3)], [11.5, 6, 9.8],
    controls=[tog("1","1"),tog("2","2"),tog("3","3"),tog("4","4")], level=2, symbol="box", extra={"optional_pins": True}),
 bb("fuse", "Fuse", "Basic", "Sacrificial protection: melts when the current is too high for too long.", "F", "fuse", ["1","2"], [(0,0),(8,0)], [22, 7, 7],
    {"amps": par(0.5,"A",0.05,20,"Rating",[0.1,0.25,0.5,1,2,5])}, symbol="fuse"),
 bb("buzzer", "Buzzer", "Output", "Active buzzers make a fixed tone from DC, passive ones need a signal such as tone().", "BZ", "buzzer", ["+","-"], [(0,0),(3,0)], [12, 9.5, 12],
    {"type": par("Active","",None,None,"Type",["Active","Passive"])}, level=2, symbol="buzzer"),
 bb("seven_segment", "Seven-segment display", "Output", "Seven LED bars plus decimal point. Every segment needs its own resistor.", "DS", "seven_segment",
    ["e","d","COM1","c","dp","g","f","COM2","a","b"], [(0,6),(1,6),(2,6),(3,6),(4,6),(0,0),(1,0),(2,0),(3,0),(4,0)], [12.6, 8, 19],
    {"type": par("Common cathode","",None,None,"Type",["Common cathode","Common anode"])}, level=3, symbol="box", extra={"optional_pins": True}),
 bb("ldr", "LDR photoresistor", "Sensors", "Resistance falls with light: about 15 kΩ at 10 lx and 700 Ω at 800 lx.", "RL", "ldr", ["1","2"], [(0,0),(1,0)], [5.2, 9, 4.4], level=3, symbol="ldr"),
 bb("lm35", "LM35 temperature sensor", "Sensors", "Analog output: 10 mV per °C. Supply 4 to 20 V.", "U", "analog_sensor", ["VCC","AO","GND"], [(0,0),(1,0),(2,0)], [5, 9, 4], level=3, mesh="npn", symbol="box", extra={"kind":"lm35","vmin":4,"vmax":20,"ma":0.1,"rout":10}),
 bb("hall_sensor", "Hall sensor A3144", "Sensors", "Switches to ground near a magnet. Open collector: needs a pull-up resistor.", "U", "digital_sensor", ["VCC","GND","OUT"], [(0,0),(1,0),(2,0)], [4, 7, 2], {"threshold": par(10,"mT",1,60,"Threshold")}, level=3, mesh="hall_sensor", symbol="box", extra={"kind":"hall","vmin":4.0,"vmax":24,"ma":4.4,"open_collector":True}),
]
power = [
 bench("bench_psu", "Bench power supply", "Power", "Adjustable laboratory supply 0-30 V, 0-5 A with current limiting.", "PS", "bench_psu", [row(["-","GND","+"], 25, 78, 19, y=22)], [130, 155, 215],
    {"vmax": par(30,"V",1,60,"Maximum voltage"), "imax": par(5,"A",0.1,20,"Maximum current")}, controls=[tog("output","Output"), knob("volts","Voltage",0,30,0.1,"V"), knob("limit","Current limit",0.01,5,0.01,"A")], symbol="supply", extra={"optional_pins":True}),
 bench("battery", "9 V battery", "Power", "Alkaline 9 V block, about 500 mAh.", "BT", "battery", [row(["+","-"], -6.3, -24, 12.6, y=18)], [26.5, 17.5, 48.5],
    {"volts": par(9,"V",1,24,"Nominal voltage"), "rint": par(1.6,"Ω",0.05,20,"Internal resistance"), "mah": par(500,"mAh",10,10000,"Capacity")}, symbol="battery"),
 bench("battery_holder", "Battery holder 4x AA", "Power", "Four AA cells in series: 6 V, with a switch.", "BT", "battery", [row(["+","-"], 27, -31, 6, y=10)], [65, 18, 62],
    {"volts": par(6,"V",1,24,"Nominal voltage"), "rint": par(0.6,"Ω",0.05,20,"Internal resistance"), "mah": par(2500,"mAh",10,10000,"Capacity")}, controls=[tog("power","Switch")], symbol="battery"),
 bench("usb_power", "USB power source", "Power", "5 V breakout fed by a USB charger, 1 A maximum.", "PS", "usb_power", [row(["5V","GND"], -3, 12, 6, y=5)], [22, 8, 30], {"imax": par(1.0,"A",0.1,3,"Current limit")}, symbol="supply"),
 bench("ground", "Ground terminal", "Power", "Earth / ground reference post of the workbench.", "GND", "ground", [row(["GND"], 0, 0, 1, y=16)], [20, 18, 20], symbol="ground"),
 bb("regulator_7805", "Voltage regulator 78xx", "Power", "Linear regulator. The input must be about 2 V above the output.", "VR", "regulator", ["IN","GND","OUT"], [(0,0),(1,0),(2,0)], [10, 19, 4.6],
    {"volts": par(5,"V",1.8,24,"Output voltage",[3.3,5,9,12]), "dropout": par(2,"V",0.2,3,"Dropout voltage"), "imax": par(1,"A",0.1,3,"Current limit"), "rth": par(55,"K/W",2,80,"Thermal resistance",[55,20,8]), "vin_max": par(35,"V",10,60,"Maximum input")}, level=2, mesh="nmos", symbol="box"),
 bench("buck_converter", "Buck converter", "Power", "Step-down switching converter (LM2596), about 90 % efficient.", "DC", "converter", [row(["IN+","IN-"], -20, -8, 0, 16, y=3), row(["OUT+","OUT-"], 20, -8, 0, 16, y=3)], [43, 14, 21],
    {"volts": par(5,"V",1.2,30,"Output voltage"), "imax": par(2,"A",0.1,5,"Current limit")}, level=2, controls=[knob("volts","Output voltage",1.2,30,0.05,"V")], symbol="box", extra={"boost": False}),
 bench("boost_converter", "Boost converter", "Power", "Step-up switching converter (MT3608).", "DC", "converter", [row(["IN+","IN-"], -17, -6, 0, 12, y=3), row(["OUT+","OUT-"], 17, -6, 0, 12, y=3)], [36, 14, 17],
    {"volts": par(12,"V",3,28,"Output voltage"), "imax": par(1,"A",0.1,3,"Current limit")}, level=2, controls=[knob("volts","Output voltage",3,28,0.05,"V")], symbol="box", extra={"boost": True}),
 bench("dcdc_isolated", "Isolated DC-DC converter", "Power", "Galvanically isolated module, 9-36 V input.", "DC", "isolated_dcdc", [row(["IN+","IN-"], -12, -5, 0, 10, y=3), row(["OUT+","OUT-"], 12, -5, 0, 10, y=3)], [32, 12, 20],
    {"volts": par(5,"V",3.3,24,"Output voltage",[3.3,5,12,24]), "imax": par(1,"A",0.1,3,"Current limit"), "vin_min": par(9,"V",4,20,"Minimum input"), "vin_max": par(36,"V",10,75,"Maximum input")}, level=2, symbol="box"),
 bench("function_generator", "Function generator", "Instruments", "Sine, square and triangle signals, 50 Ω output.", "FG", "function_generator", [row(["OUT","GND"], 40, 78, 22, y=22)], [150, 70, 160],
    {"wave": par("sine","",None,None,"Waveform",["sine","square","triangle"]), "freq": par(1000,"Hz",0.1,100000,"Frequency"), "vpp": par(4,"Vpp",0.01,20,"Amplitude"), "offset": par(0,"V",-10,10,"Offset")}, level=2,
    controls=[tog("output","Output"), sel("wave","Waveform",["sine","square","triangle"]), knob("freq","Frequency",1,20000,1,"Hz"), knob("vpp","Amplitude",0.1,20,0.1,"Vpp"), knob("offset","Offset",-10,10,0.1,"V")], symbol="supply_ac"),
 bench("multimeter", "Digital multimeter", "Instruments", "6000-count meter. Touch the red and black probes to two terminals.", "DMM", "multimeter", [row(["COM","RED"], -9, 62, 18, y=30)], [82, 38, 165],
    controls=[sel("mode","Function",["OFF","V DC","V AC","mA DC","A DC","OHM","CONT","DIODE"]), mom("fuse","Replace fuse")], symbol="meter", extra={"optional_pins": True}),
 bench("oscilloscope", "Oscilloscope", "Instruments", "Two-channel digital oscilloscope, 1 MΩ inputs.", "OSC", "oscilloscope", [row(["CH1","CH2","GND"], 25, 66, 32, y=20)], [320, 150, 130], level=2,
    controls=[tog("run","Run / stop"), sel("tdiv","Time / div",["20 µs","50 µs","100 µs","200 µs","500 µs","1 ms","2 ms","5 ms","10 ms","20 ms","50 ms","100 ms","200 ms","500 ms","1 s"]), sel("v1","CH1 volt / div",["20 mV","50 mV","100 mV","200 mV","500 mV","1 V","2 V","5 V","10 V"]), sel("v2","CH2 volt / div",["20 mV","50 mV","100 mV","200 mV","500 mV","1 V","2 V","5 V","10 V"]), knob("pos1","CH1 position",-4,4,0.25,"div"), knob("pos2","CH2 position",-4,4,0.25,"div"), knob("trig","Trigger level",-10,10,0.05,"V"), sel("tch","Trigger source",["CH1","CH2"])], symbol="meter", extra={"optional_pins": True}),
 bench("ideal_vsource", "Ideal voltage source", "Theory", "Textbook source without internal resistance, for calculations in the Circuit Designer.", "V", "ideal_source", [row(["+","-"], 0, -8, 0, 16, y=4)], [16, 10, 24], {"volts": par(5,"V",-1000,1000,"Voltage")}, symbol="vsource"),
 bench("ideal_isource", "Ideal current source", "Theory", "Textbook current source, for calculations in the Circuit Designer.", "I", "ideal_source", [row(["+","-"], 0, -8, 0, 16, y=4)], [16, 10, 24], {"amps": par(0.01,"A",-10,10,"Current")}, mesh="ideal_vsource", symbol="isource", extra={"current": True}),
]
uno_d1 = ["SCL","SDA","AREF","GND3","13","12","11","10","9","8"]
uno_d2 = ["7","6","5","4","3","2","1","0"]
esp_l = ["EN","IO36","IO39","IO34","IO35","IO32","IO33","IO25","IO26","IO27","IO14","IO12","IO13","GND2","VIN"]
esp_r = ["IO23","IO22","IO1","IO3","IO21","IO19","IO18","IO5","IO17","IO16","IO4","IO2","IO15","GND","3V3"]
mcu = [
 bench("arduino_uno", "Arduino Uno R3", "Microcontrollers", "ATmega328P, 5 V logic, 14 digital pins (6 PWM), 6 analog inputs, 2 kB RAM.", "U", "mcu",
    [row(uno_d1, -15.7, -24.1, P, y=10), row(uno_d2, 11.2, -24.1, P, y=10), row(["IOREF","RESET","3V3","5V","GND","GND2","VIN"], -4.0, 24.1, P, y=10), row(["A0","A1","A2","A3","A4","A5"], 16.3, 24.1, P, y=10)], [74, 12, 53.4],
    {"usb": par(True,"",None,None,"USB cable connected",[True,False])}, level=3, controls=[mom("reset","Reset")], symbol="mcu", extra={"board":"uno","common":{"GND2":"GND","GND3":"GND","SDA":"A4","SCL":"A5"},"optional_pins":True}),
 bench("arduino_mega", "Arduino Mega 2560", "Microcontrollers", "ATmega2560, 5 V logic, 54 digital pins, 16 analog inputs, 8 kB RAM.", "U", "mcu",
    [row(["SCL","SDA","AREF","GND3","13","12","11","10","9","8"], -32, -24.1, P, y=10), row(uno_d2, -5, -24.1, P, y=10), row(["14","15","16","17","18","19","20","21"], 18, -24.1, P, y=10),
     row(["IOREF","RESET","3V3","5V","GND","GND2","VIN"], -20, 24.1, P, y=10), row(["A%d"%i for i in range(8)], 0.5, 24.1, P, y=10), row(["A%d"%i for i in range(8,16)], 23, 24.1, P, y=10),
     row([str(i) for i in range(22,54,2)], 43.5, -20, 0, P, y=10), row([str(i) for i in range(23,54,2)], 46.04, -20, 0, P, y=10)], [106, 12, 53.4],
    {"usb": par(True,"",None,None,"USB cable connected",[True,False])}, level=3, controls=[mom("reset","Reset")], symbol="mcu", extra={"board":"mega","common":{"GND2":"GND","GND3":"GND","SDA":"20","SCL":"21"},"optional_pins":True}),
 bench("esp32", "ESP32 DevKit V1", "Microcontrollers", "Dual-core 3.3 V microcontroller with Wi-Fi. GPIO 34-39 are inputs only.", "U", "mcu",
    [row(esp_l, -17.8, -12.7, P, y=9), row(esp_r, -17.8, 12.7, P, y=9)], [51.5, 11, 28.3],
    {"usb": par(True,"",None,None,"USB cable connected",[True,False])}, level=3, controls=[mom("reset","EN / Reset")], symbol="mcu", extra={"board":"esp32","common":{"GND2":"GND"},"optional_pins":True}),
 bench("lcd1602", "LCD 16x2 (I2C)", "Output", "Character display with PCF8574 backpack.", "LCD", "text_display", [row(["GND","VCC","SDA","SCL"], -40, -15, 0, P, y=5)], [80, 14, 36], {"address": par(0x27,"",None,None,"I2C address",[0x27,0x3F])}, level=3, symbol="box", extra={"kind":"lcd","bus":"i2c","rows":2,"cols":16,"vmin":4.4,"vmax":5.5,"ma":25}),
 bench("oled", "OLED 128x64 (I2C)", "Output", "SSD1306 graphic display, 8 text lines of 21 characters.", "OLED", "text_display", [row(["GND","VCC","SCL","SDA"], -3.8, -12, P, y=4)], [27, 5, 28], {"address": par(0x3C,"",None,None,"I2C address",[0x3C,0x3D])}, level=3, symbol="box", extra={"kind":"oled","bus":"i2c","rows":8,"cols":21,"vmin":2.9,"vmax":5.5,"ma":12,"oled":True}),
 bench("servo", "Servo SG90", "Output", "Position servo 0-180°, controlled by a 50 Hz pulse of 0.5-2.4 ms.", "SV", "servo", [row(["GND","VCC","SIG"], -P, 18, P, y=4)], [23, 30, 12.5], level=3, symbol="box", extra={"kind":"servo","vmin":4.0,"vmax":6.5,"ma":10}),
 bench("dc_motor", "DC motor", "Output", "Permanent magnet motor 6 V. Never drive it directly from a GPIO pin.", "M", "dc_motor", [row(["+","-"], -6, 16, 12, y=9)], [25, 21, 38],
    {"vnom": par(6,"V",1,48,"Nominal voltage"), "ra": par(4,"Ω",0.1,100,"Winding resistance"), "ke": par(0.019,"Vs/rad",0.001,1,"Motor constant"), "load": par(0.1,"",0,2,"Load factor"), "torque": par(0.012,"Nm",0.001,1,"Rated torque")}, level=2, controls=[tog("jam","Block shaft")], symbol="motor"),
 bench("dc_fan", "DC fan", "Output", "Brushed 12 V cooling fan. The load rises with the square of speed.", "M", "dc_motor", [row(["+","-"], -4, 28, 8, y=4)], [50, 50, 15],
    {"vnom": par(12,"V",1,48,"Nominal voltage"), "ra": par(15,"Ω",0.1,100,"Winding resistance"), "ke": par(0.034,"Vs/rad",0.001,1,"Motor constant"), "load": par(0.45,"",0,2,"Load factor"), "torque": par(0.012,"Nm",0.001,1,"Rated torque")}, level=2, controls=[tog("jam","Block blades")], symbol="motor", extra={"fan":True}),
 bench("water_pump", "Water pump", "Output", "Small 6 V submersible pump that waters the plant.", "M", "dc_motor", [row(["+","-"], -4, 18, 8, y=6)], [24, 34, 45],
    {"vnom": par(6,"V",1,48,"Nominal voltage"), "ra": par(9,"Ω",0.1,100,"Winding resistance"), "ke": par(0.019,"Vs/rad",0.001,1,"Motor constant"), "load": par(0.3,"",0,2,"Load factor"), "torque": par(0.006,"Nm",0.001,1,"Rated torque")}, level=4, controls=[tog("jam","Block impeller")], symbol="motor", extra={"pump":True}),
 bb("relay", "Relay 5 V", "Output", "Electromechanical relay with one changeover contact. Add a flyback diode across the coil.", "K", "relay", ["COIL+","COM","COIL-","NC","NO"], [(0,0),(3,0),(0,3),(6,0),(6,3)], [19, 15.5, 15.5],
    {"coil_v": par(5,"V",3,48,"Coil voltage",[5,12,24]), "coil_ohms": par(70,"Ω",10,5000,"Coil resistance",[70,400,1600])}, level=2, symbol="relay", extra={"optional_pins":True}),
 bench("relay_module", "Relay module", "Output", "5 V relay board with opto-isolated input and screw terminals.", "K", "relay_module", [row(["GND","VCC","IN"], -P, 23, P, y=5), row(["NC","COM","NO"], -5.08, -21, 5.08, y=9)], [27, 18, 52],
    {"active": par("LOW","",None,None,"Trigger level",["LOW","HIGH"])}, level=3, symbol="box", extra={"vmin":3.0,"vmax":5.5,"ma":3,"optional_pins":True}),
 bench("lamp", "Lamp 12 V", "Output", "Filament lamp 12 V / 5 W in a holder.", "LA", "lamp", [row(["1","2"], -14, 14, 28, y=8)], [40, 45, 40], {"volts": par(12,"V",1,48,"Rated voltage"), "watts": par(5,"W",0.1,100,"Rated power")}, symbol="lamp"),
]
S = lambda **k: k
sensors = [
 bench("dht22", "DHT22 temperature / humidity", "Sensors", "Digital sensor, ±0.5 °C, one reading every 2 s.", "S", "bus_sensor", [row(["VCC","DATA","GND"], -P, 15, P, y=4)], [18, 9, 32], level=3, symbol="box", extra=S(kind="dht22",vmin=3.0,vmax=5.5,ma=1.5)),
 bench("dht11", "DHT11 temperature / humidity", "Sensors", "Low-cost digital sensor, 1 °C resolution, 0-50 °C.", "S", "bus_sensor", [row(["VCC","DATA","GND"], -P, 13, P, y=4)], [14, 7, 28], level=3, symbol="box", extra=S(kind="dht11",vmin=3.0,vmax=5.5,ma=1.0)),
 bench("humidity_sensor", "Humidity sensor HIH-4030", "Sensors", "Analog humidity output, ratiometric to its supply.", "S", "analog_sensor", [row(["VCC","AO","GND"], -P, 7, P, y=4)], [14, 5, 16], level=3, mesh="sensor_board", symbol="box", extra=S(kind="hih4030",vmin=4.0,vmax=5.8,ma=0.3)),
 bench("light_sensor", "Light sensor TEMT6000", "Sensors", "Analog output of 5 mV per lux.", "S", "analog_sensor", [row(["VCC","AO","GND"], -P, 7, P, y=4)], [14, 5, 16], level=3, mesh="sensor_board", symbol="box", extra=S(kind="temt6000",vmin=3.0,vmax=5.5,ma=0.5)),
 bench("hcsr04", "Ultrasonic sensor HC-SR04", "Sensors", "Distance 2-400 cm. A 10 µs trigger pulse starts a measurement.", "S", "bus_sensor", [row(["VCC","TRIG","ECHO","GND"], -3.81, 11, P, y=3)], [45, 20, 20], level=3, symbol="box", extra=S(kind="hcsr04",vmin=4.4,vmax=5.5,ma=15)),
 bench("pir", "PIR motion sensor HC-SR501", "Sensors", "Output goes to 3.3 V while a person moves in its zone.", "S", "digital_sensor", [row(["VCC","OUT","GND"], -P, 13, P, y=3)], [32, 24, 24], {"hold": par(3,"s",0.5,200,"Hold time")}, level=3, symbol="box", extra=S(kind="pir",vmin=4.5,vmax=20,ma=0.1)),
 bench("ir_obstacle", "IR obstacle sensor", "Sensors", "Output is LOW when an object is closer than the set range.", "S", "digital_sensor", [row(["VCC","GND","OUT"], -P, 16, P, y=4)], [14, 8, 36], {"range": par(12,"cm",2,30,"Range")}, level=3, symbol="box", extra=S(kind="ir",vmin=3.0,vmax=5.5,ma=20,active_low=True)),
 bench("soil_moisture", "Soil moisture sensor", "Sensors", "Capacitive probe: 2.8 V dry, 1.2 V wet.", "S", "analog_sensor", [row(["GND","VCC","AO"], -P, -46, P, y=4)], [23, 6, 98], level=4, symbol="box", extra=S(kind="soil",vmin=3.0,vmax=5.5,ma=5)),
 bench("rain_sensor", "Rain sensor", "Sensors", "Analog output falls with water on the plate, DO switches LOW.", "S", "analog_sensor", [row(["VCC","GND","DO","AO"], -3.81, 30, P, y=4)], [40, 6, 66], {"threshold": par(0.6,"",0.05,0.95,"DO threshold")}, level=4, symbol="box", extra=S(kind="rain",vmin=3.0,vmax=5.5,ma=4,optional_pins=True)),
 bench("gas_mq2", "Gas sensor MQ-2", "Sensors", "Heated sensor for combustible gas. Warm-up 15 s, draws 150 mA.", "S", "analog_sensor", [row(["VCC","GND","DO","AO"], -3.81, 17, P, y=4)], [22, 24, 36], {"threshold": par(0.35,"",0.05,0.95,"DO threshold")}, level=4, symbol="box", extra=S(kind="mq2",vmin=4.5,vmax=5.5,ma=150,optional_pins=True)),
 bench("rfid_rc522", "RFID reader RC522", "Sensors", "13.56 MHz card reader with SPI bus. 3.3 V only.", "S", "bus_sensor", [row(["SDA","SCK","MOSI","MISO","IRQ","GND","RST","3V3"], -8.89, 28, P, y=3)], [40, 5, 60], level=4, symbol="box", extra=S(kind="rc522",vcc="3V3",vmin=2.7,vmax=3.7,vnom=3.3,ma=26,optional_pins=True)),
]
three = lambda y: [row(["1","3","5"], -13, -36, 13, y=y), row(["2","4","6"], -13, 36, 13, y=y)]
industrial = [
 panel("supply_3ph", "Three-phase supply 400 V", "Mains feed L1/L2/L3/N/PE with main isolator. Virtual hazardous voltage.", "X", "supply_mains", [row(["L1","L2","L3","N","PE"], -36, 44, 18, y=60)], [110, 80, 100], controls=[tog("power","Main isolator")], symbol="box", extra={"three_phase": True,"optional_pins":True}),
 panel("psu24", "Power supply 24 V DC", "DIN rail supply, 230 V AC in, 24 V / 5 A out.", "G", "psu24", [row(["L","N"], -12, 52, 12, y=70), row(["+V","-V"], -12, -52, 24, y=70)], [55, 100, 125], {"volts": par(24,"V",5,28,"Output voltage"), "imax": par(5,"A",0.5,20,"Current limit")}, symbol="box"),
 panel("mcb1", "Circuit breaker 1-pole", "Miniature circuit breaker, curve C.", "Q", "mcb", [row(["1"], 0, -36, 1, y=50), row(["2"], 0, 36, 1, y=50)], [17.5, 70, 85], {"amps": par(10,"A",0.5,63,"Rated current",[2,4,6,10,16,20])}, level=4, controls=[tog("on","Lever")], symbol="breaker", extra={"poles":1}),
 panel("mcb3", "Circuit breaker 3-pole", "Three-pole circuit breaker, curve C, common trip.", "Q", "mcb", [row(["1","3","5"], -17.5, -36, 17.5, y=50), row(["2","4","6"], -17.5, 36, 17.5, y=50)], [52.5, 70, 85], {"amps": par(10,"A",0.5,63,"Rated current",[4,6,10,16,20,25])}, controls=[tog("on","Lever")], symbol="box", extra={"poles":3}),
 panel("contactor", "Contactor", "Three main contacts, auxiliary NO 13-14 and NC 21-22.", "K", "contactor", three(70) + [row(["A1"], -22, -20, 1, y=60), row(["A2"], 22, -20, 1, y=60), row(["13","21"], 22, -36, 8, y=70), row(["14","22"], 22, 36, 8, y=70)], [70, 86, 86], {"coil": par("24V DC","",None,None,"Coil",["24V DC","230V AC"])}, symbol="box", extra={"optional_pins":True}),
 panel("aux_block", "Auxiliary contact block", "Extra NO 53-54 and NC 61-62, clipped onto a contactor.", "KA", "aux_block", [row(["53","61"], -6, -20, 12, y=40), row(["54","62"], -6, 20, 12, y=40)], [36, 45, 48], {"contactor": par("K1","",None,None,"Mounted on")}, symbol="box", extra={"optional_pins":True}),
 panel("overload_relay", "Thermal overload relay", "Protects the motor. NC 95-96 opens the control circuit after a trip.", "F", "overload", three(60) + [row(["95","96","97","98"], -13, 22, 9, y=72)], [48, 80, 86], {"amps": par(3.6,"A",0.4,40,"Setting")}, controls=[mom("reset","Reset"), mom("test","Test"), knob("setting","Setting",1,10,0.1,"A")], symbol="box", extra={"optional_pins":True}),
 panel("pb_start", "Push button START", "Green momentary button with NO contact 13-14.", "S", "panel_button", [row(["13","14"], -9, 18, 18, y=14)], [32, 40, 42], controls=[mom("press","Press")], symbol="button_no", mesh="pb_green"),
 panel("pb_stop", "Push button STOP", "Red momentary button with NC contact 11-12.", "S", "panel_button", [row(["11","12"], -9, 18, 18, y=14)], [32, 40, 42], controls=[mom("press","Press")], symbol="button_nc", mesh="pb_red", extra={"nc": True}),
 panel("estop", "Emergency stop", "Latching mushroom button with two NC contacts.", "S", "estop", [row(["11","12","21","22"], -13.5, 24, 9, y=16)], [44, 62, 54], controls=[tog("latched","Emergency stop")], symbol="button_nc", extra={"optional_pins":True}),
 panel("selector", "Selector switch I-0-II", "Three positions: 13-14 in I, 23-24 in II.", "S", "selector", [row(["13","14","23","24"], -13.5, 18, 9, y=14)], [36, 42, 42], controls=[sel("pos","Position",["I","0","II"])], symbol="box", extra={"optional_pins":True}),
 panel("pilot_lamp", "Indicator lamp 24 V", "LED pilot lamp for panels.", "H", "pilot_lamp", [row(["X1","X2"], -9, 18, 18, y=14)], [32, 40, 42], {"color": par("green","",None,None,"Colour",["green","red","yellow","white","blue"])}, symbol="lamp"),
 panel("relay24", "Relay module 24 V", "Plug-in relay with two changeover contacts.", "K", "relay24", [row(["A1","11","12","14"], -12, -34, 8, y=45), row(["A2","21","22","24"], -12, 34, 8, y=45)], [36, 75, 80], symbol="box", extra={"optional_pins":True}),
 panel("motor3", "Three-phase motor 1.5 kW", "Squirrel-cage motor 400 V star, 3.4 A, 4 poles, 1430 rpm.", "M", "motor3", [row(["U","V","W","PE"], -18, 22, 12, y=34)], [80, 60, 70], {"load": par(0.6,"",0,3,"Mechanical load"), "inertia": par(1.5,"",0.5,10,"Load inertia")}, controls=[tog("jam","Block rotor")], symbol="motor3", extra={"optional_pins":True}),
 panel("terminal_block", "Terminal strip 6x", "Six feed-through terminals, a and b of one number are connected.", "X", "terminal_strip", [row(["1a","2a","3a","4a","5a","6a"], -17.5, -18, 7, y=36), row(["1b","2b","3b","4b","5b","6b"], -17.5, 18, 7, y=36)], [46, 42, 50], level=4, symbol="box", extra={"optional_pins":True,"common":{"%db"%i:"%da"%i for i in range(1,7)}}),
 panel("limit_switch", "Limit switch", "Mechanical position switch, NO 13-14 and NC 21-22.", "B", "limit_switch", [row(["13","14","21","22"], -12, 32, 8, y=16)], [40, 40, 80], {"follows": par("Manual","",None,None,"Operated by",["Manual","Work-piece"])}, controls=[tog("manual","Actuator")], symbol="box", extra={"optional_pins":True}),
 panel("prox_sensor", "Proximity sensor PNP", "Inductive sensor, three wires: BN +24 V, BU 0 V, BK output.", "B", "prox_sensor", [row(["BN","BK","BU"], -8, 30, 8, y=12)], [30, 24, 76], symbol="box", extra=S(vcc="BN",gnd="BU",vmin=10,vmax=30,vnom=24,ma=10)),
 panel("plc", "PLC compact 8 DI / 6 DO", "Programmable controller. Inputs 24 V DC, relay outputs. Programmed in PLC Studio.", "A", "plc",
    [row(["24V","0V","1M","I0","I1","I2","I3","I4","I5","I6","I7"], -50, -42, 10, y=62), row(["1L","Q0","Q1","Q2","2L","Q3","Q4","Q5"], -35, 42, 10, y=62)], [130, 75, 100], controls=[tog("run","RUN / STOP")], symbol="box", extra=S(vcc="24V",gnd="0V",vmin=19,vmax=30,vnom=24,ma=120,optional_pins=True)),
 panel("supply_1ph", "Distribution board 230 V", "Single-phase feed L, N, PE for installation training. Virtual hazardous voltage.", "X", "supply_mains", [row(["L","N","PE"], -18, 40, 18, y=50)], [100, 70, 95], level=4, cat="Installation", controls=[tog("power","Main switch")], symbol="box", extra={"optional_pins":True}),
 panel("wall_switch", "Light switch", "One-way installation switch.", "S", "wall_switch", [row(["1","2"], -14, 30, 28, y=8)], [82, 14, 82], level=4, cat="Installation", controls=[tog("on","Rocker")], symbol="switch"),
 panel("wall_switch_2way", "Two-way switch", "Changeover switch. Two of them control one lamp from two places.", "S", "wall_switch", [row(["COM","L1","L2"], -20, 30, 20, y=8)], [82, 14, 82], level=4, cat="Installation", controls=[tog("on","Rocker")], mesh="wall_switch", symbol="spdt", extra={"two_way": True}),
 panel("lamp_230", "Ceiling lamp 230 V", "Lamp holder with a 40 W lamp.", "E", "lamp", [row(["1","2"], -16, 42, 32, y=10)], [100, 80, 100], {"volts": par(230,"V",12,400,"Rated voltage"), "watts": par(40,"W",1,500,"Rated power")}, level=4, cat="Installation", symbol="lamp"),
]
for nm, data in [("10_basic", basic), ("20_power_instruments", power), ("30_boards_actuators", mcu), ("40_sensors", sensors), ("50_industrial", industrial)]:
    for d in data:
        d.setdefault("mesh", d["id"])
    with open(os.path.join(OUT, nm + ".json"), "w", encoding="utf8", newline="\n") as f:
        f.write("[\n" + ",\n".join("  " + json.dumps(d, ensure_ascii=False) for d in data) + "\n]\n")
print(sum(len(x) for x in [basic, power, mcu, sensors, industrial]), "components")
