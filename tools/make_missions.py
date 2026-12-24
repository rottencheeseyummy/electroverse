"""Writes data/missions/*.json and the reference solutions tests/fixtures/solutions.json.
Run: python tools/make_missions.py   Afterwards run the missions test suite (docs/CREATING_MISSIONS.md)."""
import os; os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import json
OUT={}; SOL={}
def m(level,id,title,kind,bench,context,objective,needs,expected,hints,xp,credits,checks,quality,explain,setup=None,faults=None,sol=None):
    d=dict(id=id,title=title,level=level,kind=kind,bench=bench,context=context,objective=objective,needs=needs,expected=expected,hints=hints,xp=xp,credits=credits,
      checks=[({"text":c[0],"expr":c[1]}|(c[2] if len(c)>2 else {})) for c in checks],
      quality=[{"text":q[0],"expr":q[1],"weight":q[2],"why":q[3]} for q in quality],explain=explain)
    if setup: d["setup"]=setup
    if faults: d["faults"]=faults
    OUT.setdefault(level,[]).append(d); SOL[id]=sol or {}
L={"latch":True}
def after(n,**k): return {"after":n,"latch":True}|k
NOF=("No open warnings in the diagnosis","faults() == 0",15,"The Diagnosis tab names every fault the simulation has found.")
BB={"type":"breadboard","at":[0,60]}
PSU={"type":"bench_psu","at":[-420,-120]}
DMM={"type":"multimeter","at":[330,90]}
P5={"PS1":{"volts":5.0,"limit":0.1,"output":True}}

# ---------------------------------------------------------------- level 1
m(1,"l1_voltage","Measure a battery voltage","guided","basic_a",
 "Every fault search starts with one question: is there a supply voltage? A voltmeter is always connected across two points, never in series.",
 "Place a battery holder, switch it on and measure its voltage with the multimeter.",
 {"battery_holder":1,"multimeter":1},"The display settles close to the nominal voltage of the battery pack.",
 ["Pick the battery holder and the multimeter from the parts list and click the bench to place them.","Turn the dial of the meter to V DC, then choose the Meter tool.","Touch + with the red probe and - with the black probe."],60,20,
 [("The battery holder is on the bench and switched on","count('battery_holder') > 0 and control('battery_holder', 'power')"),
  ("The meter is in V DC and both probes touch the battery","meter_on('battery_holder') and not is_nan(meter('V DC'))"),
  ("Type the voltage you read","answer_near('v', pin_v('battery_holder', '+', '-'), 0.15)",{"after":1,"latch":True,"ask":{"id":"v","unit":"V"}})],
 [("Red probe on the positive pole","meter('V DC') > 0",20,"A negative sign means that the probes are swapped. It does no harm, but it is easy to misread."),NOF],
 "A voltmeter has an input resistance of 10 MΩ. Connected across the battery it draws less than a microampere, so the measurement does not disturb the circuit.",
 sol={"parts":{"BAT1":{"type":"battery_holder","at":[-200,0]},"DMM1":DMM},"steps":[["ctl","BAT1","power",True],["ctl","DMM1","mode","V DC"],["probe","DMM1.RED","BAT1.+"],["probe","DMM1.COM","BAT1.-"],["wait",1],["answer","v","pin_v('battery_holder','+','-')"]]})
m(1,"l1_resistance","Measure an unknown resistor","guided","basic_a",
 "The colour code tells the nominal value. The ohmmeter tells the real one. Resistance is measured without any supply connected.",
 "A resistor with a worn colour code is plugged into the breadboard. Measure its resistance.",
 {"multimeter":1},"The meter shows a stable value in kilohms.",
 ["Place a multimeter and select OHM.","Each lead of the resistor sits in its own column. Touch a free hole of each column or the leads themselves.","The display uses kΩ: 1.00 kΩ is 1000 Ω. You can type 4.7k as an answer."],60,20,
 [("The meter is in OHM and both probes touch the resistor","meter_on('resistor') and not is_nan(meter('OHM'))"),
  ("Type the resistance you read","answer_near('r', absf(meter('OHM')), 0.03 * absf(meter('OHM')))",{"after":0,"latch":True,"ask":{"id":"r","unit":"Ω"}})],
 [("No supply connected during the measurement","psu_volts() == 0.0",20,"An ohmmeter sends its own small current. A second source in the circuit falsifies the reading."),NOF],
 "The ohmmeter sends a known current through the part and measures the voltage. By Ohm's law R = U / I.",
 setup={"parts":{"BB1":BB,"R1":{"type":"resistor","hole":"c20","params":{"ohms":3300.0,"tolerance":5}}}},
 sol={"parts":{"DMM1":DMM},"steps":[["ctl","DMM1","mode","OHM"],["probe","DMM1.RED","BB1.a20"],["probe","DMM1.COM","BB1.a24"],["wait",1],["answer","r","absf(meter('OHM'))"]]})
m(1,"l1_first_led","Build your first LED circuit","graded","basic_a",
 "An LED has almost no resistance of its own once it conducts. Without a series resistor the current rises until the LED burns out.",
 "Build a working LED circuit powered by a 5 V DC source and prove it with a voltage measurement at the LED.",
 {"breadboard":1,"bench_psu":1,"resistor":1,"led":1,"multimeter":1},"The LED lights with 5 to 20 mA. About 2 V drop across a red LED, the rest across the resistor.",
 ["Current flows from + through the resistor and the LED back to -. The order of resistor and LED does not matter.","The long leg of the LED is the anode and belongs to the positive side.","R = (5 V - 2 V) / 0.015 A = 200 Ω. The next standard value is 220 Ω.","Holes a to e of one column are connected. Two leads of the same part must sit in different columns."],90,40,
 [("The supply delivers 5 V","psu_volts() >= 4.8 and psu_volts() <= 5.2"),("The LED lights","lit('led') >= 1"),("The LED current is between 5 and 20 mA","led_min_ma() >= 5.0 and led_max_ma() <= 20.0"),
  ("Forward voltage measured at the LED in V DC","meter_on('led') and meter_in('V DC', 1.5, 3.8)",{"after":1,"latch":True})],
 [("Series resistor between 150 and 680 Ω","param('resistor', 'ohms') >= 150 and param('resistor', 'ohms') <= 680",15,"Check the calculation R = (U - UF) / I."),
  ("Current limit of the supply at most 200 mA","control_value('bench_psu', 'limit') <= 0.2",10,"A sensible limit protects the circuit if a wire slips."),NOF],
 "The resistor sets the current: I = (5 V - UF) / R. The LED voltage hardly changes with the current, so the resistor has to take the difference.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"DMM1":DMM,"R1":{"type":"resistor","hole":"c10","params":{"ohms":220.0}},"D1":{"type":"led","hole":"d14"}},"wires":[["PS1.+","BB1.a10","red"],["BB1.a15","PS1.-","black"]],
  "steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.1],["ctl","PS1","output",True],["ctl","DMM1","mode","V DC"],["probe","DMM1.RED","D1.A"],["probe","DMM1.COM","D1.K"],["wait",2]]})
m(1,"l1_ohms_law","Ohm's law in practice","graded","basic_b",
 "Current, voltage and resistance depend on each other. If two are known, the third is fixed.",
 "Let exactly 10 mA flow through a 470 Ω resistor and show it on the ammeter.",
 {"breadboard":1,"bench_psu":1,"resistor":1,"multimeter":1},"With 470 Ω and 10 mA the supply must deliver U = R · I = 4.7 V.",
 ["The ammeter belongs in series: the current has to flow through the meter.","Leave a gap in the circuit and close it with the two probes. The dial must stand on mA DC.","U = 470 Ω · 0.010 A."],80,30,
 [("A 470 Ω resistor is in the circuit","count('resistor') >= 1 and absf(param('resistor', 'ohms') - 470) < 1"),("The ammeter shows 10 mA (±0.3 mA)","meter_in('mA DC', 0.0097, 0.0103)",{"hold":1.0}),
  ("The current flows through the resistor","absf(absf(across('resistor')) / param('resistor', 'ohms') - 0.01) < 0.0006")],
 [("Current limit set below 100 mA","control_value('bench_psu', 'limit') <= 0.1",15,"In the ampere ranges the meter is almost a short circuit. A low limit saves its fuse."),NOF],
 "The ammeter adds a small resistance of about one ohm. That is why it goes in series and never across a source.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"DMM1":DMM,"R1":{"type":"resistor","hole":"c10","params":{"ohms":470.0,"tolerance":0}}},"wires":[["PS1.+","BB1.a10","red"]],
  "steps":[["ctl","PS1","volts",4.72],["ctl","PS1","limit",0.05],["ctl","DMM1","mode","mA DC"],["probe","DMM1.RED","BB1.a14"],["probe","DMM1.COM","PS1.-"],["ctl","PS1","output",True],["wait",2]]})
