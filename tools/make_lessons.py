"""Writes data/lessons/*.json and the example circuits data/projects/examples/*.circuit.
Run: python tools/make_lessons.py"""
import os; os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import json
def L(id,title,level,pages,*quiz): return dict(id=id,title=title,level=level,pages=pages,quiz=[dict(q=q,options=o,answer=a,why=w) for q,o,a,w in quiz])
out={1:[
L("volt_amp_ohm","Voltage, current and resistance",1,[
"# Voltage, current and resistance\nThree quantities describe every circuit.\n\n| Quantity | Symbol | Unit | Meaning |\n|---|---|---|---|\n| Voltage | U | volt (V) | the drive: the difference between two points |\n| Current | I | ampere (A) | the charge that flows per second |\n| Resistance | R | ohm (Ω) | how strongly a part hinders the current |\n\nA voltage exists **between** two points. A current flows **through** a part. This is why a voltmeter is connected across and an ammeter in series.",
"# Ohm's law\nThe current rises with the voltage and falls with the resistance:\n\n**U = R · I**, **I = U / R**, **R = U / I**\n\nExample: 5 V across 1 kΩ gives 5 V / 1000 Ω = 0.005 A = **5 mA**.\n\n- Double the voltage: double the current.\n- Double the resistance: half the current.\n\n> Pay attention to the prefixes: 1 kΩ = 1000 Ω, 1 mA = 0.001 A.",
"# The closed circuit\nCurrent only flows if there is a complete path from the plus terminal through the load back to the minus terminal.\n\n- **Open circuit:** the path is interrupted. No current flows, and the full voltage appears at the gap.\n- **Short circuit:** the source is bridged almost without resistance. The current becomes as high as the source allows.\n\nA power supply with a current limit protects your circuit from both your mistakes and mine."],
 ("What current flows through 220 Ω at 3.3 V?",["1.5 mA","15 mA","66 mA","0.73 A"],1,"I = 3.3 V / 220 Ω = 0.015 A."),
 ("How is a voltmeter connected?",["In series with the load","Across the two points","Only at the plus terminal"],1,"A voltage always exists between two points."),
 ("What do you measure across an open switch in a circuit with a 9 V battery?",["0 V","4.5 V","9 V"],2,"No current flows, so no voltage drops at the load. The full voltage lies across the gap.")),
L("series_parallel","Series and parallel circuits",1,[
"# Series circuit\nAll parts lie one after the other.\n\n- The **current** is the same everywhere.\n- The **voltages** add up: U = U1 + U2\n- The resistances add up: R = R1 + R2\n\nTwo resistors in series form a **voltage divider**: U2 = U · R2 / (R1 + R2).",
"# Parallel circuit\nAll parts lie between the same two points.\n\n- The **voltage** is the same everywhere.\n- The **currents** add up: I = I1 + I2\n- The total resistance is smaller than the smallest single one: 1/R = 1/R1 + 1/R2\n\nTwo equal resistors in parallel have half the resistance.",
"# The breadboard\nThe holes a to e of one column are connected inside, and so are f to j. The rails at the edge run lengthwise.\n\n- Parts **in series** share one column at one lead.\n- Parts **in parallel** share columns at both leads.\n- Both leads in one column: the part is shorted."],
 ("Two 1 kΩ resistors are connected in parallel. What is the total resistance?",["2 kΩ","1 kΩ","500 Ω"],2,"Two equal resistors in parallel have half the value."),
 ("A divider of 1 kΩ (top) and 2 kΩ (bottom) is connected to 6 V. What is the output voltage?",["2 V","3 V","4 V"],2,"6 V · 2 / (1 + 2) = 4 V."),
 ("Which holes are connected?",["a10 and a11","a10 and e10","e10 and f10"],1,"a to e of one column belong together. The channel separates e and f.")),
L("power_safety","Power, heat and safety",1,[
"# Electrical power\n**P = U · I**, unit watt (W). With Ohm's law also P = I² · R and P = U² / R.\n\nIn a resistor the whole power becomes heat. A 5 V supply with 1 kΩ gives 25 mW, which is harmless. The same 5 V across 10 Ω give 2.5 W. A normal 0.25 W resistor burns.",
"# Protection\n- A **fuse** interrupts the circuit when the current is too high. It protects the wire.\n- The **current limit** of the power supply does the same for your experiments.\n- An **LED** always needs a series resistor: R = (U - UF) / I.\n\nExample for a red LED (UF = 2 V) with 15 mA at 5 V: R = 3 V / 0.015 A = 200 Ω, next value **220 Ω**.",
"# Safe working\n1. Build without supply, check, then switch on.\n2. Start with a low current limit.\n3. Switch off before you change anything.\n4. If it smells or gets hot, switch off first and think afterwards.\n\n> Voltages above 50 V AC or 120 V DC are dangerous to life. The mains installations in this building are simulated for exactly that reason."],
 ("Which power is converted in a 100 Ω resistor at 5 V?",["50 mW","250 mW","500 mW"],1,"P = U² / R = 25 / 100 = 0.25 W."),
 ("Why does an LED need a series resistor?",["To make it brighter","To limit the current","To increase its voltage"],1,"Beyond its forward voltage an LED offers almost no resistance."),
 ("What do you do first when a part smokes?",["Measure the voltage","Switch off the supply","Replace the part"],1,"Remove the energy first."))],
2:[
L("diode_transistor","Diodes and transistors",2,[
"# Diode\nA diode conducts from anode to cathode. A silicon diode needs about 0.7 V, a red LED about 1.9 V, a blue one about 3 V. In the opposite direction it blocks.\n\n- **Rectifier:** AC becomes DC.\n- **Flyback diode:** takes over the current of a coil when it is switched off.\n- **Zener diode:** conducts in reverse direction at a defined voltage and limits it.",
"# Transistor as a switch\nIn an NPN transistor a small current from base to emitter controls a large current from collector to emitter.\n\n- Load between plus and collector, emitter to ground\n- Base resistor: RB = (U - 0.7 V) / IB\n- For safe switching choose IB about 1/20 of the load current. The transistor is then **saturated**, and only about 0.1 to 0.2 V remain across it.",
"# MOSFET\nAn N-channel MOSFET is controlled by the gate **voltage** and needs no permanent control current.\n\n- Gate below the threshold voltage: off\n- Gate well above: on, with a small resistance RDS(on)\n- A 10 kΩ resistor from gate to ground keeps it off when the control signal is missing."],
 ("What is the voltage between base and emitter of a conducting NPN transistor?",["0.2 V","0.7 V","5 V"],1,"The base-emitter path behaves like a silicon diode."),
 ("Why does a relay coil need a flyback diode?",["It limits the coil current","It absorbs the voltage spike at switch-off","It makes the relay faster"],1,"The current of a coil cannot stop suddenly. Without a path it produces a high voltage.")),
L("capacitor_supply","Capacitors and stable supplies",2,[
"# Capacitor\nA capacitor stores charge. Through a resistor it charges with the time constant **τ = R · C**.\n\n- After 1 τ: 63 %\n- After 5 τ: over 99 %\n\nExample: 10 kΩ and 100 µF give τ = 1 s.\n\nElectrolytic capacitors have a polarity. Reversed or above their rated voltage they are destroyed.",
"# From AC to a stable DC voltage\n1. **Rectifier:** only one direction passes.\n2. **Smoothing capacitor:** bridges the gaps. Ripple ΔU ≈ I / (f · C).\n3. **Regulator:** keeps the output constant.\n\nThe 7805 needs at least 7 V at its input for 5 V at the output. The difference becomes heat: P = (UIN - UOUT) · I.",
"# Looking at signals\nThe oscilloscope shows the voltage over time. Read the peak-to-peak value from the vertical divisions and the period T from the horizontal ones. The frequency is **f = 1 / T**.\n\n20 ms per period means 50 Hz."],
 ("A 7805 is fed with 12 V and delivers 0.5 A. What is its power loss?",["2.5 W","3.5 W","6 W"],1,"(12 V - 5 V) · 0.5 A = 3.5 W."),
 ("What charge does a capacitor reach after one time constant?",["50 %","63 %","99 %"],1,"1 - 1/e = 0.63."),
 ("The period of a signal is 5 ms. What is the frequency?",["20 Hz","200 Hz","500 Hz"],1,"f = 1 / 0.005 s = 200 Hz."))],
3:[
L("mcu_basics","How a microcontroller works",3,[
"# The board\nA microcontroller is a computer in one chip. It executes your program and connects it to the outside world through pins.\n\nAn Arduino program has two parts:\n- **setup()** runs once after the start.\n- **loop()** runs again and again.\n\nThe program is **compiled** first, then **uploaded** to the board. It stays there without the computer.",
"# Digital outputs\n```\npinMode(13, OUTPUT);\ndigitalWrite(13, HIGH);\n```\nThe pin now carries 5 V on the Uno and 3.3 V on the ESP32. It delivers about 20 mA, enough for an LED with a resistor. Motors, relays and lamps need a transistor or a module.",
"# Digital inputs\nAn open input picks up random levels. A **pull-up** resistor defines the level at rest:\n```\npinMode(2, INPUT_PULLUP);\nif (digitalRead(2) == LOW) {\n  // button is pressed\n}\n```\nThe button lies between pin and GND. Pressed means LOW."],
 ("How often does setup() run?",["Once after every start","Continuously","Only at the first upload"],0,"After a reset setup() runs once, then loop() starts."),
 ("What does digitalRead() return with INPUT_PULLUP and a pressed button to GND?",["HIGH","LOW","A random value"],1,"The button pulls the pin to ground.")),
L("analog_pwm","Analog inputs and PWM",3,[
"# Measuring voltages\nanalogRead() converts a voltage into a number.\n\n| Board | Range | Number |\n|---|---|---|\n| Uno, Mega | 0 to 5 V | 0 to 1023 |\n| ESP32 | 0 to 3.3 V | 0 to 4095 |\n\nBack to the voltage on the Uno: `float u = raw * 5.0 / 1023.0;`\n\n> With integer numbers the division `raw * 5 / 1023` loses the decimal places.",
"# PWM\nA digital pin only knows on and off. PWM switches it quickly and changes the share of the on-time, the **duty cycle**.\n\nanalogWrite(9, 128) gives about 50 %. An LED looks half as bright, and a motor runs more slowly. On the oscilloscope you still see a rectangle between 0 and 5 V.\n\nOn the Uno only the pins 3, 5, 6, 9, 10 and 11 can do this.",
"# Without delay()\ndelay() stops the program. If several things have to happen at the same time, compare times instead:\n```\nif (millis() - last >= 1000) {\n  last = millis();\n  // once per second\n}\n```\nDeclare last as **unsigned long**. An int overflows after 32 seconds on the Uno."],
 ("Which value does analogRead() of the Uno deliver at 2.5 V?",["About 250","About 512","About 1023"],1,"Half of the range is half of 1023."),
 ("Which pin of the Uno cannot generate PWM?",["9","10","13"],2,"PWM is available on 3, 5, 6, 9, 10 and 11.")),
L("sensors","Sensors",3,[
"# Types of sensors\n- **Resistive** (LDR): needs a voltage divider and an analog input.\n- **Analog modules** (soil moisture, gas): deliver a voltage.\n- **Digital modules** (PIR, IR, Hall): deliver HIGH or LOW.\n- **Data sensors** (DHT22, RFID): send numbers through a protocol and need a library.",
"# Accuracy and limits\n| Sensor | Range | Accuracy |\n|---|---|---|\n| DHT11 | 0 to 50 °C | ±2 °C |\n| DHT22 | -40 to 80 °C | ±0.5 °C |\n| HC-SR04 | 2 to 400 cm | about 0.3 cm |\n\nThe DHT22 delivers a new value only every 2 s. Faster queries return the old value.\n\nAlways check for errors: `if (isnan(t))` recognises a missing sensor."],
 ("How is an LDR connected to an analog input?",["Directly between 5 V and the pin","In a voltage divider","Through an LED"],1,"Only the divider turns the resistance into a voltage."),
 ("readTemperature() returns NaN. What does that mean?",["0 °C","The sensor does not answer","The value is too high"],1,"NaN means not a number: no valid data were received."))],
4:[
L("networks","Networks and Wi-Fi",4,[
"# Addresses\nEvery device in a network has an **IP address**, for example 192.168.10.21. The router distributes the addresses automatically (DHCP).\n\n- **SSID:** name of the wireless network\n- **Port:** number of a service on a device, 1883 for MQTT\n- **Host name:** readable name such as broker.local\n\nTCP makes sure that all data arrive completely and in the right order.",
"# Connecting the ESP32\n```\nWiFi.begin(\"ELECTRO-LAB\", \"electro2026\");\nwhile (WiFi.status() != WL_CONNECTED) {\n  delay(500);\n}\nSerial.println(WiFi.localIP());\n```\nConnections can break at any time. A good program checks the state in loop() and connects again."],
 ("Who assigns the IP address of the ESP32?",["The broker","The router","The program"],1,"The DHCP server of the router does this."),
 ("What is the SSID?",["The password","The name of the wireless network","The address of the board"],1,"SSID stands for service set identifier.")),
L("mqtt","MQTT: publish and subscribe",4,[
"# The idea\nA sensor **publishes** its value under a topic, for example home/kitchen/temperature. Whoever is interested **subscribes** to the topic. The **broker** distributes the messages.\n\nSender and receiver do not know each other. You can add a second dashboard without changing the sensor.",
"# Topics\n- Levels are separated by slashes: building/floor/room/quantity\n- **+** replaces one level: home/+/temperature\n- **#** replaces the rest: home/#\n- Wildcards are only allowed when subscribing.\n\nUse separate topics for **commands** (home/lamp/set) and **states** (home/lamp/state).",
"# Reliability\n- **Retain:** the broker keeps the last message for new subscribers.\n- **Last will:** the broker announces that a device has disappeared.\n- **Client name:** must be unique.\n- Call mqtt.loop() regularly. Without it the client neither receives messages nor keeps the connection alive."],
 ("Which subscription receives home/kitchen/temperature?",["home/+/temperature","home/temperature","+/temperature"],0,"The plus sign replaces exactly one level."),
 ("Two boards use the same client name. What happens?",["Both work","The broker disconnects the first one","The messages are doubled"],1,"The name identifies the session, and there can be only one."),
 ("Why are command and state separate topics?",["To save messages","So that a lost command is noticed","Because MQTT requires it"],1,"The state is reported by the device itself."))],
5:[
L("contactors","Contactors and motor starters",5,[
"# Two circuits\nThe **power circuit** carries the motor current at 400 V: breaker, contactor, overload relay, motor.\n\nThe **control circuit** works with 24 V: buttons, auxiliary contacts, coil.\n\n| Marking | Meaning |\n|---|---|\n| 1-2, 3-4, 5-6 | main contacts |\n| A1, A2 | coil |\n| 13-14 | normally open auxiliary contact |\n| 21-22 | normally closed auxiliary contact |\n| 95-96 | trip contact of the overload relay (NC) |",
"# Seal-in\nThe START button only gives an impulse. The auxiliary contact 13-14 of the contactor lies parallel to it and keeps the coil energised. This is called a **seal-in** or latching circuit.\n\nSTOP, overload contact and emergency stop are NC contacts in series. Every interruption drops the contactor.",
"# Protection\n- **Circuit breaker:** short circuit and overload of the wires\n- **Overload relay:** protects the motor, set to its rated current\n- **Interlock:** the NC contact of one contactor blocks the other one\n- **Emergency stop:** latches, and releasing it must not start the machine\n\n> The panel in the workshop is a simulation. Real three-phase systems may only be worked on by qualified electricians."],
 ("What does contact 13-14 parallel to the START button do?",["It protects the motor","It keeps the coil energised","It reverses the direction"],1,"This is the seal-in contact."),
 ("To which value is the overload relay set?",["Starting current","Rated current of the motor","Rating of the breaker"],1,"It has to notice a permanent overload of the motor."),
 ("Why are STOP buttons NC contacts?",["They are cheaper","A broken wire then stops the machine","They switch faster"],1,"This is the fail-safe principle.")),
L("plc","PLC and ladder logic",5,[
"# From wiring to program\nA PLC reads its inputs, solves the program and sets its outputs, again and again. Changes are made in the program instead of the wiring.\n\nLadder logic looks like a circuit diagram: contacts on the left, the coil on the right. Power flows from the left rail to the right.",
"# Start and stop\nRung: ( I0 parallel to Q0 ) – I1 – I2 – coil Q0\n\n- I0: START button (NO)\n- Q0 parallel: seal-in\n- I1: STOP (NC contact, delivers 1 at rest, therefore a NO instruction)\n- I2: emergency stop (as STOP)\n\nThe emergency stop also interrupts the supply of the outputs with a second contact. The program alone is not enough.",
"# Timers and counters\n- **TON:** the T bit becomes 1 when the rung has been active for the preset time.\n- **TOF:** the T bit stays 1 for the preset time after switching off.\n- **CTU:** counts rising edges. The C bit becomes 1 from the preset value on.\n- **RES:** resets timers and counters.\n\nUse internal relays (M0 to M63) to divide a task into clear steps."],
 ("A STOP button with an NC contact is wired to I1. Which instruction belongs in the rung?",["NC","NO","SET"],1,"At rest I1 is 1, and the NO instruction lets the power through."),
 ("What does a counter count?",["The time of the active rung","Changes from 0 to 1","Every scan"],1,"It reacts to rising edges."))],
6:[
L("system_design","Designing a system",6,[
"# From the request to the system\n1. **Requirements:** What must the system do? What must never happen?\n2. **Division:** sensors, control, actuators, communication, operation\n3. **Interfaces:** voltage levels, pins, topics, messages. Write them down.\n4. **Build step by step** and test each part alone.\n5. **Test of the whole**, including faults: sensor removed, network down, power failure.",
"# Good practice\n- A clear topic hierarchy: site/room/device/quantity\n- Commands and states separated\n- A local function that works without the network\n- Limits and alarms with hysteresis\n- Separate supplies for motors and electronics, with a common ground\n- Names for pins at the top of the program\n\nThe presentation area evaluates your project: wiring, protection, program and communication."],
 ("What should happen to the local alarm when the network fails?",["It stops too","It keeps working","It restarts the router"],1,"Safety functions must not depend on the network."),
 ("Why test each part alone first?",["It saves parts","Faults are easier to find","The program gets shorter"],1,"With a small search area the cause is quickly found."))]}
