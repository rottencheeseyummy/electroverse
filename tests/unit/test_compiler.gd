extends TestCase
## C subset and MicroPython subset: language semantics and diagnostics.


func _run(src: String, seconds := 0.3, board := "arduino_uno", file := "sketch.ino", files := {}) -> McuModel:
	var s := sim_new()
	s.graph.add_component(board, "U1")
	s.graph.add_component("resistor", "R1")
	run_for(s, 0.05)
	var m: McuModel = s.graph.get_component("U1").model
	var r := m.upload(src, file, files)
	if not r.ok:
		check(false, "compile failed: %s" % [r.errors])
		return m
	run_for(s, seconds)
	return m


func _out(src: String, seconds := 0.3, board := "arduino_uno", file := "sketch.ino") -> String:
	var t := _run(src, seconds, board, file).serial_text
	var k := t.find("##")
	return t.substr(k + 2).replace("\r", "").strip_edges() if k >= 0 else "(no marker) " + t


func _c(body: String, globals := "") -> String:
	return _out(globals + "\nvoid setup(){ Serial.begin(9600); Serial.print(\"##\");\n" + body + "\n}\nvoid loop(){ delay(1000); }")


func _py(body: String) -> String:
	return _out("print('##', end='')\n" + body, 0.3, "esp32", "main.py")


func _errors(src: String, file := "sketch.ino", board := "uno") -> Array:
	if file.ends_with(".py"):
		return PyCompiler.build(src, file).errors
	return CCompiler.build(src, BoardProfiles.get_profile(board), file, {}).errors


func test_c_arithmetic() -> void:
	equal(_c("Serial.print(2+3*4); Serial.print(' '); Serial.print(17/5); Serial.print(' '); Serial.print(17%5); Serial.print(' '); Serial.print(17/5.0);"), "14 3 2 3.40", "precedence, integer division, float")
	equal(_c("int a=32767; a++; Serial.print(a);"), "-32768", "16 bit int overflow on the Uno")
	equal(_c("byte b=250; b+=10; Serial.print(b);"), "4", "byte wraps")
	equal(_c("unsigned long x=4000000000UL; Serial.print(x);"), "4000000000", "unsigned long")
	equal(_c("Serial.print(0x1F); Serial.print(','); Serial.print(0b101); Serial.print(','); Serial.print(255, HEX); Serial.print(','); Serial.print(5, BIN);"), "31,5,FF,101", "number bases")
	equal(_c("Serial.print((5 & 3) | (1 << 4)); Serial.print(' '); Serial.print(~0);  Serial.print(' '); Serial.print(6 ^ 3);"), "17 -1 5", "bit operators")
	equal(_c("float f = 1.0/3; Serial.print(f, 4);"), "0.3333", "decimals")


func test_c_control_flow() -> void:
	equal(_c("int s=0; for(int i=0;i<10;i++){ if(i==3) continue; if(i==7) break; s+=i; } Serial.print(s);"), "18", "for/continue/break")
	equal(_c("int n=5; while(n-->0) Serial.print(n);"), "43210", "while")
	equal(_c("int n=0; do { n++; } while(n<4); Serial.print(n);"), "4", "do while")
	equal(_c("for(int i=0;i<4;i++){ switch(i){ case 0: Serial.print('a'); break; case 1: Serial.print('b'); case 2: Serial.print('c'); break; default: Serial.print('d'); } }"), "abccd", "switch fallthrough")
	equal(_c("int x=5; Serial.print(x>3 ? \"yes\" : \"no\"); Serial.print(x>3 && x<4); Serial.print(x>3 || x<4);"), "yes01", "ternary and logic")


func test_c_functions_arrays_structs() -> void:
	equal(_c("Serial.print(fact(5));", "long fact(int n){ return n<2 ? 1 : n*fact(n-1); }"), "120", "recursion")
	equal(_c("int a[]={3,1,2}; for(int i=0;i<2;i++) for(int j=0;j<2-i;j++) if(a[j]>a[j+1]){int t=a[j];a[j]=a[j+1];a[j+1]=t;} for(int i=0;i<3;i++) Serial.print(a[i]);"), "123", "bubble sort")
	equal(_c("next(); next(); Serial.print(next());", "int next(){ static int n=0; return ++n; }"), "3", "static local")
	equal(_c("Serial.print(LED);", "#define LED 13"), "13", "object-like macro")
	equal(_c("State s = RUN; Serial.print(s);", "enum State { IDLE, RUN=5, STOP };"), "5", "enum")


func test_c_strings() -> void:
	equal(_c("String s=\"Temp: \"; s += 25.5; s += \" C\"; Serial.print(s); Serial.print(s.length());"), "Temp: 25.50 C13", "String concat")
	equal(_c("String s=\"led on\"; Serial.print(s.indexOf(\"on\")); Serial.print(s.substring(0,3)); s.toUpperCase(); Serial.print(s);"), "4ledLED ON", "String methods")
	equal(_c("char b[20]; sprintf(b, \"%03d|%s|%c\", 7, \"ok\", 'x'); Serial.print(b); Serial.print(strlen(b));"), "007|ok|x8", "sprintf")
	equal(_c("Serial.print(map(512,0,1023,0,255)); Serial.print(' '); Serial.print(constrain(300,0,255)); Serial.print(' '); Serial.print(abs(-4)); Serial.print(' '); Serial.print(sqrt(16));"), "127 255 4 4.00", "math helpers")


