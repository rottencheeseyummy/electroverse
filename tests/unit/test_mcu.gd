extends TestCase
## GPIO, timing, serial, protection and peripherals through the real circuit.


func _board(type := "arduino_uno") -> Array:
	var s := sim_new()
	s.graph.add_component(type, "U1")
	return [s, s.graph.get_component("U1").model]


func _load(m: McuModel, src: String, file := "sketch.ino") -> void:
	var r := m.upload(src, file)
	check(r.ok, "compiles %s" % [r.errors])


func test_gpio13_led_blink() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	wire_up(s, {"R1": ["resistor", {"ohms": 220, "tolerance": 0}], "D1": ["led"]}, [["U1.13", "R1.1"], ["R1.2", "D1.A"], ["D1.K", "U1.GND"]])
	run_for(s, 0.05)
	_load(m, "const int ledPin = 13;\nvoid setup(){ pinMode(ledPin, OUTPUT); Serial.begin(9600); }\nvoid loop(){ digitalWrite(ledPin, HIGH); delay(500); digitalWrite(ledPin, LOW); delay(500); }")
	run_for(s, 0.25)
	near(s.voltage_between("U1.13", "U1.GND"), 4.7, 0.3, "GPIO 13 HIGH")
	var i: float = s.graph.get_component("D1").model.el.i
	check(i > 0.008 and i < 0.02, "LED current %.4f" % i)
	run_for(s, 0.5)
	near(s.voltage_between("U1.13", "U1.GND"), 0.0, 0.05, "GPIO 13 LOW")
	near(s.graph.get_component("D1").model.el.i, 0.0, 1e-5, "LED off")
	run_for(s, 4.0)
	near(m.toggles(13), 9, 1, "toggles after 4.75 s")


func test_led_reversed_stays_dark() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	wire_up(s, {"R1": ["resistor"], "D1": ["led"]}, [["U1.13", "R1.1"], ["R1.2", "D1.K"], ["D1.A", "U1.GND"]])
	run_for(s, 0.05)
	_load(b[1], "void setup(){ pinMode(13, OUTPUT); digitalWrite(13, HIGH); }\nvoid loop(){}")
	run_for(s, 0.3)
	equal(s.graph.get_component("D1").model.visual().brightness, 0.0, "wrong polarity does not light")


func test_digital_input_pullup_button() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	wire_up(s, {"SW1": ["push_button"]}, [["U1.2", "SW1.A1"], ["SW1.B1", "U1.GND"]])
	run_for(s, 0.05)
	_load(m, "int last=-1;\nvoid setup(){ pinMode(2, INPUT_PULLUP); Serial.begin(9600); }\nvoid loop(){ int v=digitalRead(2); if(v!=last){ Serial.println(v); last=v; } delay(5); }")
	run_for(s, 0.3)
	near(s.voltage_between("U1.2", "U1.GND"), 5.0, 0.1, "pulled up")
	s.graph.get_component("SW1").model.set_control("press", true)
	run_for(s, 0.2)
	near(s.voltage_between("U1.2", "U1.GND"), 0.0, 0.02, "pressed")
	s.graph.get_component("SW1").model.set_control("press", false)
	run_for(s, 0.2)
	equal(m.serial_text.replace("\r", "").strip_edges(), "1\n0\n1", "serial shows the states")


func test_output_needs_pin_mode() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	wire_up(s, {"R1": ["resistor", {"ohms": 220, "tolerance": 0}]}, [["U1.8", "R1.1"], ["R1.2", "U1.GND"]])
	run_for(s, 0.05)
	_load(b[1], "void setup(){ digitalWrite(8, HIGH); }\nvoid loop(){}")
	run_for(s, 0.2)
	check(s.voltage_between("U1.8", "U1.GND") < 0.2, "only the weak pull-up is active without pinMode(OUTPUT)")


func test_analog_read_divider() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	wire_up(s, {"RV1": ["potentiometer"]}, [["U1.5V", "RV1.1"], ["RV1.3", "U1.GND"], ["RV1.W", "U1.A0"]])
	s.graph.get_component("RV1").model.set_control("pos", 0.5)
	run_for(s, 0.05)
	_load(m, "void setup(){ Serial.begin(9600); }\nvoid loop(){ Serial.println(analogRead(A0)); delay(100); }")
	run_for(s, 0.35)
	near(int(m.serial_text.get_slice("\n", 0)), 512, 6, "half scale")


func test_pwm_average() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	wire_up(s, {"R1": ["resistor", {"ohms": 1000, "tolerance": 0}], "C1": ["capacitor_ceramic", {"uf": 100.0}]}, [["U1.9", "R1.1"], ["R1.2", "C1.+"], ["C1.-", "U1.GND"]])
	run_for(s, 0.05)
	_load(b[1], "void setup(){ pinMode(9, OUTPUT); analogWrite(9, 64); }\nvoid loop(){}")
	run_for(s, 1.5)
	near(s.voltage_between("C1.+", "C1.-"), 5.0 * 64.0 / 255.0, 0.08, "filtered PWM equals duty x 5 V")