names={1:"1_fundamentals",2:"2_electronics",3:"3_microcontrollers",4:"4_iot",5:"5_industrial",6:"6_projects"}
for k,v in out.items(): json.dump(v,open(f"data/lessons/{names[k]}.json","w",encoding="utf8",newline="\n"),indent=1,ensure_ascii=False)
print(sum(len(v) for v in out.values()),"lessons")

# circuit examples: components in schematic coordinates
def C(fn,name,comps,wires,env={}):
    cs=[]
    for t,i,x,y,rot,p,st in comps: cs.append(dict(type=t,id=i,params=p,state=st,placement={},sch=dict(x=x,y=y,rot=rot)))
    json.dump(dict(format="electroverse-circuit",version=1,circuit=dict(name=name,components=cs,connections=[dict(a=a,b=b,color=c,kind="wire") for a,b,c in wires]),env=env),open(f"data/projects/examples/{fn}.circuit","w",encoding="utf8",newline="\n"),indent=1,ensure_ascii=False)
ps=lambda v,l=0.5:{"volts":v,"limit":l,"output":True}
C("voltage_divider","Voltage divider",[("bench_psu","PS1",-200,0,0,{},ps(5.0,0.1)),("resistor","R1",60,-80,0,{"ohms":1000.0},{}),("resistor","R2",240,0,1,{"ohms":2000.0},{})],[("PS1.+","R1.1","red"),("R1.2","R2.1","yellow"),("R2.2","PS1.-","black")])
C("led_driver","LED with transistor",[("bench_psu","PS1",-300,0,0,{},ps(5.0,0.2)),("resistor","R1",0,-140,0,{"ohms":220.0},{}),("led","D1",160,-140,0,{},{}),("npn","Q1",260,20,0,{},{}),("push_button","S1",-60,60,0,{},{}),("resistor","R2",100,20,0,{"ohms":4700.0},{})],
 [("PS1.+","R1.1","red"),("R1.2","D1.A","red"),("D1.K","Q1.C","blue"),("Q1.E","PS1.-","black"),("PS1.+","S1.A1","red"),("S1.B1","R2.1","yellow"),("R2.2","Q1.B","yellow")])