func test_c_diagnostics() -> void:
	for t in [
		["void setup(){ int x = 5 }\nvoid loop(){}", 1, "missing semicolon"],
		["void setup(){\n  digitalWrit(13, HIGH);\n}\nvoid loop(){}", 2, "unknown function"],
		["void setup(){\n  x = 5;\n}\nvoid loop(){}", 2, "undeclared variable"],
		["void setup(){ }", 1, "missing loop"],
		["void setup(){\n  const int a = 1;\n  a = 2;\n}\nvoid loop(){}", 3, "assignment to const"],
		["void setup(){ delay(); }\nvoid loop(){}", 1, "wrong argument count"],
		["void setup(){\n  if (true) {\n}\nvoid loop(){}", -1, "missing brace"],
	]:
		var e := _errors(t[0])
		check(not e.is_empty(), "%s is reported" % t[2])
		if not e.is_empty() and t[1] > 0:
			check(e[0].line == t[1] or t[2] == "missing loop", "%s on line %d (got %s)" % [t[2], t[1], e[0]])
	for u in [["int m[2][3];", "dimension"], ["struct P{int x;};", "struct"], ["void add(int &r){ r+=1; }", "reference"], ["#define TWICE(x) ((x)*2)", "macro"], ["class A{};", "class"]]:
		var ue := _errors(u[0] + "\nvoid setup(){}\nvoid loop(){}")
		check(not ue.is_empty() and String(ue[0].msg).to_lower().contains(u[1]) and String(ue[0].msg).contains("support"), "'%s' is named as unsupported: %s" % [u[1], ue.slice(0, 1)])
	var rf := _errors("void setup(){ int a[]={1,2}; for(int v : a) Serial.print(v); }\nvoid loop(){}")
	check(not rf.is_empty() and String(rf[0].msg).contains("Range-based"), "range for is named %s" % [rf])
	var un := _errors("template<typename T> T f(T a){ return a; }\nvoid setup(){}\nvoid loop(){}")
	check(not un.is_empty() and String(un[0].msg).to_lower().contains("support"), "unsupported feature is named: %s" % [un])


func test_multiple_files() -> void:
	var m := _run("#include \"pins.h\"\nvoid setup(){ Serial.begin(9600); Serial.print(helper(LED)); }\nvoid loop(){}", 0.2, "arduino_uno", "sketch.ino",
		{"pins.h": "#define LED 13\nint helper(int a){ return a+1; }"})
	check(m.serial_text.contains("14"), "header included (%s)" % m.serial_text)


func test_py_basics() -> void:
	equal(_py("print(2+3*4, 17//5, 17%5, 7/2, 2**10)"), "14 3 2 3.5 1024", "arithmetic")
	equal(_py("s=0\nfor i in range(1,11):\n    if i%2: continue\n    s+=i\nprint(s)"), "30", "for/continue")
	equal(_py("def f(n, k=2):\n    return n*k\nprint(f(4), f(4, 5))"), "8 20", "functions with defaults")
	equal(_py("d={'t':21.5,'h':40}\nfor k in d:\n    print(k, d[k])"), "t 21.5\nh 40", "dict")
	equal(_py("a=[3,1,2]\na.append(9)\na.sort()\nprint(a, len(a), a[-1], a[1:3])"), "[1, 2, 3, 9] 4 9 [2, 3]", "lists and slices")
	equal(_py("t=23.456\nprint('T={:.1f}'.format(t), f'{t:.2f} C')"), "T=23.5 23.46 C", "format")
	equal(_py("try:\n    x=1/0\nexcept ZeroDivisionError as e:\n    print('zero')\nprint('end')"), "zero\nend", "exceptions")
	equal(_py("n=0\nwhile True:\n    n+=1\n    if n==5: break\nprint(n, 'a' in 'cat', not True)"), "5 True False", "while/in/not")


func test_py_diagnostics() -> void:
	var e := _errors("def f(:\n  pass", "main.py")
	check(not e.is_empty(), "syntax error")
	e = _errors("if True:\nprint(1)", "main.py")
	check(not e.is_empty() and e[0].line == 2, "indentation error on line 2 %s" % [e])
	e = _errors("import numpy", "main.py")
	check(not e.is_empty(), "unavailable module")
	e = _errors("print(undefined_name)", "main.py")
	check(not e.is_empty() and String(e[0].msg).contains("NameError"), "undefined name")
	for u in [["class A:\n    pass", "class"], ["x=[i for i in range(3)]", "comprehension"], ["with open('f') as f:\n    pass", "with"]]:
		e = _errors(u[0], "main.py")
		check(not e.is_empty() and String(e[0].msg).to_lower().contains(u[1]) and String(e[0].msg).contains("support"), "'%s' is named as unsupported %s" % [u[1], e.slice(0, 1)])
	var m := _run("a=[1,2]\nprint(a[7])", 0.3, "esp32", "main.py")
	check(m.serial_text.contains("Traceback") and m.serial_text.contains("line 2"), "runtime traceback: %s" % m.serial_text)