func test_millis_and_delay_accuracy() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "void setup(){ Serial.begin(115200); unsigned long a=millis(); delay(250); unsigned long c=millis(); Serial.println(c-a); delayMicroseconds(500); unsigned long u=micros(); delayMicroseconds(100); Serial.println(micros()-u); }\nvoid loop(){}")
	run_for(b[0], 0.5)
	near(int(m.serial_text.get_slice("\n", 0)), 250, 1, "delay(250)")
	near(int(m.serial_text.get_slice("\n", 1)), 104, 12, "delayMicroseconds(100)")


func test_infinite_loop_does_not_hang() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "void setup(){ Serial.begin(9600); Serial.println(\"start\"); while(true){} }\nvoid loop(){ Serial.println(\"never\"); }")
	var t0 := Time.get_ticks_msec()
	run_for(b[0], 2.0)
	check(Time.get_ticks_msec() - t0 < 4000, "simulation stays responsive (%d ms for 2 s)" % (Time.get_ticks_msec() - t0))
	check(m.serial_text.contains("start") and not m.serial_text.contains("never"), "blocked in while(true)")
	check(not m.notices.is_empty() or m.vm.fault == "", "reported or harmless")


func test_stack_overflow_and_memory() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "int f(int n){ return f(n+1)+1; }\nvoid setup(){ Serial.begin(9600); Serial.println(f(0)); }\nvoid loop(){}")
	run_for(b[0], 1.0)
	check(m.vm.fault != "", "endless recursion stops with an error")
	var r := m.compile("int big[4000];\nvoid setup(){ big[1]=1; }\nvoid loop(){}")
	check(not r.ok or not r.warnings.is_empty(), "8 kB array does not fit in 2 kB RAM")


func test_reset_restarts_program() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "int n=0;\nvoid setup(){ Serial.begin(9600); Serial.println(\"boot\"); }\nvoid loop(){ n++; delay(10); }")
	run_for(b[0], 0.3)
	m.reset_board()
	run_for(b[0], 0.3)
	equal(m.serial_text.count("boot"), 2, "setup ran twice")


func test_unpowered_board_does_not_run() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	s.graph.set_param("U1", "usb", false)
	run_for(s, 0.1)
	check(not m.upload("void setup(){}\nvoid loop(){}").ok, "no upload without USB")
	s.graph.set_param("U1", "usb", true)
	run_for(s, 0.1)
	m.upload("void setup(){ Serial.begin(9600); Serial.println(\"x\"); }\nvoid loop(){}")
	s.graph.set_param("U1", "usb", false)
	run_for(s, 0.3)
	m.serial_text = ""
	run_for(s, 0.3)
	check(not m.powered and m.serial_text == "", "no power, no output")
	wire_up(s, {"BT1": ["battery"]}, [["BT1.+", "U1.VIN"], ["BT1.-", "U1.GND"]])
	run_for(s, 0.3)
	check(m.powered, "battery on VIN powers the board")
	check(m.serial_text.contains("x"), "program starts from flash")


func test_serial_input() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "void setup(){ Serial.begin(9600); }\nvoid loop(){ if(Serial.available()){ String s=Serial.readStringUntil('\\n'); s.trim(); if(s==\"ping\") Serial.println(\"pong\"); else Serial.println(s.toInt()*2); } }")
	run_for(b[0], 0.1)
	m.serial_send("ping\n")
	run_for(b[0], 0.3)
	m.serial_send("21\n")
	run_for(b[0], 0.3)
	equal(m.serial_text.replace("\r", "").strip_edges(), "pong\n42", "request / response")


func test_gpio_overcurrent_damages_pin() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	wire_up(s, {"R1": ["resistor", {"ohms": 10, "tolerance": 0, "power": 5}]}, [["U1.7", "R1.1"], ["R1.2", "U1.GND"]])
	run_for(s, 0.05)
	_load(m, "void setup(){ pinMode(7, OUTPUT); digitalWrite(7, HIGH); }\nvoid loop(){}")
	run_for(s, 0.3)
	check(s.worst_severity() > 0, "overcurrent warning")
	run_for(s, 20.0, 0.05)
	check(m.burnt.has("7"), "pin finally destroyed")