C("regulator_5v","5 V supply with 7805",[("bench_psu","PS1",-320,0,0,{},ps(9.0)),("capacitor_ceramic","C1",-100,80,1,{"uf":0.33},{}),("regulator_7805","U1",40,-40,0,{},{}),("capacitor_ceramic","C2",180,80,1,{"uf":0.1},{}),("resistor","R1",300,80,1,{"ohms":220.0},{})],
 [("PS1.+","U1.IN","red"),("PS1.-","U1.GND","black"),("C1.+","U1.IN","red"),("C1.-","U1.GND","black"),("U1.OUT","C2.+","orange"),("C2.-","U1.GND","black"),("U1.OUT","R1.1","orange"),("R1.2","U1.GND","black")])
C("rectifier","Half-wave rectifier",[("function_generator","FG1",-320,0,0,{"wave":"sine","freq":50.0,"vpp":10.0,"offset":0.0},{"output":True}),("diode","D1",-80,-80,0,{},{}),("capacitor_electrolytic","C1",80,20,1,{"uf":100.0,"vmax":25.0},{}),("resistor","R1",220,20,1,{"ohms":10000.0},{})],
 [("FG1.OUT","D1.A","yellow"),("D1.K","C1.+","red"),("C1.-","FG1.GND","black"),("D1.K","R1.1","red"),("R1.2","FG1.GND","black")])
C("relay_driver","Relay with flyback diode",[("bench_psu","PS1",-320,0,0,{},ps(5.0)),("relay","K1",60,-100,0,{},{}),("diode","D1",-100,-100,1,{},{}),("npn","Q1",60,100,0,{},{}),("resistor","R1",-100,100,0,{"ohms":470.0},{}),("push_button","S1",-220,140,0,{},{}),("bench_psu","PS2",400,60,0,{},ps(12.0,2.0)),("lamp","L1",260,-60,0,{},{})],
 [("PS1.+","K1.COIL+","red"),("K1.COIL-","Q1.C","blue"),("Q1.E","PS1.-","black"),("D1.K","K1.COIL+","red"),("D1.A","K1.COIL-","blue"),("PS1.+","S1.A1","red"),("S1.B1","R1.1","yellow"),("R1.2","Q1.B","yellow"),("PS2.+","K1.COM","red"),("K1.NO","L1.1","red"),("L1.2","PS2.-","black")])