m(1,"l1_divider","Voltage divider","graded","basic_b",
 "Two resistors in series share the voltage in the ratio of their values. This is how a 5 V signal is adapted to a 3.3 V input.",
 "Build a divider that makes 3.3 V out of 5 V and measure the output voltage.",
 {"breadboard":1,"bench_psu":1,"resistor":3,"multimeter":1},"The voltage at the lower resistor is between 3.2 and 3.4 V.",
 ["U2 = U · R2 / (R1 + R2). For 3.3 V, R2 has to be about twice R1.","1 kΩ on top and 2 kΩ below gives 3.33 V. Two 1 kΩ resistors in series also make 2 kΩ."],90,30,
 [("At least two resistors on 5 V","count('resistor') >= 2 and psu_volts() >= 4.9 and psu_volts() <= 5.1"),("The meter shows 3.2 to 3.4 V","meter_in('V DC', 3.2, 3.4) and meter_on('resistor')",{"hold":1.0})],
 [("The divider draws less than 5 mA","psu_ma() < 5.0 and psu_ma() > 0.05",20,"Small resistors waste power. Values from 1 to 10 kΩ are usual."),NOF],
 "The same current flows through both resistors. The larger one therefore takes the larger share of the voltage. A load at the output changes the ratio, because it lies parallel to R2.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"DMM1":DMM,"R1":{"type":"resistor","hole":"c10","params":{"ohms":1000.0,"tolerance":0}},"R2":{"type":"resistor","hole":"b14","params":{"ohms":2000.0,"tolerance":0}}},"wires":[["PS1.+","BB1.a10","red"],["BB1.a18","PS1.-","black"]],
  "steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.1],["ctl","PS1","output",True],["ctl","DMM1","mode","V DC"],["probe","DMM1.RED","BB1.a14"],["probe","DMM1.COM","BB1.b18"],["wait",3]]})
m(1,"l1_parallel","Parallel branches","graded","basic_b",
 "Parallel branches share the voltage, and their currents add up. LEDs connected in parallel each need their own resistor.",
 "Operate two LEDs in parallel on 5 V, each with its own series resistor.",
 {"breadboard":1,"bench_psu":1,"resistor":2,"led":2},"Both LEDs light. The supply delivers the sum of the two branch currents.",
 ["Use the supply rails of the breadboard for + and -.","Build one branch, test it, then copy it a few columns further."],80,30,
 [("Two LEDs light","lit('led') >= 2"),("Every LED carries 4 to 20 mA","led_min_ma() >= 4.0 and led_max_ma() <= 20.0"),("The supply current is the sum of the branches","psu_ma() > led_max_ma() * 1.5")],
 [("One resistor for each LED","count('resistor') >= 2 and not connected('led', 'A', 'bench_psu', '+')",20,"A common resistor divides the current unevenly, because no two LEDs are identical."),NOF],
 "By Kirchhoff's current law the current in the supply wire equals the sum of the branch currents.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"R1":{"type":"resistor","hole":"c10","params":{"ohms":330.0}},"D1":{"type":"led","hole":"d14"},"R2":{"type":"resistor","hole":"c25","params":{"ohms":330.0}},"D2":{"type":"led","hole":"d29"}},
  "wires":[["PS1.+","BB1.tp1","red"],["PS1.-","BB1.tn1","black"],["BB1.tp8","BB1.a10","red"],["BB1.tp20","BB1.a25","red"],["BB1.a15","BB1.tn12","black"],["BB1.a30","BB1.tn24","black"]],
  "steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.2],["ctl","PS1","output",True],["wait",2]]})
m(1,"l1_fuse","Protect a circuit with a fuse","graded","basic_b",
 "A fuse is the weakest point of a circuit on purpose. It melts before wires or components are damaged.",
 "Operate the 12 V lamp through a fuse. The fuse must carry the normal current but be small enough to protect the wiring.",
 {"breadboard":1,"bench_psu":1,"fuse":1,"lamp":1},"The lamp lights and the fuse stays intact.",
 ["P = U · I, so a 5 W lamp at 12 V needs about 0.42 A.","Choose the fuse a little above the operating current. Its rating can be changed in the inspector.","The current limit of the supply must be higher than the lamp current."],80,30,
 [("The lamp lights at about 12 V","lit('lamp', 0.5) >= 1 and psu_volts() >= 11.0 and psu_volts() <= 13.0",{"hold":1.5}),("The fuse is in series with the lamp and intact","count('fuse') >= 1 and failed() == 0 and not connected('bench_psu', '+', 'lamp', '1') and not connected('bench_psu', '+', 'lamp', '2')",{"hold":1.5})],
 [("Fuse rating between 1.1 and 2.5 times the current","param('fuse', 'amps') * 1000.0 >= psu_ma() * 1.1 and param('fuse', 'amps') * 1000.0 <= psu_ma() * 2.5",25,"Too small: it blows in normal operation. Too large: it no longer protects."),NOF],
 "The fuse heats up with the square of the current (I²t). A short overload does no harm, a short circuit melts it within milliseconds. It belongs in the positive wire directly behind the source.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"F1":{"type":"fuse","hole":"c10","params":{"amps":0.8}},"L1":{"type":"lamp","at":[200,-100]}},"wires":[["PS1.+","BB1.a10","red"],["BB1.a18","L1.1","red"],["L1.2","PS1.-","black"]],
  "steps":[["ctl","PS1","volts",12.0],["ctl","PS1","limit",2.0],["ctl","PS1","output",True],["wait",4]]})
LED_SETUP={"parts":{"BB1":BB,"PS1":PSU,"DMM1":DMM,"R1":{"type":"resistor","hole":"c10","params":{"ohms":220.0}},"D1":{"type":"led","hole":"d14"}},
  "wires":[["PS1.+","BB1.tp1","red"],["PS1.-","BB1.tn1","black"],["BB1.tp8","BB1.a10","red"],["BB1.a15","BB1.tn12","black"]],"controls":P5}
m(1,"l1_open","Find the open circuit","trouble","basic_a",
 "A colleague built an LED circuit. It worked yesterday, today it stays dark. Somewhere the current path is interrupted.",
 "Find the interruption with the multimeter and repair it.",{"multimeter":1,"resistor":1},"After the repair the LED lights with a normal current.",
 [],110,50,[("The LED lights","lit('led') >= 1",{"hold":1.0}),("The LED current is between 5 and 25 mA","led_min_ma() >= 5.0 and led_max_ma() <= 25.0")],
 [("No component destroyed","destroyed() == 0",20,""),NOF],"",setup=LED_SETUP,
 faults=[{"op":"open","a":"PS1.-","b":"BB1.tn1","hints":["Measure the voltage step by step: supply, rails, resistor, LED. Where does it disappear?","The voltage across the LED column and the negative rail tells whether the return path is closed.","The negative rail has no connection to the supply."],"explain":"Without a return wire no current flows, although the whole circuit carries 5 V. An open circuit shows the full source voltage at the interruption."},
  {"op":"open","a":"BB1.tp8","b":"BB1.a10","hints":["Compare the voltage of the positive rail with the voltage at the resistor.","The rail carries 5 V, the resistor does not.","A wire between the positive rail and column 10 is missing."],"explain":"The voltmeter showed 5 V on the rail and 0 V at the resistor. The interruption lies between the last point with voltage and the first point without."},
  {"op":"state","id":"R1","name":"failed","value":"Resistor element is cracked, no conduction","hints":["All wires are in place. Which part does not pass on the voltage?","Switch the supply off and check the parts with OHM or CONT.","The resistor measures OL. Replace or repair it."],"explain":"A resistor can fail open after an overload. The full supply voltage appears across the defective part, because no current flows through the rest."}],
 sol={"fix":[[["wire","PS1.-","BB1.tn1"]],[["wire","BB1.tp8","BB1.a10"]],[["repair","R1"]]],"steps":[["wait",2]]})
m(1,"l1_dark","The LED that would not light","trouble","basic_b",
 "This circuit has all its wires, but the LED stays dark or glimmers weakly. A wrong value or a wrong orientation is the cause.",
 "Find the reason and correct it.",{"multimeter":1},"The LED lights with 5 to 25 mA.",[],110,50,
 [("The LED lights","lit('led') >= 1",{"hold":1.0}),("The LED current is between 5 and 25 mA","led_min_ma() >= 5.0 and led_max_ma() <= 25.0")],[("No component destroyed","destroyed() == 0",20,""),NOF],"",setup=LED_SETUP,
 faults=[{"op":"flip","id":"D1","hints":["Measure the voltage directly at the LED.","The LED has nearly the full supply voltage across it but carries no current.","Anode and cathode are swapped. Select the LED with the hand tool and turn it by 180 degrees."],"explain":"A diode conducts in one direction only. In reverse it blocks and the whole supply voltage lies across it. More than 5 V in reverse can destroy an LED."},
  {"op":"param","id":"R1","name":"ohms","value":100000.0,"hints":["The LED gets a voltage. Now think about the current.","Measure the resistor with the supply off, or read its colour code.","The resistor has 100 kΩ. About 220 Ω is right."],"explain":"With 100 kΩ only 0.03 mA flow. A decade error in the colour code (yellow instead of brown as multiplier) is a classic mistake."},
  {"op":"state","id":"PS1","name":"volts","value":1.4,"hints":["Start at the source.","Read the voltage display of the supply.","The supply is set to 1.4 V. A red LED needs about 1.9 V plus the drop of the resistor."],"explain":"Below its forward voltage an LED practically does not conduct. The source has to deliver more than the forward voltage."}],
 sol={"fix":[[["flip","D1"]],[["param","R1","ohms",220.0]],[["ctl","PS1","volts",5.0]]],"steps":[["wait",2]]})

# ---------------------------------------------------------------- level 2
NPN={"BB1":BB,"PS1":PSU,"R1":{"type":"resistor","hole":"c10","params":{"ohms":220.0}},"D1":{"type":"led","hole":"d14"},"Q1":{"type":"npn","hole":"c20"},"R2":{"type":"resistor","hole":"h17","params":{"ohms":4700.0}},"S1":{"type":"push_button","hole":"e28"}}
NPNW=[["PS1.+","BB1.tp1","red"],["PS1.-","BB1.tn1","black"],["BB1.tp8","BB1.a10","red"],["BB1.a15","BB1.a22","blue"],["BB1.a20","BB1.tn18","black"],["BB1.f21","BB1.e21","yellow"],["BB1.tp24","BB1.a28","red"],["BB1.a30","BB1.j17","yellow"]]
m(2,"l2_transistor","Transistor as a switch","graded","basic_a",
 "A push button or a microcontroller pin can only carry a small current. A transistor lets this small current control a larger one.",
 "Switch an LED with an NPN transistor. A push button provides the base current through a base resistor.",
 {"breadboard":1,"bench_psu":1,"npn":1,"resistor":2,"led":1,"push_button":1},"The LED lights only while the button is pressed.",
 ["Emitter to ground, load between supply and collector.","The base needs a series resistor of about 1 to 10 kΩ.","Button between + and the base resistor."],130,50,
 [("The transistor lies in the LED circuit","connected('npn', 'C', 'led', 'K') or connected('npn', 'C', 'resistor', '1') or connected('npn', 'C', 'resistor', '2')"),
  ("LED on while the button is pressed","pressed('push_button') and lit('led') >= 1",{"after":0,"latch":True}),("LED off after releasing it","not pressed('push_button') and lit('led', 0.01) == 0",{"after":1,"latch":True})],
 [("The transistor is saturated","led_peak_ma() >= 5.0",15,"The base current must be large enough: IB > IC / β, with some reserve."),("No component destroyed","destroyed() == 0",10,""),NOF],
 "About 0.9 mA flow into the base and switch more than 10 mA in the collector. In saturation only about 0.1 V remain between collector and emitter, so the transistor stays cool.",
 sol={"parts":NPN,"wires":NPNW,"steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.2],["ctl","PS1","output",True],["wait",1],["press","S1",1.0],["wait",2]]})
m(2,"l2_dimmer","LED with adjustable brightness","graded","basic_a",
 "The brightness of an LED follows its current. A potentiometer changes the current, a fixed resistor keeps it in the safe range.",
 "Build an LED circuit whose current can be changed from below 3 mA to above 10 mA.",
 {"breadboard":1,"bench_psu":1,"led":1,"resistor":1,"potentiometer":1},"Turning the knob changes the brightness steadily. The LED survives both end positions.",
 ["Use the potentiometer as a variable resistor: one end and the wiper in series with the LED.","The fixed resistor limits the current when the potentiometer is at 0 Ω.","1 kΩ in the potentiometer is enough for a 5 V circuit. Its value can be set in the inspector."],110,40,
 [("LED current below 3 mA, still conducting","led_max_ma() > 0.2 and led_max_ma() < 3.0",L),("LED current above 10 mA","led_max_ma() > 10.0 and led_max_ma() <= 25.0",L)],
 [("LED undamaged at both ends","destroyed() == 0",20,"Without the fixed resistor the LED burns out at the end of the travel."),NOF],
 "The total resistance is the sum of the fixed resistor and the used part of the potentiometer. I = (U - UF) / (R + RP).",
 sol={"parts":{"BB1":BB,"PS1":PSU,"R1":{"type":"resistor","hole":"c10","params":{"ohms":220.0}},"D1":{"type":"led","hole":"d14"},"RV1":{"type":"potentiometer","hole":"c20","params":{"ohms":2000.0}}},
  "wires":[["PS1.+","BB1.a10","red"],["BB1.a15","BB1.a20","blue"],["BB1.a22","PS1.-","black"]],"steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.1],["ctl","PS1","output",True],["ctl","RV1","pos",1.0],["wait",2],["ctl","RV1","pos",0.0],["wait",2]]})
m(2,"l2_supply","Build a stable 5 V supply","graded","basic_b",
 "Batteries and adapters deliver a voltage that changes with the load. Digital circuits need exactly 5 V.",
 "Build a 5 V supply with the 7805 regulator, an input and an output capacitor, and load it with at least 20 mA.",
 {"breadboard":1,"bench_psu":1,"regulator_7805":1,"capacitor_ceramic":2,"resistor":1,"multimeter":1},"The output stays at 5 V, even if the input voltage changes between 8 and 15 V.",
 ["The 7805 needs at least 2 V more at the input than at the output.","Capacitors belong close to the regulator: input to GND and output to GND.","A 220 Ω resistor at 5 V draws 23 mA. Watch its power rating: P = U² / R = 0.11 W."],140,60,
 [("Input voltage at least 7.5 V","pin_v('regulator_7805', 'IN', 'GND') >= 7.5"),("Output voltage 4.85 to 5.15 V","absf(pin_v('regulator_7805', 'OUT', 'GND') - 5.0) <= 0.15",{"hold":1.0}),
  ("Capacitor at the input and at the output","connected('capacitor', '+', 'regulator_7805', 'IN') and connected('capacitor', '+', 'regulator_7805', 'OUT') and connected('capacitor', '-', 'regulator_7805', 'GND')"),
  ("Load current of at least 20 mA","psu_ma() >= 20.0"),("The meter shows the output voltage","meter_in('V DC', 4.8, 5.2)",L),("Stable at an input voltage above 12 V","pin_v('regulator_7805', 'IN', 'GND') > 12.0 and absf(pin_v('regulator_7805', 'OUT', 'GND') - 5.0) <= 0.15",{"after":1,"latch":True})],
 [("Regulator stays below its thermal limit","faults() == 0 and failed() == 0",25,"P = (UIN - UOUT) · I is turned into heat.")],
 "A linear regulator burns the difference between input and output. At 12 V input and 23 mA that is 0.16 W, at 1 A it would be 7 W and need a heat sink. A buck converter does the same job with much less loss.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"DMM1":DMM,"U1":{"type":"regulator_7805","hole":"c20"},"C1":{"type":"capacitor_ceramic","hole":"d14","params":{"uf":0.33}},"C2":{"type":"capacitor_ceramic","hole":"d28","params":{"uf":0.1}},"R1":{"type":"resistor","hole":"e36","params":{"ohms":220.0}}},
  "wires":[["PS1.+","BB1.tp1","red"],["PS1.-","BB1.tn1","black"],["BB1.tp14","BB1.a20","red"],["BB1.a21","BB1.tn16","black"],["BB1.a14","BB1.b20","red"],["BB1.a16","BB1.tn12","black"],["BB1.b22","BB1.a28","orange"],["BB1.a30","BB1.tn26","black"],["BB1.b28","BB1.a36","orange"],["BB1.a40","BB1.tn32","black"]],
  "steps":[["ctl","PS1","volts",9.0],["ctl","PS1","limit",0.5],["ctl","PS1","output",True],["ctl","DMM1","mode","V DC"],["probe","DMM1.RED","BB1.a22"],["probe","DMM1.COM","BB1.c21"],["wait",2],["ctl","PS1","volts",13.0],["wait",2]]})
m(2,"l2_rectifier","Rectifier and smoothing capacitor","graded","basic_b",
 "AC voltage becomes DC voltage in two steps: a diode lets only one half-wave pass, a capacitor bridges the gaps.",
 "Feed 50 Hz AC from the function generator through a diode into a 10 kΩ load and smooth the voltage. Watch input and output on the oscilloscope.",
 {"breadboard":1,"function_generator":1,"oscilloscope":1,"diode":1,"resistor":1,"capacitor_electrolytic":1},"Channel 1 shows the sine wave, channel 2 an almost flat DC voltage.",
 ["Generator: sine, 50 Hz, at least 8 V peak to peak.","Diode in series, capacitor and load in parallel behind it. Mind the polarity of the electrolytic capacitor.","The ripple gets smaller with a larger capacitor: ΔU ≈ I / (f · C). Set the time base to 5 ms per division."],150,60,
 [("Channel 1 shows a 50 Hz signal with at least 7 V peak to peak","scope_vpp(1) >= 7.0 and scope_freq(1) >= 45.0 and scope_freq(1) <= 55.0",L),
  ("Channel 2 shows less than 0.6 V ripple","scope_vpp(2) > 0.0 and scope_vpp(2) < 0.6 and pin_v('capacitor_electrolytic', '+', '-') > 2.0",{"after":0,"latch":True,"hold":1.0}),("A diode and a load are present","count('diode') >= 1 and count('resistor') >= 1")],
 [("Electrolytic capacitor connected the right way round","pin_v('capacitor_electrolytic', '+', '-') > 0.0 and failed() == 0",20,"Reverse voltage destroys an electrolytic capacitor."),NOF],
 "The capacitor charges to the peak voltage minus the diode drop and feeds the load between the peaks. A bridge rectifier uses both half-waves and halves the ripple.",
 sol={"parts":{"BB1":BB,"FG1":{"type":"function_generator","at":[-450,-120],"params":{"wave":"sine","freq":50.0,"vpp":10.0,"offset":0.0}},"OSC1":{"type":"oscilloscope","at":[330,-150]},"D1":{"type":"diode","hole":"c10"},"R1":{"type":"resistor","hole":"b14","params":{"ohms":10000.0}},"C1":{"type":"capacitor_electrolytic","hole":"d24","params":{"uf":100.0,"vmax":25.0}}},
  "wires":[["FG1.OUT","BB1.a10","yellow"],["BB1.a14","BB1.a24","red"],["BB1.a25","BB1.tn20","black"],["BB1.a18","BB1.tn14","black"],["FG1.GND","BB1.tn1","black"]],
  "steps":[["ctl","FG1","output",True],["ctl","OSC1","tdiv","5 ms"],["ctl","OSC1","v1","2 V"],["ctl","OSC1","v2","1 V"],["probe","OSC1.CH1","BB1.b10"],["probe","OSC1.CH2","BB1.c24"],["probe","OSC1.GND","BB1.tn5"],["wait",6]]})
m(2,"l2_relay","Drive a relay safely","graded","adv_a",
 "A relay separates the control circuit from the load circuit. Its coil stores energy and answers with a voltage spike when it is switched off.",
 "Switch a relay with a transistor and a push button. Protect the transistor with a flyback diode across the coil and let the contact switch a 12 V lamp.",
 {"breadboard":1,"bench_psu":2,"relay":1,"npn":1,"diode":1,"resistor":1,"push_button":1,"lamp":1},"The relay clicks and the lamp follows the button.",
 ["Coil between +5 V and the collector.","The diode lies parallel to the coil, with the cathode at +.","COM and NO form the lamp circuit, supplied by a second power supply with 12 V."],150,70,
 [("Flyback diode: cathode at the positive end of the coil","connected('diode', 'K', 'relay', 'COIL+') and connected('diode', 'A', 'relay', 'COIL-')"),("Relay and lamp on while the button is pressed","pressed('push_button') and is_on('relay') and lit('lamp', 0.4) >= 1",L),
  ("Both off afterwards","not pressed('push_button') and not is_on('relay') and lit('lamp', 0.05) == 0",{"after":1,"latch":True})],
 [("No component destroyed","destroyed() == 0",20,"Without the diode the spike can exceed 40 V and destroy the transistor."),NOF],
 "When the transistor opens, the coil current keeps flowing through the diode and fades within milliseconds. The voltage at the collector stays at UB + 0.7 V.",
 sol={"parts":{"BB1":BB,"PS1":PSU,"PS2":{"type":"bench_psu","at":[-250,-120]},"K1":{"type":"relay","hole":"e40"},"D1":{"type":"diode","hole":"c10"},"Q1":{"type":"npn","hole":"c20"},"R1":{"type":"resistor","hole":"h17","params":{"ohms":470.0}},"S1":{"type":"push_button","hole":"e28"},"L1":{"type":"lamp","at":[250,-100]}},
  "wires":[["PS1.+","BB1.tp1","red"],["PS1.-","BB1.tn1","black"],["K1.COIL+","BB1.tp38","red"],["K1.COIL-","BB1.a22","blue"],["D1.K","BB1.tp10","red"],["D1.A","BB1.b22","blue"],["BB1.a20","BB1.tn18","black"],["BB1.f21","BB1.e21","yellow"],["BB1.tp24","BB1.a28","red"],["BB1.a30","BB1.j17","yellow"],["PS2.+","K1.COM","red"],["K1.NO","L1.1","red"],["L1.2","PS2.-","black"]],
  "steps":[["ctl","PS1","volts",5.0],["ctl","PS1","limit",0.5],["ctl","PS2","volts",12.0],["ctl","PS2","limit",2.0],["ctl","PS1","output",True],["ctl","PS2","output",True],["wait",1],["press","S1",1.5],["wait",2]]})
m(2,"l2_solder","Solder a board","guided","basic_a",
 "A breadboard is made for experiments. A lasting circuit is soldered. A good joint is an electrical and a mechanical connection.",
 "Solder the small LED board at the soldering station in the basic electronics laboratory: resistor, LED and two wires.",
 {},"Six smooth, shiny joints. The LED lights in the electrical test.",
 ["Set 320 to 350 °C and strip 4 to 6 mm of the wires.","Heat pad and lead together for about two seconds, then feed solder to the joint, not to the tip.","Take the solder away first, then the iron. A dull ball is a cold joint: reheat it with a little fresh solder."],130,50,
 [("All six joints are good","solder_good() >= 6"),("The LED on the board lights","solder_led_ma() > 8.0")],[("Iron temperature between 300 and 370 °C","solder_temp() >= 300.0 and solder_temp() <= 370.0",20,"A colder iron makes cold joints, a hotter one lifts the pads."),("No pad overheated","solder_damage() < 0.3",15,"More than three or four seconds at high temperature damages the adhesive under the copper.")],
 "Solder only wets metal that is hotter than its melting point of 183 °C. The flux dissolves the oxide, then tin and copper form a thin alloy layer. That layer is the connection.",
 sol={"steps":[["solder"],["wait",2]]})
m(2,"l2_trouble","The transistor stage does not switch","trouble","adv_b",
 "The LED driver of an alarm panel does not react to its button. The circuit diagram is correct, the wiring is not.",
 "Find the fault and repair it. The LED must light while the button is pressed.",{"multimeter":1,"npn":1,"resistor":1},"The LED follows the button.",[],160,70,
 [("LED on while the button is pressed","pressed('push_button') and lit('led', 0.15) >= 1",L),("LED off after releasing it","not pressed('push_button') and lit('led', 0.01) == 0",{"after":0,"latch":True})],[("No component destroyed","destroyed() == 0",20,""),NOF],"",
 setup={"parts":NPN|{"DMM1":DMM},"wires":NPNW,"controls":P5},
 faults=[{"op":"open","a":"BB1.a20","b":"BB1.tn18","hints":["Hold the button and measure the voltages of the transistor against the negative rail.","The base rises far above 0.7 V. What does this say about the emitter?","The emitter has no connection to ground."],"explain":"A transistor compares base and emitter. With an open emitter neither base nor collector current can flow, and the base voltage rises to the supply voltage."},
  {"op":"param","id":"R2","name":"ohms","value":2200000.0,"hints":["Press the button and measure the voltage across the base resistor.","Calculate the base current from it. Is it enough for about 10 mA of collector current?","The base resistor has 2.2 MΩ instead of 4.7 kΩ."],"explain":"IB = 4.3 V / 2.2 MΩ = 2 µA. Multiplied by a gain of about 200, only 0.4 mA are available for the LED."},
  {"op":"move","a":"BB1.a30","b":"BB1.j17","to":"BB1.j18","hints":["Follow the signal: button, base resistor, base.","Does the voltage arrive at the base resistor when the button is pressed?","A wire is plugged in one column beside the base resistor."],"explain":"One column beside the target means no contact at all. Offset wires are the most frequent breadboard fault."}],
 sol={"fix":[[["wire","BB1.a20","BB1.tn18"]],[["param","R2","ohms",4700.0]],[["unwire","BB1.a30","BB1.j18"],["wire","BB1.a30","BB1.j17"]]],"steps":[["wait",1],["press","S1",1.0],["wait",2]]})

# ---------------------------------------------------------------- level 3
UNO={"type":"arduino_uno","at":[-260,60]}
EX="res://data/projects/examples/"
def prg(f,**rep): return {"file":EX+f,"replace":rep.get("replace",{})}
LEDP={"R1":{"type":"resistor","hole":"c10","params":{"ohms":220.0}},"D1":{"type":"led","hole":"d14"}}
RUN=("The program runs","program_running()")
m(3,"l3_blink","Blink an LED","guided","adv_a",
 "Blinking is the first program on every new board. It shows that toolchain, upload, pin and circuit work together.",
 "Connect an LED with a resistor to pin 13 of the Arduino Uno. Write a program that makes it blink about once per second and reports to the Serial Monitor.",
 {"arduino_uno":1,"breadboard":1,"led":1,"resistor":1},"The LED blinks. The Serial Monitor shows a line for every change.",
 ["Pin 13 → resistor → LED anode, LED cathode → GND.","Sit down at a computer, open Code Studio and choose the board in the list.","digitalWrite(13, HIGH); delay(500); digitalWrite(13, LOW); delay(500);","Serial.begin(9600) belongs in setup(), Serial.println(\"...\") in loop()."],150,60,
 [RUN,("Pin 13 toggles 0.5 to 6 times per second","toggle_rate(13) >= 0.5 and toggle_rate(13) <= 6.0",L),("The LED at pin 13 lights in the rhythm","pin_high(13) and lit('led') >= 1",L),("The LED goes dark in between","not pin_high(13) and lit('led', 0.02) == 0",{"after":2,"latch":True}),("At least 4 lines in the serial output","serial_lines() >= 4")],
 [("Pin current at most 20 mA","led_peak_ma() <= 20.5",20,"An I/O pin of the Uno delivers 20 mA permanently, 40 mA is the absolute limit."),NOF],
 "digitalWrite() changes the output stage of the pin between 5 V and 0 V. The circuit solver then calculates the LED current from this voltage, so a wrong resistor or a missing GND wire shows immediately.",
 sol={"parts":{"BB1":BB,"U1":UNO}|LEDP,"wires":[["U1.13","BB1.a10","yellow"],["BB1.a15","U1.GND","black"]],"programs":{"U1":prg("01_blink.ino",replace={"delay(1000)":"delay(500)"})},"steps":[["wait",11]]})
m(3,"l3_button","Read a push button","graded","adv_a",
 "An open input has no defined level. A pull-up resistor gives it one. The Uno has such resistors built in.",
 "The LED on any pin must light while the button is pressed. The program has to read the button through an input pin.",
 {"arduino_uno":1,"breadboard":1,"led":1,"resistor":1,"push_button":1},"Pressed: LED on. Released: LED off.",
 ["Button between an input pin and GND, pinMode(pin, INPUT_PULLUP).","With a pull-up the logic is inverted: pressed means LOW.","Do not wire the button into the LED circuit. The program is supposed to decide."],150,60,
 [RUN,("Pressed: LED on","pressed('push_button') and lit('led') >= 1",L),("Released: LED off","not pressed('push_button') and lit('led', 0.02) == 0",{"after":1,"latch":True}),("The button is not part of the LED circuit","not connected('push_button', 'A1', 'led', 'A') and not connected('push_button', 'B1', 'led', 'A') and not connected('push_button', 'A1', 'resistor', '1') and not connected('push_button', 'B1', 'resistor', '1') and not connected('push_button', 'A1', 'resistor', '2') and not connected('push_button', 'B1', 'resistor', '2')")],
 [("Pin current at most 20 mA","led_peak_ma() <= 20.5",15,"Use at least 180 Ω for a red LED at 5 V."),NOF],
 "The internal pull-up of about 35 kΩ holds the input at 5 V. The pressed button connects it to GND, and digitalRead() returns LOW.",
 sol={"parts":{"BB1":BB,"U1":UNO,"S1":{"type":"push_button","hole":"e28"}}|LEDP,"wires":[["U1.13","BB1.a10","yellow"],["BB1.a15","U1.GND","black"],["U1.2","BB1.a28","blue"],["BB1.a30","U1.GND2","black"]],"programs":{"U1":prg("02_button.ino")},"steps":[["wait",1],["press","S1",1],["wait",2]]})
m(3,"l3_buzzer","Control a buzzer","graded","adv_a",
 "Acoustic signals reach people who are not looking at the display.",
 "Let the program switch a buzzer on and off again and again.",{"arduino_uno":1,"breadboard":1,"buzzer":1},"Short tones with pauses.",
 ["Buzzer between an output pin and GND.","tone(pin, 440) starts a tone, noTone(pin) ends it.","An active buzzer has its own oscillator and only needs digitalWrite()."],130,50,
 [RUN,("The buzzer sounds","buzzing()",L),("Then it is silent","not buzzing()",{"after":1,"latch":True}),("It sounds again","buzzing()",{"after":2,"latch":True})],[NOF],
 "tone() produces a square wave with a hardware timer while the program continues. The membrane of a passive buzzer follows this frequency.",
 sol={"parts":{"BB1":BB,"U1":UNO,"BZ1":{"type":"buzzer","hole":"c10","params":{"type":"Passive"}}},"wires":[["U1.8","BB1.a10","yellow"],["BB1.a13","U1.GND","black"]],"programs":{"U1":prg("03_melody.ino")},"steps":[["wait",4]]})
m(3,"l3_servo","Operate a servo","graded","adv_b",
 "Servos position flaps, locks and robot arms. The pulse width of the control signal gives the angle.",
 "Turn a potentiometer to move the servo over its range: below 20 degrees at one end, above 160 degrees at the other.",{"arduino_uno":1,"breadboard":1,"servo":1,"potentiometer":1},"The servo arm follows the knob.",
 ["Servo: GND, 5V and a signal pin, for example 9.","Potentiometer: ends at 5V and GND, wiper at A0.","map(analogRead(A0), 0, 1023, 0, 180) converts the reading into an angle."],160,60,
 [RUN,("Servo above 160 degrees","servo_angle() > 160.0",L),("Servo below 20 degrees","servo_angle() >= 0.0 and servo_angle() < 20.0",L),("The angle follows the potentiometer","absf(servo_angle() - 90.0) < 25.0 and absf(knob('potentiometer') - 0.5) < 0.1",{"after":1,"latch":True})],[NOF],
 "The servo receives a pulse of 0.5 to 2.4 ms every 20 ms. Its electronics compare the pulse with the position of an internal potentiometer and drive the motor until both match.",
 sol={"parts":{"BB1":BB,"U1":UNO,"M1":{"type":"servo","at":[250,-80]},"RV1":{"type":"potentiometer","hole":"c20","params":{"ohms":10000.0}}},"wires":[["U1.5V","BB1.tp1","red"],["U1.GND","BB1.tn1","black"],["M1.VCC","BB1.tp5","red"],["M1.GND","BB1.tn5","black"],["M1.SIG","U1.9","orange"],["BB1.a20","BB1.tn16","black"],["BB1.a24","BB1.tp20","red"],["BB1.a22","U1.A0","green"]],"programs":{"U1":prg("04_servo_knob.ino")},
  "steps":[["ctl","RV1","pos",1.0],["wait",3],["ctl","RV1","pos",0.0],["wait",3],["ctl","RV1","pos",0.5],["wait",3]]})
m(3,"l3_analog","Read an analog sensor","graded","adv_b",
 "The analog-to-digital converter turns a voltage between 0 and 5 V into a number between 0 and 1023.",
 "Use the light dependent resistor in a voltage divider. The LED must light when it gets dark and go out in bright light. Print the readings.",{"arduino_uno":1,"breadboard":1,"ldr":1,"resistor":2,"led":1},"A flashlight on the sensor switches the LED off. Darkness switches it on.",
 ["LDR and a 10 kΩ resistor in series between 5V and GND. The middle goes to an analog pin.","In the environment tab you can change the light level, or use the flashlight.","Print the raw value first and then choose the threshold."],170,70,
 [RUN,("Dark (below 20 lx): LED on","env('light') < 20.0 and lit('led') >= 1",L),("Bright (above 800 lx): LED off","env('light') > 800.0 and lit('led', 0.02) == 0",L),("Readings in the serial output","serial_lines() >= 5")],[("The LDR is part of a voltage divider","connected('ldr', '1', 'resistor', '1') or connected('ldr', '1', 'resistor', '2') or connected('ldr', '2', 'resistor', '1') or connected('ldr', '2', 'resistor', '2')",15,""),NOF],
 "The resistance of an LDR falls from about 1 MΩ in the dark to a few hundred ohms in bright light. The divider turns this into a voltage the converter can read.",
 sol={"parts":{"BB1":BB,"U1":UNO,"LDR1":{"type":"ldr","hole":"c25"},"R2":{"type":"resistor","hole":"b26","params":{"ohms":10000.0}}}|LEDP,"wires":[["U1.9","BB1.a10","yellow"],["BB1.a15","U1.GND","black"],["U1.5V","BB1.a25","red"],["BB1.a26","U1.A0","green"],["BB1.a30","U1.GND2","black"]],
  "programs":{"U1":prg("05_dimmer.ino",replace={"analogWrite(ledPin, raw / 4);":"digitalWrite(ledPin, raw < 300 ? HIGH : LOW);"})},"steps":[["env","light",5.0],["wait",2],["env","light",1200.0],["wait",2]]})
m(3,"l3_lcd","Digital thermometer","graded","adv_b",
 "A measuring device needs a display. The I2C bus drives it with only two signal wires.",
 "Read a DHT22 and show the temperature with its unit on the LCD or the OLED display.",{"arduino_uno":1,"dht22":1,"lcd1602":1},"The display shows the temperature of the sensor, refreshed every few seconds.",
 ["I2C on the Uno: SDA = A4, SCL = A5.","The DHT22 allows one reading every two seconds.","lcd.print(t, 1) prints one decimal place."],180,70,
 [RUN,("The display shows the measured temperature","str(int(env('temperature'))) in display_text() or str(int(env('temperature') + 0.6)) in display_text()",{"hold":2.0})],[("The unit is on the display","'C' in display_text()",10,"A number without a unit is not a measurement result."),NOF],
 "The sensor sends 40 bits with a checksum over a single wire. The library decodes them and returns NaN if the timing or the checksum is wrong.",
 sol={"parts":{"U1":UNO,"S1":{"type":"dht22","at":[100,-60]},"LCD1":{"type":"lcd1602","at":[250,80]}},"wires":[["U1.5V","S1.VCC","red"],["U1.GND","S1.GND","black"],["S1.DATA","U1.7","green"],["U1.5V","LCD1.VCC","red"],["U1.GND2","LCD1.GND","black"],["LCD1.SDA","U1.A4","blue"],["LCD1.SCL","U1.A5","yellow"]],"programs":{"U1":prg("06_lcd_thermometer.ino")},"steps":[["wait",9]]})
m(3,"l3_distance","Parking sensor","graded","adv_a",
 "Ultrasonic sensors measure the travel time of a sound pulse. Sound needs 29 µs for one centimetre.",
 "Build a parking aid: the buzzer or the LED warns when an obstacle is closer than 20 cm and is off when it is farther than 40 cm.",{"arduino_uno":1,"breadboard":1,"hcsr04":1,"led":1,"resistor":1},"Move the target block in front of the sensor and watch the warning.",
 ["TRIG is an output, ECHO an input. The sensor needs 5 V.","distance = time · 0.0343 / 2, because the sound travels there and back.","The example 07_distance.ino measures already. Add the warning."],180,70,
 [RUN,("Warning below 20 cm","env('distance') < 20.0 and (lit('led') >= 1 or buzzing())",L),("No warning above 40 cm","env('distance') > 40.0 and lit('led', 0.02) == 0 and not buzzing()",L)],[NOF],
 "The sensor sends 8 pulses at 40 kHz and holds ECHO high until the echo arrives. pulseIn() measures this time in microseconds.",
 sol={"parts":{"BB1":BB,"U1":UNO,"S1":{"type":"hcsr04","at":[200,-100]}}|LEDP,"wires":[["U1.13","BB1.a10","yellow"],["BB1.a15","U1.GND","black"],["U1.5V","S1.VCC","red"],["U1.GND2","S1.GND","black"],["U1.9","S1.TRIG","blue"],["S1.ECHO","U1.10","green"]],
  "programs":{"U1":prg("07_distance.ino",replace={"  Serial.begin(9600);":"  Serial.begin(9600); pinMode(13, OUTPUT);","  delay(200);":"  digitalWrite(13, cm > 0 && cm < 30 ? HIGH : LOW);\n  delay(200);"})},"steps":[["env","distance",10.0],["wait",2],["env","distance",90.0],["wait",2]]})
m(3,"l3_python","MicroPython on the ESP32","guided","iot_a",
 "The ESP32 also runs MicroPython. The program is stored as text and executed by an interpreter on the board.",
 "Let an LED on the ESP32 blink with a MicroPython program and print a counter.",{"esp32":1,"breadboard":1,"led":1,"resistor":1},"The LED blinks, the counter runs in the Serial Monitor at 115200 baud.",
 ["Create a new file with the ending .py in Code Studio.","from machine import Pin, then led = Pin(2, Pin.OUT).","The pins of the ESP32 work with 3.3 V."],160,60,
 [("The program runs on the ESP32","program_running('esp32') and program_is_python('esp32')"),("The LED lights","lit('led') >= 1",L),("The LED is dark in between","lit('led', 0.02) == 0",{"after":1,"latch":True}),("At least 3 lines in the serial output","serial_lines('esp32') >= 3")],[NOF],
 "Indentation replaces the braces of C. The endless loop while True: plays the role of loop().",
 sol={"parts":{"BB1":BB,"U1":{"type":"esp32","at":[-260,60]},"R1":{"type":"resistor","hole":"c10","params":{"ohms":100.0}},"D1":{"type":"led","hole":"d14"}},"wires":[["U1.IO2","BB1.a10","yellow"],["BB1.a15","U1.GND","black"]],"programs":{"U1":prg("08_blink_esp32.py")},"steps":[["wait",6]]})
HB={"parts":{"BB1":BB,"U1":UNO,"DMM1":DMM}|LEDP,"wires":[["U1.13","BB1.a10","yellow"],["BB1.a15","U1.GND","black"]],"programs":{"U1":"missions/heartbeat.ino"}}
m(3,"l3_trouble","The heartbeat lamp is dead","trouble","adv_b",
 "The heartbeat lamp of a test rack stopped blinking after a service visit. The fault can be in the program or in the wiring.",
 "Find out why and repair it. The source code is stored on the board and can be read back in Code Studio.",{"multimeter":1,"oscilloscope":1},"The LED blinks again.",[],200,80,
 [RUN,("Pin 13 toggles","toggle_rate(13) >= 1.0",L),("The LED lights in the rhythm","pin_high(13) and lit('led') >= 1",L),("The LED goes dark in between","not pin_high(13) and lit('led', 0.02) == 0",{"after":2,"latch":True})],[("No component destroyed","destroyed() == 0",20,""),NOF],"",setup=HB,
 faults=[{"op":"source","id":"U1","find":"ledPin = 13","put":"ledPin = 12","hints":["Does the program run? Look at the Serial Monitor.","Measure the voltage at pin 13. Then compare the pin number in the program with the wiring.","The program switches pin 12, the LED is connected to pin 13."],"explain":"The program was fine for itself, and the circuit too. Only the agreement between both was missing. A named constant at the top makes such a mismatch easy to see."},
  {"op":"source_draft","id":"U1","find":"Serial.begin(9600);","put":"Serial.begin(9600)","hints":["The board does nothing at all. Try to upload the program again.","Read the first error message. The compiler often reports the line after the real mistake.","A semicolon is missing behind Serial.begin(9600)."],"explain":"The technician left a draft that does not compile, so the board had no program. The compiler notices the missing semicolon only at the next symbol."},
  {"op":"open","a":"BB1.a15","b":"U1.GND","hints":["The program runs and pin 13 changes. So the fault is in the circuit.","Measure the voltage between the LED cathode and GND of the board.","The wire from the LED cathode to GND is missing."],"explain":"The pin delivered 5 V, but no current could flow back. A missing ground connection is the most frequent wiring mistake with microcontrollers."},
  {"op":"source","id":"U1","find":"pinMode(ledPin, OUTPUT);","put":"pinMode(ledPin, INPUT);","hints":["Pin 13 reaches a voltage, but the LED gets almost no current.","Compare the pin mode in setup() with what the pin has to do.","pinMode must be OUTPUT."],"explain":"In INPUT mode digitalWrite(HIGH) only switches on the pull-up resistor of about 35 kΩ. The LED then gets less than 0.1 mA."},
  {"op":"flip","id":"D1","hints":["Program and pin are fine. Check the parts one after the other.","Measure the voltage directly at the LED while the pin is HIGH.","The LED is plugged in the wrong way round."],"explain":"In reverse direction the LED blocks and the full 5 V of the pin lie across it."}],
 sol={"fix":[[["program","U1","res://data/projects/missions/heartbeat.ino"]],[["program","U1","res://data/projects/missions/heartbeat.ino"]],[["wire","BB1.a15","U1.GND"]],[["program","U1","res://data/projects/missions/heartbeat.ino"]],[["flip","D1"]]],"steps":[["wait",7]]})

# ---------------------------------------------------------------- level 4
ESP={"type":"esp32","at":[-260,60]}
m(4,"l4_environment","Environmental monitoring","graded","iot_a",
 "Cold stores, server rooms and laboratories have to record their climate. The sensor node publishes, and any number of subscribers can listen.",
 "Read a DHT22 with an ESP32 and publish temperature and humidity by MQTT to lab/climate/temperature and lab/climate/humidity. Show the temperature as a graph in the IoT Dashboard.",
 {"esp32":1,"dht22":1},"The graph follows the temperature. Warm the sensor with the heat gun to see it react.",
 ["Wi-Fi: ELECTRO-LAB, password electro2026. Broker: broker.local or 192.168.10.10, port 1883.","The example 09_temperature_mqtt.ino is a good start. Change the topic and add the humidity.","Dashboard: Add widget, type Graph, topic lab/climate/temperature."],220,90,
 [("The ESP32 is online","board_online()"),("Temperature is published regularly","published('lab/climate/temperature', 20.0) >= 3"),("Humidity is published regularly","published('lab/climate/humidity', 20.0) >= 3"),
  ("The published temperature matches the sensor (±1.5 °C)","absf(payload('lab/climate/temperature') - env('temperature')) <= 1.5"),("The dashboard shows the temperature","dashboard_shows('lab/climate/temperature')")],
 [("At most one message per second and topic","published('lab/climate/temperature', 20.0) <= 22",15,"The DHT22 has a new value only every two seconds. More messages only load the network."),NOF],
 "The node does not know who is listening. The broker passes each message to all clients whose subscription matches the topic. This decoupling makes MQTT systems easy to extend.",
 sol={"parts":{"U1":ESP,"S1":{"type":"dht22","at":[100,-60]}},"wires":[["U1.3V3","S1.VCC","red"],["U1.GND","S1.GND","black"],["U1.IO4","S1.DATA","green"]],
  "programs":{"U1":prg("09_temperature_mqtt.ino",replace={"home/livingroom/temperature":"lab/climate/temperature","    Serial.print(\"Temperature: \");":"    mqtt.publish(\"lab/climate/humidity\", String(dht.readHumidity(), 1).c_str());\n    Serial.print(\"Temperature: \");"})},
  "steps":[["widget",{"type":"graph","title":"Climate","topic":"lab/climate/temperature","unit":"°C"}],["wait",16]]})
m(4,"l4_light","Smart lighting","graded","iot_a",
 "The lamp is switched by a relay, the relay by the ESP32 and the ESP32 by messages. The state goes back, so that every operator panel shows the truth.",
 "Switch the 12 V lamp from the IoT Dashboard: ON and OFF to home/lamp/set. The ESP32 reports the state to home/lamp/state.",
 {"esp32":1,"relay_module":1,"lamp":1,"bench_psu":1},"The switch in the dashboard operates the lamp.",
 ["Relay module: VCC to VIN (5 V), GND to GND, IN to an output pin.","The input of the module is active LOW.","Lamp circuit: supply + → COM, NO → lamp → supply -.","Dashboard: widget type Switch with the topic home/lamp/set."],240,100,
 [("The ESP32 is online","board_online()"),("The dashboard sent a command","commands('home/lamp/set', 300.0) >= 1",L),("Lamp on after ON","payload_text('home/lamp/set') == 'ON' and lit('lamp', 0.4) >= 1",{"after":1,"latch":True}),("Lamp off after OFF","payload_text('home/lamp/set') == 'OFF' and lit('lamp', 0.05) == 0",{"after":2,"latch":True}),
  ("The state is reported","payload_text('home/lamp/state') == payload_text('home/lamp/set')",{"after":3})],[("Lamp switched by the relay contact","connected('relay_module', 'NO', 'lamp', '1') or connected('relay_module', 'NO', 'lamp', '2') or connected('relay_module', 'COM', 'lamp', '1') or connected('relay_module', 'COM', 'lamp', '2')",10,""),NOF],
 "Command and state are two different topics. The dashboard sends a wish, the device answers with a fact. If the message gets lost, both differ and the fault becomes visible.",
 sol={"parts":{"U1":ESP,"K1":{"type":"relay_module","at":[0,60]},"PS1":PSU,"L1":{"type":"lamp","at":[250,-100]}},"wires":[["U1.VIN","K1.VCC","red"],["U1.GND","K1.GND","black"],["U1.IO26","K1.IN","yellow"],["PS1.+","K1.COM","red"],["K1.NO","L1.1","red"],["L1.2","PS1.-","black"]],"programs":{"U1":prg("11_smart_light.ino")},
  "steps":[["ctl","PS1","volts",12.0],["ctl","PS1","limit",2.0],["ctl","PS1","output",True],["wait",7],["pub","home/lamp/set","ON"],["wait",2],["pub","home/lamp/set","OFF"],["wait",3]]})
m(4,"l4_door","Smart door","graded","iot_b",
 "An access system checks an identity, decides, acts and keeps a record.",
 "Open the door latch (servo to at least 80 degrees) only for a valid RFID card, close it again after a few seconds, and publish every access to home/door/log.",
 {"esp32":1,"rfid_rc522":1,"servo":1},"Card on the reader: the latch opens. Card away: it closes again.",
 ["The RC522 works with 3.3 V. 5 V would destroy it.","SPI: SCK IO18, MISO IO19, MOSI IO23, SDA IO5, RST IO27.","The servo needs the 5 V of the VIN pin.","Place the RFID card object on the reader."],260,110,
 [("The ESP32 is online","board_online()"),("Latch closed without a card","not card_present() and servo_angle() >= 0.0 and servo_angle() < 15.0",L),("Card opens the latch","card_present() and servo_angle() >= 80.0",{"after":1,"latch":True}),("The access is logged","published('home/door/log', 300.0) >= 1",{"after":2,"latch":True}),("Latch closes again","not card_present() and servo_angle() < 15.0",{"after":2,"latch":True})],[("Reader supplied with 3.3 V","pin_v('rfid_rc522', '3V3', 'GND') > 3.0 and pin_v('rfid_rc522', '3V3', 'GND') < 3.6",15,""),NOF],
 "The card has no battery. The field of the reader supplies it, and it answers with its number. A number alone can be copied, so real systems add encryption.",
 sol={"parts":{"U1":ESP,"RF1":{"type":"rfid_rc522","at":[60,-60]},"M1":{"type":"servo","at":[260,60]}},"wires":[["U1.3V3","RF1.3V3","red"],["U1.GND","RF1.GND","black"],["U1.IO5","RF1.SDA","blue"],["U1.IO18","RF1.SCK","yellow"],["U1.IO23","RF1.MOSI","green"],["U1.IO19","RF1.MISO","white"],["U1.IO27","RF1.RST","orange"],["U1.VIN","M1.VCC","red"],["U1.GND2","M1.GND","black"],["U1.IO13","M1.SIG","orange"]],
  "programs":{"U1":prg("12_smart_door.ino")},"steps":[["env","rfid_card",""],["wait",8],["env","rfid_card","DE AD BE EF"],["wait",4],["env","rfid_card",""],["wait",6]]})
m(4,"l4_plant","Automatic plant watering","graded","iot_b",
 "A control loop measures, compares and acts. Two thresholds keep the pump from switching on and off all the time.",
 "Water the plant automatically: pump on below 30 % soil moisture, off above 50 %. Publish the moisture to garden/soil.",
 {"esp32":1,"soil_moisture":1,"relay_module":1,"water_pump":1,"bench_psu":1},"The pump starts in dry soil and stops by itself.",
 ["The sensor delivers 2.8 V in dry and 1.2 V in wet soil. It belongs to an ADC1 pin such as IO34.","The pump needs its own 6 V supply through the relay contact.","Keep the state in a variable. Change it only when a threshold is passed."],260,110,
 [("The ESP32 is online","board_online()"),("Pump runs in dry soil","env('soil') < 30.0 and rpm('water_pump') > 200.0",L),("Moisture reached 50 % and the pump stopped","env('soil') >= 46.0 and rpm('water_pump') < 50.0",{"after":1,"latch":True}),("Moisture is published","published('garden/soil', 30.0) >= 5")],[("Pump stays off between the thresholds","env('soil') > 30.0 and rpm('water_pump') < 50.0",15,"This is the hysteresis."),NOF],
 "The difference between both thresholds is called hysteresis. Without it, sensor noise near a single threshold would switch the relay many times per second.",
 sol={"parts":{"U1":ESP,"S1":{"type":"soil_moisture","at":[60,-60]},"K1":{"type":"relay_module","at":[0,100]},"PS1":PSU,"M1":{"type":"water_pump","at":[260,60]}},"wires":[["U1.3V3","S1.VCC","red"],["U1.GND","S1.GND","black"],["S1.AO","U1.IO34","green"],["U1.VIN","K1.VCC","red"],["U1.GND","K1.GND","black"],["U1.IO26","K1.IN","yellow"],["PS1.+","K1.COM","red"],["K1.NO","M1.+","red"],["M1.-","PS1.-","black"]],
  "programs":{"U1":prg("13_smart_plant.ino",replace={"dryLimit = 35":"dryLimit = 30","wetLimit = 55":"wetLimit = 50"})},"steps":[["ctl","PS1","volts",6.0],["ctl","PS1","limit",2.0],["ctl","PS1","output",True],["soil",15.0],["wait",18]]})
m(4,"l4_motion","Motion security","graded","iot_a",
 "An alarm system must report locally and remotely.",
 "A PIR sensor triggers a buzzer and publishes ALARM to security/motion. When the room is quiet again, it publishes CLEAR.",
 {"esp32":1,"pir":1,"buzzer":1,"breadboard":1},"Movement in front of the sensor: buzzer and message. After the hold time: silence.",
 ["The PIR module needs 5 V, its output delivers 3.3 V.","The detection zone is in front of the bench. Walk through it or use the environment tab.","Publish only when the state changes."],220,90,
 [("The ESP32 is online","board_online()"),("Movement triggers buzzer and message","env('motion') > 0.5 and buzzing() and payload_text('security/motion') == 'ALARM'",L),("Quiet again: buzzer off and CLEAR","env('motion') < 0.5 and not buzzing() and payload_text('security/motion') == 'CLEAR'",{"after":1,"latch":True})],[("Messages only when the state changes","published('security/motion', 30.0) <= 6",15,"A message in every loop pass floods the broker."),NOF],
 "A PIR sensor compares the heat radiation of two zones. Only a change is detected. A person who does not move becomes invisible.",
 sol={"parts":{"BB1":BB,"U1":ESP,"S1":{"type":"pir","at":[100,-120]},"BZ1":{"type":"buzzer","hole":"c10","params":{"type":"Active"}}},"wires":[["U1.VIN","S1.VCC","red"],["U1.GND","S1.GND","black"],["S1.OUT","U1.IO14","green"],["U1.IO25","BB1.a10","yellow"],["BB1.a13","U1.GND2","black"]],"programs":{"U1":prg("14_motion_security.ino")},"steps":[["env","motion",0.0],["wait",8],["env","motion",1.0],["wait",3],["env","motion",0.0],["wait",8]]})
IW={"X1":{"type":"supply_1ph","at":[-650,-400]},"Q1":{"type":"mcb1","at":[-480,-400],"params":{"amps":10.0}}}
m(4,"l4_wiring","Lighting circuit (virtual 230 V)","graded","install_a",
 "House installation follows fixed rules: the breaker protects the cable, the switch interrupts the line conductor and never the neutral. This wall is a simulation. Real mains work is reserved for qualified electricians.",
 "Wire a lamp circuit: single-phase supply, circuit breaker, switch, lamp.",{"supply_1ph":1,"mcb1":1,"wall_switch":1,"lamp_230":1},"The switch turns the lamp on and off.",
 ["L → breaker → switch → lamp → N.","The breaker and the supply have to be switched on.","The neutral conductor goes straight to the lamp."],160,60,
 [("Neutral goes directly to the lamp","connected('supply_1ph', 'N', 'lamp_230', '1') or connected('supply_1ph', 'N', 'lamp_230', '2')"),("The breaker protects the circuit","(connected('supply_1ph', 'L', 'mcb1', '1') or connected('supply_1ph', 'L', 'mcb1', '2')) and not connected('supply_1ph', 'L', 'wall_switch', '1') and not connected('supply_1ph', 'L', 'wall_switch', '2')"),
  ("Lamp on","lit('lamp_230', 0.4) >= 1 and control('wall_switch', 'on')",L),("Lamp off","lit('lamp_230', 0.05) == 0 and not control('wall_switch', 'on') and is_on('mcb1')",{"after":2,"latch":True})],[("Breaker of at most 16 A","param('mcb1', 'amps') <= 16.0",15,"1.5 mm² lighting cable is protected with 10 or 16 A."),NOF],
 "If the switch were in the neutral conductor, the lamp would be dark but its contacts would still carry 230 V against earth. That is why the line conductor is switched.",
 sol={"parts":IW|{"S1":{"type":"wall_switch","at":[-200,0]},"L1":{"type":"lamp_230","at":[200,-300]}},"wires":[["X1.L","Q1.1","red"],["Q1.2","S1.1","red"],["S1.2","L1.1","orange"],["L1.2","X1.N","blue"]],"steps":[["ctl","X1","power",True],["ctl","Q1","on",True],["wait",0.5],["ctl","S1","on",True],["wait",2],["ctl","S1","on",False],["wait",2]]})
m(4,"l4_twoway","Two-way switching (virtual 230 V)","graded","install_a",
 "In a corridor the light has to be operated from both ends. This wall is a simulation. Real mains work is reserved for qualified electricians.",
 "Wire a lamp with two two-way switches, so that each switch can change the state of the lamp.",{"supply_1ph":1,"mcb1":1,"wall_switch_2way":2,"lamp_230":1},"Each switch turns the lamp on or off, whatever the position of the other one.",
 ["Both switches are connected by two travellers: L1 to L1 and L2 to L2.","COM of the first switch gets the line conductor, COM of the second goes to the lamp."],180,70,
 [("Two travellers between the switches","travellers() >= 2"),("Lamp on","lit('lamp_230', 0.4) >= 1",L),("Switched off at one switch","lit('lamp_230', 0.05) == 0 and switches_on() == 1",{"after":1,"latch":True}),("Switched on again at the other switch","lit('lamp_230', 0.4) >= 1 and (switches_on() == 0 or switches_on() == 2)",{"after":2,"latch":True})],[NOF],
 "The lamp is on when both switches are connected to the same traveller. Every single operation changes that.",
 sol={"parts":IW|{"S1":{"type":"wall_switch_2way","at":[-300,0]},"S2":{"type":"wall_switch_2way","at":[100,0]},"L1":{"type":"lamp_230","at":[300,-300]}},"wires":[["X1.L","Q1.1","red"],["Q1.2","S1.COM","red"],["S1.L1","S2.L1","orange"],["S1.L2","S2.L2","yellow"],["S2.COM","L1.1","red"],["L1.2","X1.N","blue"]],
  "steps":[["ctl","X1","power",True],["ctl","Q1","on",True],["wait",2],["ctl","S1","on",True],["wait",2],["ctl","S2","on",True],["wait",2]]})
RN={"parts":{"U1":ESP,"S1":{"type":"dht22","at":[100,-60]},"DMM1":DMM},"wires":[["U1.3V3","S1.VCC","red"],["U1.GND","S1.GND","black"],["U1.IO4","S1.DATA","green"]],"programs":{"U1":"missions/room_node.ino"}}
RNF="res://data/projects/missions/room_node.ino"
m(4,"l4_trouble","The silent sensor node","trouble","iot_b",
 "The room node sent its temperature to lab/room/temperature for months. Since this morning nothing arrives.",
 "Find the fault with the Serial Monitor, the Network Manager and the multimeter and bring the node back.",{"multimeter":1},"Temperatures arrive on lab/room/temperature again.",[],280,120,
 [("The ESP32 is online","board_online()"),("Temperature arrives on lab/room/temperature","published('lab/room/temperature', 12.0) >= 3"),("The value is plausible","absf(payload('lab/room/temperature') - env('temperature')) <= 2.0")],[("No component destroyed","destroyed() == 0",20,"")],"",setup=RN,
 faults=[{"op":"source","id":"U1","find":"ELECTRO-LAB","put":"ELECTRO-LABS","hints":["Read the serial output at 115200 baud.","Compare the network name in the program with the list in the Network Manager.","The SSID in the program has one letter too many."],"explain":"An unknown SSID looks to the ESP32 like a router that is out of range: WiFi.status() returns WL_NO_SSID_AVAIL (1)."},
  {"op":"source","id":"U1","find":"electro2026","put":"electro2025","hints":["The node finds the network but does not get in.","The network log records rejected stations.","The password in the program is outdated."],"explain":"Router and program must use the same password. The log of the router showed the rejected station."},
  {"op":"source","id":"U1","find":"lab/room/temperature\";","put":"lab/room/#\";","hints":["Wi-Fi and MQTT are connected. What does the node say about publishing?","The characters + and # have a special meaning in MQTT.","The topic of the program contains a wildcard. Publish to lab/room/temperature."],"explain":"Wildcards are only allowed in subscriptions. A message needs exactly one address, so the client refuses to send it."},
  {"op":"move","a":"U1.IO4","b":"S1.DATA","to":"S1.GND","hints":["The node is online but reports a sensor error.","Check the three wires of the DHT22.","The data wire is plugged into GND instead of DATA."],"explain":"Without a data signal the library gets no answer and returns NaN. The program reported this correctly as a sensor error."},
  {"op":"network","what":"broker","value":False,"hints":["Wi-Fi works, MQTT does not. Read the error number.","Error -2 means that no connection to the server is possible. Look at the broker in the Network Manager.","The broker service is stopped. Start it again."],"explain":"The node was innocent. The central service was stopped, so all nodes were affected. When everything fails at the same time, look for the common cause first."}],
 sol={"fix":[[["program","U1",RNF]],[["program","U1",RNF]],[["program","U1",RNF]],[["unwire","U1.IO4","S1.GND"],["wire","U1.IO4","S1.DATA"]],[["net","broker",True]]],"steps":[["wait",20]]})

# ---------------------------------------------------------------- level 5
def at(t,x,z,**p): return {"type":t,"at":[x,z]}|({"params":p} if p else {})
MAIN={"X1":at("supply_3ph",-540,-330),"Q1":at("mcb3",-430,-330),"Q2":at("mcb1",-370,-330,amps=4.0),"G1":at("psu24",-300,-330)}
PWR=[["X1.L1","Q1.1","red"],["X1.L2","Q1.3","red"],["X1.L3","Q1.5","red"],["X1.L1","Q2.1","red"],["Q2.2","G1.L","red"],["X1.N","G1.N","blue"]]
def mot(k="K1"): return [["Q1.2",k+".1","black"],["Q1.4",k+".3","black"],["Q1.6",k+".5","black"],[k+".2","F1.1","black"],[k+".4","F1.3","black"],[k+".6","F1.5","black"]]
MO=[["F1.2","M1.U","black"],["F1.4","M1.V","black"],["F1.6","M1.W","black"],["X1.PE","M1.PE","green"]]
OPS={"S1":at("pb_start",-480,330),"S2":at("pb_stop",-400,330),"S3":at("estop",-310,330)}
CORE=MAIN|{"K1":at("contactor",-430,0),"F1":at("overload_relay",-200,0),"M1":at("motor3",380,330),"H1":at("pilot_lamp",-220,330)}|OPS
CTRL=[["G1.+V","S3.11","red"],["S3.12","F1.95","red"],["F1.96","S2.11","red"],["S2.12","S1.13","red"],["S1.14","K1.A1","orange"],["K1.A2","G1.-V","blue"],["K1.13","S1.13","orange"],["K1.14","S1.14","orange"],["H1.X1","K1.A1","orange"],["H1.X2","K1.A2","blue"]]
ON=[["ctl","Q1","on",True],["ctl","Q2","on",True],["ctl","X1","power",True],["wait",1]]
VN="This cabinet is a simulation. Real work on three-phase systems is reserved for qualified electricians."
SAFE5=("No component destroyed","destroyed() == 0",10,"")
m(5,"l5_starter","Motor starter with seal-in","graded","ind_a",
 "Direct starters drive pumps, fans and conveyors all over the world. The control circuit works with 24 V, the motor with 400 V. "+VN,
 "Build a motor starter: breaker, contactor, overload relay and motor in the power circuit. START, STOP and emergency stop in the control circuit. The contactor must hold itself.",
 {"supply_3ph":1,"mcb3":1,"mcb1":1,"psu24":1,"contactor":1,"overload_relay":1,"motor3":1,"pb_start":1,"pb_stop":1,"estop":1},"START switches the motor on permanently. STOP and the emergency stop switch it off.",
 ["Power circuit: X1 → Q1 → K1 → F1 → M1, three conductors plus PE.","Control circuit: +24 V → emergency stop (NC) → overload 95-96 → STOP (NC) → START (NO) → A1, A2 → 0 V.","Seal-in: contact 13-14 of the contactor parallel to the START button.","Releasing the emergency stop must not start the motor."],320,140,
 [("Motor runs after START is released","rpm('motor3') > 1300.0 and not pressed('pb_start')",{"latch":True,"hold":1.0}),("STOP switches it off","rpm('motor3') < 200.0 and not is_on('contactor') and not estop_latched() and not pressed('pb_stop')",{"after":0,"latch":True}),
  ("Started again","rpm('motor3') > 1300.0",{"after":1,"latch":True}),("The emergency stop switches it off","estop_latched() and not is_on('contactor')",{"after":2,"latch":True,"hold":0.5}),("No restart after the release","not estop_latched() and not is_on('contactor') and rpm('motor3') < 400.0",{"after":3,"latch":True,"hold":1.0})],
 [("Overload contact 95-96 in the control circuit","connected('overload_relay', '95', 'estop', '12') or connected('overload_relay', '96', 'estop', '11') or connected('overload_relay', '96', 'pb_stop', '11') or connected('overload_relay', '95', 'pb_stop', '12') or connected('overload_relay', '96', 'pb_start', '13') or connected('overload_relay', '95', 'psu24', '+V') or connected('overload_relay', '96', 'contactor', 'A1')",15,"An overload relay does not interrupt the motor current itself. Its contact has to switch off the contactor."),("Protective earth at the motor","connected('supply_3ph', 'PE', 'motor3', 'PE')",10,""),SAFE5],
 "The contactor keeps itself energised through its auxiliary contact. Every interruption drops it: STOP, overload, emergency stop or a power failure. After a power failure the motor therefore stays off, which is an important safety property.",
 sol={"parts":CORE,"wires":PWR+mot()+MO+CTRL,"steps":ON+[["press","S1",0.3],["wait",3],["press","S2",0.3],["wait",5],["press","S1",0.3],["wait",3],["ctl","S3","latched",True],["wait",4],["ctl","S3","latched",False],["wait",3]]})
PLCP=MAIN|{"A1":at("plc",-120,-330),"K1":at("contactor",-430,0),"F1":at("overload_relay",-200,0),"M1":at("motor3",380,330),"H1":at("pilot_lamp",-220,330),"H2":at("pilot_lamp",-150,330,color="red")}|OPS
PLCW=[["G1.+V","A1.24V","red"],["G1.-V","A1.0V","blue"],["G1.-V","A1.1M","blue"],["G1.+V","S1.13","red"],["S1.14","A1.I0","orange"],["G1.+V","S2.11","red"],["S2.12","A1.I1","orange"],["G1.+V","S3.11","red"],["S3.12","A1.I2","orange"],["G1.+V","S3.21","red"],["S3.22","F1.95","red"],["F1.96","A1.1L","red"],["A1.Q0","K1.A1","orange"],["K1.A2","G1.-V","blue"],["A1.Q1","H2.X1","orange"],["H2.X2","G1.-V","blue"],["K1.13","G1.+V","red"],["K1.14","H1.X1","orange"],["H1.X2","G1.-V","blue"]]
m(5,"l5_plc","Start/stop control with a PLC","graded","ind_a",
 "A PLC replaces the wiring logic with a program. Safety functions stay hard-wired: the emergency stop must work even if the program hangs. "+VN,
 "Control the motor with a PLC: START on I0, STOP on I1, emergency stop on I2, contactor on Q0. A second contact of the emergency stop interrupts the supply of the outputs.",
 {"supply_3ph":1,"mcb3":1,"mcb1":1,"psu24":1,"plc":1,"contactor":1,"overload_relay":1,"motor3":1,"pb_start":1,"pb_stop":1,"estop":1},"The motor obeys START and STOP. The emergency stop has priority.",
 ["Inputs: +24 V → contact → I0. Connect 1M to 0 V.","The outputs are relay contacts between 1L and Q0 to Q2. 1L gets +24 V through the second emergency stop contact.","The PLC Studio contains a start/stop example. STOP is an NC contact, so the program uses a normally open instruction.","After the download the PLC has to be set to RUN."],360,160,
 [("The PLC is in RUN","plc_running()"),("Motor runs after START is released","rpm('motor3') > 1300.0 and plc_out(0) and not pressed('pb_start')",{"latch":True,"hold":1.0}),("STOP switches it off","not plc_out(0) and not is_on('contactor') and not estop_latched()",{"after":1,"latch":True}),
  ("Started again","rpm('motor3') > 1300.0",{"after":2,"latch":True}),("The emergency stop switches it off","estop_latched() and not is_on('contactor')",{"after":3,"latch":True,"hold":0.4}),("No restart after the release","not estop_latched() and not is_on('contactor')",{"after":4,"latch":True,"hold":1.0})],
 [("Emergency stop wired into the output supply 1L","connected('estop', '22', 'plc', '1L') or connected('estop', '21', 'plc', '1L') or connected('overload_relay', '96', 'plc', '1L') or connected('overload_relay', '95', 'plc', '1L')",20,"A program can fail. The hardware path must not depend on it."),("Protective earth at the motor","connected('supply_3ph', 'PE', 'motor3', 'PE')",10,""),SAFE5],
 "The PLC reads all inputs, solves the rungs from top to bottom and writes the outputs, about sixty times per second. NC contacts for STOP report a broken wire as a stop command. This is called fail-safe.",
 sol={"parts":PLCP,"wires":PWR+mot()+MO+PLCW,"ladders":{"A1":EX+"start_stop.ladder"},"steps":ON+[["ctl","A1","run",True],["wait",1],["press","S1",0.3],["wait",3],["press","S2",0.3],["wait",3],["press","S1",0.3],["wait",3],["ctl","S3","latched",True],["wait",2],["ctl","S3","latched",False],["wait",3]]})
m(5,"l5_reversing","Reversing starter with interlock","graded","ind_a",
 "Swapping two phases reverses a three-phase motor. If both contactors close at the same time, two phases are shorted. "+VN,
 "Build a reversing starter with two contactors. Interlock them electrically with their NC contacts 21-22, so that both can never be on.",
 {"supply_3ph":1,"mcb3":1,"mcb1":1,"psu24":1,"contactor":2,"overload_relay":1,"motor3":1,"pb_start":2,"pb_stop":1,"estop":1},"One START button per direction. The other direction is only possible after STOP.",
 ["Power circuit: K2 lies parallel to K1, but two phases are swapped at its output.","The coil current of K1 passes through contact 21-22 of K2 and vice versa.","Each contactor needs its own seal-in contact."],400,180,
 [("Forward","rpm('motor3') > 1300.0 and motor_dir() > 0 and count_on('contactor') == 1",{"latch":True}),("Standstill after STOP","rpm('motor3') < 100.0 and count_on('contactor') == 0",{"after":0,"latch":True}),("Reverse","rpm('motor3') > 1300.0 and motor_dir() < 0 and count_on('contactor') == 1",{"after":1,"latch":True}),
  ("Interlock contacts in both coil circuits","interlocked()")],[("Protective earth at the motor","connected('supply_3ph', 'PE', 'motor3', 'PE')",10,""),SAFE5,NOF],
 "The NC contact of the running contactor interrupts the coil circuit of the other one. Real panels add a mechanical interlock, because a welded contact could otherwise defeat the electrical one.",
 sol={"parts":MAIN|{"K1":at("contactor",-430,0),"K2":at("contactor",-330,0),"F1":at("overload_relay",-200,0),"M1":at("motor3",380,330),"S4":at("pb_start",-230,330)}|OPS,
  "wires":PWR+mot("K1")+[["K1.1","K2.1","black"],["K1.3","K2.3","black"],["K1.5","K2.5","black"],["K2.2","F1.5","black"],["K2.4","F1.3","black"],["K2.6","F1.1","black"]]+MO+[["G1.+V","S3.11","red"],["S3.12","F1.95","red"],["F1.96","S2.11","red"],["S2.12","S1.13","red"],["S2.12","S4.13","red"],["S1.14","K2.21","orange"],["K2.22","K1.A1","orange"],["S4.14","K1.21","orange"],["K1.22","K2.A1","orange"],["K1.A2","G1.-V","blue"],["K2.A2","G1.-V","blue"],["K1.13","S1.13","orange"],["K1.14","S1.14","orange"],["K2.13","S4.13","orange"],["K2.14","S4.14","orange"]],
  "steps":ON+[["press","S1",0.3],["wait",3],["press","S2",0.3],["wait",8],["press","S4",0.3],["wait",4]]})
m(5,"l5_panel","Industrial automation panel","graded","ind_a",
 "A conveyor transports parts to a packing station. After three parts the box is full. "+VN,
 "Build the panel for the conveyor: START and STOP buttons, emergency stop, a proximity sensor on I3 that counts the parts, the motor on Q0 and a lamp on Q1. The belt stops by itself after three parts and the lamp reports the full box.",
 {"supply_3ph":1,"mcb3":1,"mcb1":1,"psu24":1,"plc":1,"contactor":1,"overload_relay":1,"motor3":1,"pb_start":1,"pb_stop":1,"estop":1,"prox_sensor":1,"pilot_lamp":2},"START → belt runs → three parts → belt stops and the lamp lights.",
 ["The proximity sensor is a PNP type: brown to +24 V, blue to 0 V, black to the input.","A counter (CTU) with preset 3 counts rising edges.","The counter contact as NC in the motor rung stops the belt. START resets the counter with RES.","You can simulate parts with the environment tab: Work-piece at sensor."],420,200,
 [("The PLC is in RUN","plc_running()"),("The belt runs after START","rpm('motor3') > 1300.0 and plc_out(0)",{"latch":True}),("Parts passed the sensor while it was running","env('part') > 0.5 and plc_out(0)",{"after":1,"latch":True}),("After three parts the belt stops and the lamp lights","not plc_out(0) and plc_out(1) and lit('pilot_lamp') >= 1 and plc_count(3)",{"after":2,"latch":True,"hold":0.5})],
 [("Emergency stop wired into the output supply 1L","connected('estop', '22', 'plc', '1L') or connected('estop', '21', 'plc', '1L') or connected('overload_relay', '96', 'plc', '1L') or connected('overload_relay', '95', 'plc', '1L')",20,"A program can fail. The hardware path must not depend on it."),("Protective earth at the motor","connected('supply_3ph', 'PE', 'motor3', 'PE')",10,""),SAFE5],
 "The counter reacts to the change from 0 to 1. A part that stands in front of the sensor for a long time is therefore counted only once.",
 sol={"parts":PLCP|{"B1":at("prox_sensor",100,330)},"wires":PWR+mot()+MO+PLCW+[["G1.+V","B1.BN","red"],["B1.BU","G1.-V","blue"],["B1.BK","A1.I3","yellow"]],"ladders":{"A1":EX+"conveyor_counter.ladder"},
  "steps":ON+[["ctl","A1","run",True],["env","part",0.0],["wait",1],["press","S1",0.3],["wait",3]]+[["env","part",1.0],["wait",0.6],["env","part",0.0],["wait",0.6]]*3+[["wait",2]]})
m(5,"l5_trouble_starter","The motor stops when you let go","trouble","ind_a",
 "Service call: a motor starter does not work as it should. It is up to you to find out what is wrong. "+VN,
 "Find the fault in the starter and repair it. The motor has to keep running after START is released.",{"multimeter":1},"Motor runs permanently after START and stops with STOP.",[],420,200,
 [("Motor runs for 10 seconds after START is released","rpm('motor3') > 1300.0 and not pressed('pb_start')",{"latch":True,"hold":10.0}),("STOP switches it off","not is_on('contactor') and not estop_latched() and rpm('motor3') < 400.0",{"after":0,"latch":True})],[SAFE5,NOF],"",
 setup={"parts":CORE|{"DMM1":at("multimeter",200,0)},"wires":PWR+mot()+MO+CTRL,"controls":{"Q1":{"on":True},"Q2":{"on":True},"X1":{"power":True}}},
 faults=[{"op":"open","a":"K1.14","b":"S1.14","hints":["The motor runs while START is pressed. Which path takes over afterwards?","Check the seal-in path parallel to the START button.","The wire from contact 14 of the contactor to the START button is missing."],"explain":"Without the seal-in the coil only gets current through the pressed button. The contactor drops as soon as it is released."},
  {"op":"move","a":"K1.13","b":"S1.13","to":"S1.14","hints":["The motor runs while START is pressed. Which path takes over afterwards?","The seal-in contact must be parallel to the button. Check both ends.","Both ends of contact 13-14 are connected to S1.14. One belongs to S1.13."],"explain":"A contact with both ends on the same node bridges nothing. Only the comparison with the circuit diagram reveals it."},
  {"op":"open","a":"Q1.6","b":"K1.5","hints":["Listen to the motor and look at its current and speed.","A motor with two phases hums and does not start. Measure all three voltages at the contactor.","The third phase is missing between Q1.6 and K1.5."],"explain":"With two phases there is no rotating field. The motor draws a high current without turning, and the overload relay trips after a few seconds. Single phasing is a frequent cause of burnt motors."},
  {"op":"state","id":"S3","name":"latched","value":True,"hints":["Nothing happens at all. Follow the 24 V through the control circuit.","The voltage ends at the first contact.","The emergency stop is latched. Turn it to release."],"explain":"The simplest cause is often the right one. The chain of NC contacts is checked from the source on: emergency stop, overload, STOP."},
  {"op":"param","id":"F1","name":"amps","value":1.0,"hints":["The motor starts, then switches off after a short time. Which device does that?","Compare the setting of the overload relay with the rated current of the motor.","The overload relay is set to 1.0 A. The motor needs about 3.6 A. Set it and press RESET."],"explain":"The bimetal of the overload relay heats up with the square of the current. It is always set to the rated current of the motor."}],
 sol={"fix":[[["wire","K1.14","S1.14"]],[["unwire","K1.13","S1.14"],["wire","K1.13","S1.13"]],[["wire","Q1.6","K1.5"],["press","F1:reset",0.3]],[["ctl","S3","latched",False]],[["param","F1","amps",3.6],["press","F1:reset",0.3]]],
  "try":[["wait",0.5],["press","S1",0.3],["wait",14]],"steps":[["wait",1],["press","S1",0.3],["wait",14],["press","S2",0.3],["wait",5]]})
m(5,"l5_trouble_plc","The PLC does not do what it should","trouble","ind_a",
 "After a program change the motor control behaves strangely. The wiring diagram is on hand, the last program version is in the PLC. "+VN,
 "Bring the start/stop control back into operation. Use the monitor of the PLC Studio.",{"multimeter":1},"START switches the motor on permanently, STOP switches it off.",[],460,220,
 [("The PLC is in RUN","plc_running()"),("Motor runs after START is released","rpm('motor3') > 1300.0 and not pressed('pb_start')",{"latch":True,"hold":2.0}),("STOP switches it off","not is_on('contactor') and not estop_latched() and rpm('motor3') < 400.0",{"after":1,"latch":True})],[SAFE5,NOF],"",
 setup={"parts":PLCP|{"DMM1":at("multimeter",200,0)},"wires":PWR+mot()+MO+PLCW,"programs":{"A1":"examples/start_stop.ladder"},"controls":{"Q1":{"on":True},"Q2":{"on":True},"X1":{"power":True},"A1":{"run":True}}},
 faults=[{"op":"ladder","id":"A1","rung":0,"cell":"0,1","type":"NC","hints":["Upload the program from the PLC and switch the monitor on.","Which contact interrupts the power flow while no button is pressed?","STOP is an NC contact and delivers 1 at rest. The instruction for I1 must be normally open."],"explain":"The button is already an NC contact. A normally closed instruction inverts it a second time. The rule: draw the instruction for the signal state, not for the type of the button."},
  {"op":"ladder","id":"A1","rung":0,"cell":"0,7","type":"COIL","addr":"Q2","hints":["Which output lamp of the PLC lights when you press START?","Compare the address of the coil with the wiring of the contactor.","The coil writes to Q2, but the contactor is connected to Q0."],"explain":"Program and wiring must use the same address. Because the seal-in contact still used Q0, the output did not hold either."},
  {"op":"open","a":"G1.-V","b":"A1.1M","hints":["Watch the input lamps of the PLC while you press the buttons.","No input reacts, not even STOP. What do all inputs have in common?","The common terminal 1M has no connection to 0 V."],"explain":"Each input is an optocoupler between its terminal and 1M. Without the common return no input current can flow."},
  {"op":"open","a":"A1.Q0","b":"K1.A1","hints":["The output Q0 lights, but the contactor does not pull in.","Measure the voltage at Q0 and at A1 of the contactor.","The wire between Q0 and the coil is missing."],"explain":"The program worked, as the output lamp showed. Halving the search area is quicker than checking every wire: program or wiring, input or output side."}],
 sol={"fix":[[["ladder","A1",EX+"start_stop.ladder"]],[["ladder","A1",EX+"start_stop.ladder"]],[["wire","G1.-V","A1.1M"]],[["wire","A1.Q0","K1.A1"]]],"try":[["wait",0.5],["press","S1",0.3],["wait",3]],"steps":[["wait",1],["press","S1",0.3],["wait",5],["press","S2",0.3],["wait",5]]})

# ---------------------------------------------------------------- level 6
m(6,"l6_smart_home","Smart home","project","iot_a",
 "A customer wants one system for light, climate and security.",
 "Combine at least three functions on one or more ESP32 boards: a lamp controlled by the dashboard (home/lamp/set), temperature on home/climate/temperature and a motion message on home/security/motion.",
 {"esp32":2,"dht22":1,"pir":1,"relay_module":1,"lamp":1,"bench_psu":1},"All three functions work at the same time.",["Start with one function and add the next one when it works.","You may use two ESP32 boards. Each one needs its own MQTT client name.","The dashboard can show all three topics."],600,300,
 [("Temperature is published","published('home/climate/temperature', 20.0) >= 3"),("Lamp on by command","payload_text('home/lamp/set') == 'ON' and lit('lamp', 0.4) >= 1",L),("Lamp off by command","payload_text('home/lamp/set') == 'OFF' and lit('lamp', 0.05) == 0",{"after":1,"latch":True}),("Motion is reported","published('home/security/motion', 300.0) >= 1 and env('motion') > 0.5",L),("The dashboard shows at least two of the topics","int(dashboard_shows('home/climate/temperature')) + int(dashboard_shows('home/lamp/set')) + int(dashboard_shows('home/lamp/state')) + int(dashboard_shows('home/security/motion')) >= 2")],
 [("The temperature is correct","absf(payload('home/climate/temperature') - env('temperature')) <= 1.5",10,""),NOF],"Small independent functions with clear topics can be combined, tested and replaced one by one. This is the idea behind every larger IoT system.",
 sol={"parts":{"U1":ESP,"U2":{"type":"esp32","at":[-260,160]},"S1":{"type":"dht22","at":[100,-60]},"S2":{"type":"pir","at":[180,-120]},"K1":{"type":"relay_module","at":[0,60]},"PS1":PSU,"L1":{"type":"lamp","at":[300,-60]}},
  "wires":[["U1.VIN","K1.VCC","red"],["U1.GND","K1.GND","black"],["U1.IO26","K1.IN","yellow"],["PS1.+","K1.COM","red"],["K1.NO","L1.1","red"],["L1.2","PS1.-","black"],["U2.3V3","S1.VCC","red"],["U2.GND","S1.GND","black"],["U2.IO4","S1.DATA","green"],["U2.VIN","S2.VCC","red"],["U2.GND","S2.GND","black"],["S2.OUT","U2.IO14","green"]],
  "programs":{"U1":prg("11_smart_light.ino"),"U2":prg("09_temperature_mqtt.ino",replace={"home/livingroom/temperature":"home/climate/temperature","  delay(20);":"  static bool last = false;\n  bool now = digitalRead(14) == HIGH;\n  if (now != last) { last = now; mqtt.publish(\"home/security/motion\", now ? \"MOTION\" : \"CLEAR\"); }\n  delay(20);"})},
  "steps":[["env","motion",0.0],["ctl","PS1","volts",12.0],["ctl","PS1","limit",2.0],["ctl","PS1","output",True],["widget",{"type":"graph","title":"T","topic":"home/climate/temperature"}],["widget",{"type":"lamp","title":"L","topic":"home/lamp/state"}],["wait",10],["pub","home/lamp/set","ON"],["wait",2],["pub","home/lamp/set","OFF"],["env","motion",1.0],["wait",6]]})
m(6,"l6_monitoring","Complete IoT monitoring system","project","iot_b",
 "A museum monitors its showcases. A deviation must be noticed before it does any damage.",
 "Build a node that measures temperature, humidity and light, publishes them under museum/hall1/..., raises an alarm on museum/hall1/alarm and at a local buzzer above 30 °C, and report everything on the dashboard with a limit value.",
 {"esp32":1,"dht22":1,"light_sensor":1,"buzzer":1,"breadboard":1},"Normal operation is quiet. When the temperature rises above 30 °C, buzzer and message react.",["Test the alarm with the heat gun or the environment tab.","The alarm topic should carry ON and OFF, so that the end of the alarm is visible as well.","Set the upper limit in the graph widget of the dashboard to 30."],650,320,
 [("Three measured values arrive","published('museum/hall1/temperature', 20.0) >= 3 and published('museum/hall1/humidity', 20.0) >= 3 and published('museum/hall1/light', 20.0) >= 3",L),("Quiet below 30 °C","env('temperature') < 29.0 and not buzzing()",{"after":0,"latch":True}),("Alarm above 30 °C","env('temperature') > 30.5 and buzzing() and payload_text('museum/hall1/alarm') == 'ON'",{"after":1,"latch":True}),("Alarm ends when it is cool again","env('temperature') < 29.0 and not buzzing() and payload_text('museum/hall1/alarm') == 'OFF'",{"after":2,"latch":True}),("The dashboard shows the temperature","dashboard_shows('museum/hall1/temperature')")],
 [("The dashboard has a limit value","dashboard_limit('museum/hall1/temperature')",15,"The dashboard can warn on its own if the node only delivers values."),NOF],"Local and remote alarm complement each other. If the network fails, the buzzer still works.",
 sol={"parts":{"BB1":BB,"U1":ESP,"S1":{"type":"dht22","at":[100,-60]},"S2":{"type":"light_sensor","at":[160,-60]},"BZ1":{"type":"buzzer","hole":"c10","params":{"type":"Active"}}},
  "wires":[["U1.3V3","BB1.tp1","red"],["U1.GND","BB1.tn1","black"],["BB1.tp5","S1.VCC","red"],["BB1.tn5","S1.GND","black"],["U1.IO4","S1.DATA","green"],["BB1.tp8","S2.VCC","red"],["BB1.tn8","S2.GND","black"],["S2.AO","U1.IO34","green"],["U1.IO25","BB1.a10","yellow"],["BB1.a13","BB1.tn12","black"]],
  "programs":{"U1":prg("15_weather_node.ino",replace={"station/%s":"museum/hall1/%s","  dht.begin();":"  dht.begin(); pinMode(25, OUTPUT);","    send(\"temperature\", t);":"    send(\"temperature\", t);\n    static int last = -1;\n    int hot = t > 30.0 ? 1 : 0;\n    digitalWrite(25, hot);\n    if (hot != last) { last = hot; mqtt.publish(\"museum/hall1/alarm\", hot ? \"ON\" : \"OFF\"); }"})},
  "steps":[["widget",{"type":"graph","title":"T","topic":"museum/hall1/temperature","above":30.0}],["env","temperature",24.0],["wait",14],["env","temperature",34.0],["wait",8],["env","temperature",24.0],["wait",9]]})
m(6,"l6_production","Production line controller","project","ind_a",
 "A line must warn before it starts, count its parts and stop safely. "+VN,
 "Program the conveyor with a start warning: after START the lamp on Q1 lights for 3 seconds before the motor on Q0 starts. The proximity sensor on I3 counts the parts, and after three parts the line stops.",
 {"supply_3ph":1,"mcb3":1,"mcb1":1,"psu24":1,"plc":1,"contactor":1,"overload_relay":1,"motor3":1,"pb_start":1,"pb_stop":1,"estop":1,"prox_sensor":1,"pilot_lamp":2},"Warning lamp → belt → three parts → stop.",["Use an internal relay (M0) for the request and a TON timer for the delay.","The counter contact ends the request.","Reset the counter at the next start."],700,350,
 [("The PLC is in RUN","plc_running()"),("Warning lamp before the motor starts","plc_out(1) and not plc_out(0)",{"latch":True,"hold":2.0}),("The motor runs after the warning","plc_out(0) and rpm('motor3') > 1000.0",{"after":1,"latch":True}),("The line stops after three parts","not plc_out(0) and plc_count(3)",{"after":2,"latch":True,"hold":0.5})],
 [("Emergency stop wired into the output supply 1L","connected('estop', '22', 'plc', '1L') or connected('estop', '21', 'plc', '1L') or connected('overload_relay', '96', 'plc', '1L') or connected('overload_relay', '95', 'plc', '1L')",20,""),SAFE5],"Machines that start unexpectedly are dangerous. The warning time gives people the chance to step back or press the emergency stop.",
 sol={"parts":PLCP|{"B1":at("prox_sensor",100,330)},"wires":PWR+mot()+MO+PLCW+[["G1.+V","B1.BN","red"],["B1.BU","G1.-V","blue"],["B1.BK","A1.I3","yellow"]],"ladders":{"A1":"res://tests/fixtures/production.ladder"},
  "steps":ON+[["ctl","A1","run",True],["env","part",0.0],["wait",1],["press","S1",0.3],["wait",7]]+[["env","part",1.0],["wait",0.6],["env","part",0.0],["wait",0.6]]*3+[["wait",2]]})
m(6,"l6_network","Environmental monitoring network","project","iot_b",
 "One sensor shows a point, a network shows a picture. Several nodes report to one broker.",
 "Set up two ESP32 nodes. Node 1 publishes temperature under net/node1/temperature, node 2 publishes gas concentration or rain under net/node2/... Both must be online at the same time and be shown on the dashboard.",
 {"esp32":2,"dht22":1,"gas_mq2":1,"rain_sensor":1,"breadboard":1},"Two independent nodes deliver their values.",["The MQTT client names of the nodes must differ. Otherwise the broker disconnects the older one.","The MQ-2 needs 5 V, and its output can exceed 3.3 V. Use a voltage divider.","A log widget with the topic net/# shows all messages."],700,350,
 [("Two boards are online","boards_online() >= 2"),("Node 1 publishes the temperature","published('net/node1/temperature', 20.0) >= 3"),("Node 2 publishes its value","published('net/node2/+', 20.0) >= 3"),("The temperature is correct","absf(payload('net/node1/temperature') - env('temperature')) <= 1.5"),("The dashboard shows both nodes","dashboard_shows('net/node1/temperature') and dashboard_shows('net/node2/+')")],[("No component destroyed","destroyed() == 0",10,""),NOF],"Every client needs a unique name. The broker uses it to assign the session. Topics with a clear hierarchy (network / node / quantity) make wildcards useful.",
 sol={"parts":{"BB1":BB,"U1":ESP,"U2":{"type":"esp32","at":[-260,160]},"S1":{"type":"dht22","at":[100,-60]},"S2":{"type":"gas_mq2","at":[180,-60]},"R1":{"type":"resistor","hole":"c10","params":{"ohms":10000.0}},"R2":{"type":"resistor","hole":"b14","params":{"ohms":15000.0}}},
  "wires":[["U1.3V3","S1.VCC","red"],["U1.GND","S1.GND","black"],["U1.IO4","S1.DATA","green"],["U2.VIN","S2.VCC","red"],["U2.GND","S2.GND","black"],["S2.AO","BB1.a10","yellow"],["BB1.a14","U2.IO35","green"],["BB1.a18","U2.GND2","black"]],
  "programs":{"U1":prg("09_temperature_mqtt.ino",replace={"home/livingroom/temperature":"net/node1/temperature"}),"U2":prg("15_weather_node.ino",replace={"station/%s":"net/node2/%s"})},
  "steps":[["widget",{"type":"graph","title":"N1","topic":"net/node1/temperature"}],["widget",{"type":"log","title":"All","topic":"net/#"}],["widget",{"type":"value","title":"Gas","topic":"net/node2/gas"}],["wait",16]]})
names={1:"1_fundamentals",2:"2_electronics",3:"3_microcontrollers",4:"4_iot",5:"5_industrial",6:"6_projects"}
for l,ms in OUT.items(): json.dump(ms,open(f'data/missions/{names[l]}.json','w',encoding='utf8',newline='\n'),indent=1,ensure_ascii=False)
json.dump(SOL,open('tests/fixtures/solutions.json','w',encoding='utf8',newline='\n'),indent=1,ensure_ascii=False)
print({l:len(x) for l,x in OUT.items()}, sum(len(x.get('faults',[])) for ms in OUT.values() for x in ms))