func test_servo_and_tone() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	wire_up(s, {"SV1": ["servo"], "BZ1": ["buzzer", {"type": "Passive"}]}, [["U1.5V", "SV1.VCC"], ["U1.GND", "SV1.GND"], ["U1.9", "SV1.SIG"], ["U1.8", "BZ1.+"], ["BZ1.-", "U1.GND"]])
	run_for(s, 0.05)
	_load(b[1], "#include <Servo.h>\nServo sv;\nvoid setup(){ sv.attach(9); sv.write(135); tone(8, 440); }\nvoid loop(){}")
	run_for(s, 2.0)
	near(float(s.graph.get_component("SV1").model.visual().get("angle", -1)), 135.0, 3.0, "servo follows the pulse width %s" % s.graph.get_component("SV1").model.visual())
	near(float(s.graph.get_component("BZ1").model.visual().get("freq", 0)), 440.0, 3.0, "buzzer frequency %s" % s.graph.get_component("BZ1").model.visual())


func test_dht_ultrasonic_lcd() -> void:
	var b := _board()
	var s: CircuitSimulation = b[0]
	var m: McuModel = b[1]
	wire_up(s, {"S1": ["dht22"], "S2": ["hcsr04"], "LCD1": ["lcd1602"]},
		[["U1.5V", "S1.VCC"], ["U1.GND", "S1.GND"], ["U1.4", "S1.DATA"], ["U1.5V", "S2.VCC"], ["U1.GND", "S2.GND"], ["U1.6", "S2.TRIG"], ["U1.7", "S2.ECHO"],
		["U1.5V", "LCD1.VCC"], ["U1.GND", "LCD1.GND"], ["U1.A4", "LCD1.SDA"], ["U1.A5", "LCD1.SCL"]])
	s.env.set_value("temperature", 28.5)
	s.env.set_value("distance", 42.0)
	run_for(s, 2.5)
	_load(m, """#include <DHT.h>
#include <LiquidCrystal_I2C.h>
DHT dht(4, DHT22);
LiquidCrystal_I2C lcd(0x27, 16, 2);
void setup(){ Serial.begin(9600); dht.begin(); lcd.init(); lcd.backlight(); pinMode(6, OUTPUT); pinMode(7, INPUT);
  lcd.setCursor(0,0); lcd.print("Hello"); lcd.setCursor(2,1); lcd.print(42); }
void loop(){
  delay(2100);
  digitalWrite(6, LOW); delayMicroseconds(2); digitalWrite(6, HIGH); delayMicroseconds(10); digitalWrite(6, LOW);
  long us = pulseIn(7, HIGH);
  Serial.print(dht.readTemperature()); Serial.print(" "); Serial.println(us * 0.0343 / 2);
}""")
	run_for(s, 14.0, 1.0 / 30.0)
	var last := m.serial_text.replace("\r", "").strip_edges().get_slice("\n", m.serial_text.strip_edges().count("\n"))
	near(float(last.get_slice(" ", 0)), 28.5, 0.7, "DHT22 '%s'" % last)
	near(float(last.get_slice(" ", 1)), 42.0, 1.0, "HC-SR04")
	var txt: String = s.graph.get_component("LCD1").model.visual().text
	check(txt.begins_with("Hello") and txt.get_slice("\n", 1).begins_with("  42"), "LCD text '%s'" % txt)


func test_disconnected_sensor_gives_nan() -> void:
	var b := _board()
	var m: McuModel = b[1]
	run_for(b[0], 0.05)
	_load(m, "#include <DHT.h>\nDHT dht(4, DHT22);\nvoid setup(){ Serial.begin(9600); dht.begin(); delay(2100); float t=dht.readTemperature(); if(isnan(t)) Serial.println(\"Sensor error\"); }\nvoid loop(){}")
	run_for(b[0], 2.6)
	check(m.serial_text.contains("Sensor error"), "nan from a missing sensor")


func test_mega_and_esp32_pins() -> void:
	var b := _board("arduino_mega")
	wire_up(b[0], {"R1": ["resistor", {"ohms": 1000, "tolerance": 0}]}, [["U1.45", "R1.1"], ["R1.2", "U1.GND"]])
	run_for(b[0], 0.05)
	_load(b[1], "void setup(){ pinMode(45, OUTPUT); digitalWrite(45, HIGH); }\nvoid loop(){}")
	run_for(b[0], 0.2)
	near(b[0].voltage_between("U1.45", "U1.GND"), 4.95, 0.1, "Mega pin 45")
	var e := _board("esp32")
	wire_up(e[0], {"R1": ["resistor", {"ohms": 1000, "tolerance": 0}]}, [["U1.IO2", "R1.1"], ["R1.2", "U1.GND"]])
	run_for(e[0], 0.05)
	_load(e[1], "from machine import Pin\nimport time\nled = Pin(2, Pin.OUT)\nled.value(1)\nprint('on')\n", "main.py")
	run_for(e[0], 0.4)
	near(e[0].voltage_between("U1.IO2", "U1.GND"), 3.25, 0.1, "ESP32 3.3 V level from MicroPython")
	check((e[1] as McuModel).serial_text.contains("on"), "REPL output")
