class_name ArduinoLib
extends RefCounted
## Declarations of the supported Arduino core and libraries: signatures used by
## the compiler for checking and by the editor for auto-completion. The
## behaviour is implemented in VmNatives and LibObjects.
##
## Signature letters: i integer, f number, s const char*, S const char* or
## String, a anything printable, F function name, x array, o object, * repeats.

const HEADERS := ["Arduino.h", "WiFi.h", "WiFiClient.h", "PubSubClient.h", "DHT.h", "Servo.h", "ESP32Servo.h", "LiquidCrystal_I2C.h", "Wire.h", "SPI.h",
	"MFRC522.h", "Adafruit_SSD1306.h", "Adafruit_GFX.h", "Adafruit_Sensor.h"]

const CLASS_NAMES := ["HardwareSerial", "WiFiClass", "WiFiClient", "PubSubClient", "DHT", "Servo", "LiquidCrystal_I2C", "Adafruit_SSD1306", "MFRC522", "Uid", "TwoWire", "SPIClass"]
## Header each class comes from ("" = always available).
const CLASS_HEADER := {"WiFiClass": "WiFi.h", "WiFiClient": "WiFi.h", "PubSubClient": "PubSubClient.h", "DHT": "DHT.h", "Servo": "Servo.h",
	"LiquidCrystal_I2C": "LiquidCrystal_I2C.h", "Adafruit_SSD1306": "Adafruit_SSD1306.h", "MFRC522": "MFRC522.h", "TwoWire": "Wire.h", "SPIClass": "SPI.h"}
const GLOBAL_OBJECTS := {"Serial": "HardwareSerial", "WiFi": "WiFiClass", "Wire": "TwoWire", "SPI": "SPIClass"}
## Constructor argument counts [min, max, signature]
const CTORS := {"WiFiClient": [0, 0, ""], "PubSubClient": [0, 1, "o"], "DHT": [2, 3, "iii"], "Servo": [0, 0, ""], "LiquidCrystal_I2C": [3, 3, "iii"],
	"Adafruit_SSD1306": [2, 4, "iioi"], "MFRC522": [2, 2, "ii"]}

const PRINTS := {"print": [1, 2, CT.U16, "ai"], "println": [0, 2, CT.U16, "ai"]}

const METHODS := {
	"HardwareSerial": {"begin": [1, 1, CT.VOID, "i"], "end": [0, 0, CT.VOID, ""], "print": [1, 2, CT.U16, "ai"], "println": [0, 2, CT.U16, "ai"],
		"write": [1, 1, CT.U16, "i"], "available": [0, 0, CT.I16, ""], "read": [0, 0, CT.I16, ""], "peek": [0, 0, CT.I16, ""], "readString": [0, 0, CT.STR, ""],
		"readStringUntil": [1, 1, CT.STR, "i"], "parseInt": [0, 0, CT.I32, ""], "parseFloat": [0, 0, CT.F32, ""], "setTimeout": [1, 1, CT.VOID, "i"],
		"flush": [0, 0, CT.VOID, ""], "printf": [1, 12, CT.U16, "saaaaaaaaaaa"]},
	"WiFiClass": {"begin": [1, 2, CT.I16, "SS"], "status": [0, 0, CT.I16, ""], "localIP": [0, 0, CT.STR, ""], "gatewayIP": [0, 0, CT.STR, ""],
		"disconnect": [0, 1, CT.VOID, "i"], "reconnect": [0, 0, CT.VOID, ""], "RSSI": [0, 0, CT.I32, ""], "SSID": [0, 0, CT.STR, ""], "macAddress": [0, 0, CT.STR, ""],
		"mode": [1, 1, CT.VOID, "i"], "isConnected": [0, 0, CT.BOOL, ""], "setHostname": [1, 1, CT.VOID, "S"]},
	"WiFiClient": {"connected": [0, 0, CT.BOOL, ""], "stop": [0, 0, CT.VOID, ""]},
	"PubSubClient": {"setServer": [2, 2, CT.VOID, "Si"], "setCallback": [1, 1, CT.VOID, "F"], "setClient": [1, 1, CT.VOID, "o"], "connect": [1, 7, CT.BOOL, "sssiiss"],
		"disconnect": [0, 0, CT.VOID, ""], "connected": [0, 0, CT.BOOL, ""], "publish": [2, 3, CT.BOOL, "ssi"], "subscribe": [1, 2, CT.BOOL, "si"],
		"unsubscribe": [1, 1, CT.BOOL, "s"], "loop": [0, 0, CT.BOOL, ""], "state": [0, 0, CT.I16, ""], "setKeepAlive": [1, 1, CT.VOID, "i"]},
	"DHT": {"begin": [0, 0, CT.VOID, ""], "readTemperature": [0, 2, CT.F32, "ii"], "readHumidity": [0, 1, CT.F32, "i"], "computeHeatIndex": [2, 3, CT.F32, "ffi"]},
	"Servo": {"attach": [1, 3, CT.U8, "iii"], "write": [1, 1, CT.VOID, "i"], "writeMicroseconds": [1, 1, CT.VOID, "i"], "read": [0, 0, CT.I16, ""],
		"attached": [0, 0, CT.BOOL, ""], "detach": [0, 0, CT.VOID, ""], "setPeriodHertz": [1, 1, CT.VOID, "i"]},
	"LiquidCrystal_I2C": {"init": [0, 0, CT.VOID, ""], "begin": [0, 2, CT.VOID, "ii"], "backlight": [0, 0, CT.VOID, ""], "noBacklight": [0, 0, CT.VOID, ""],
		"clear": [0, 0, CT.VOID, ""], "home": [0, 0, CT.VOID, ""], "setCursor": [2, 2, CT.VOID, "ii"], "print": [1, 2, CT.U16, "ai"]},
	"Adafruit_SSD1306": {"begin": [0, 2, CT.BOOL, "ii"], "clearDisplay": [0, 0, CT.VOID, ""], "display": [0, 0, CT.VOID, ""], "setTextSize": [1, 1, CT.VOID, "i"],
		"setTextColor": [1, 1, CT.VOID, "i"], "setCursor": [2, 2, CT.VOID, "ii"], "print": [1, 2, CT.U16, "ai"], "println": [0, 2, CT.U16, "ai"]},
	"MFRC522": {"PCD_Init": [0, 0, CT.VOID, ""], "PICC_IsNewCardPresent": [0, 0, CT.BOOL, ""], "PICC_ReadCardSerial": [0, 0, CT.BOOL, ""], "PICC_HaltA": [0, 0, CT.VOID, ""],
		"PCD_StopCrypto1": [0, 0, CT.VOID, ""]},
	"TwoWire": {"begin": [0, 2, CT.VOID, "ii"]},
	"SPIClass": {"begin": [0, 4, CT.VOID, "iiii"]},
	"Uid": {},
}

const PROPS := {"MFRC522": {"uid": CT.OBJ | (9 << 8)}, "Uid": {"size": CT.U8, "uidByte": CT.ARR | (CT.U8 << 8)}}

const STRING_METHODS := {"length": [0, 0, CT.U16, ""], "charAt": [1, 1, CT.CHAR, "i"], "substring": [1, 2, CT.STR, "ii"], "indexOf": [1, 2, CT.I16, "ai"],
	"lastIndexOf": [1, 1, CT.I16, "a"], "toInt": [0, 0, CT.I32, ""], "toFloat": [0, 0, CT.F32, ""], "equals": [1, 1, CT.BOOL, "S"], "equalsIgnoreCase": [1, 1, CT.BOOL, "S"],
	"startsWith": [1, 1, CT.BOOL, "S"], "endsWith": [1, 1, CT.BOOL, "S"], "c_str": [0, 0, CT.CSTR, ""], "toString": [0, 0, CT.STR, ""],
	"trim": [0, 0, CT.VOID, ""], "toLowerCase": [0, 0, CT.VOID, ""], "toUpperCase": [0, 0, CT.VOID, ""], "replace": [2, 2, CT.VOID, "aa"], "remove": [1, 2, CT.VOID, "ii"],
	"concat": [1, 1, CT.VOID, "a"]}
const STRING_MUTATORS := ["trim", "toLowerCase", "toUpperCase", "replace", "remove", "concat"]

const FUNCS := {
	"pinMode": [2, 2, CT.VOID, "ii"], "digitalWrite": [2, 2, CT.VOID, "ii"], "digitalRead": [1, 1, CT.I16, "i"], "analogRead": [1, 1, CT.I16, "i"],
	"analogWrite": [2, 2, CT.VOID, "ii"], "analogReference": [1, 1, CT.VOID, "i"], "delay": [1, 1, CT.VOID, "i"], "delayMicroseconds": [1, 1, CT.VOID, "i"],
	"millis": [0, 0, CT.U32, ""], "micros": [0, 0, CT.U32, ""], "tone": [2, 3, CT.VOID, "iii"], "noTone": [1, 1, CT.VOID, "i"], "pulseIn": [2, 3, CT.U32, "iii"],
	"attachInterrupt": [3, 3, CT.VOID, "iFi"], "detachInterrupt": [1, 1, CT.VOID, "i"], "digitalPinToInterrupt": [1, 1, CT.I16, "i"], "interrupts": [0, 0, CT.VOID, ""],
	"noInterrupts": [0, 0, CT.VOID, ""], "yield": [0, 0, CT.VOID, ""], "random": [1, 2, CT.I32, "ii"], "randomSeed": [1, 1, CT.VOID, "i"], "map": [5, 5, CT.I32, "iiiii"],
	"sqrt": [1, 1, CT.F32, "f"], "pow": [2, 2, CT.F32, "ff"], "sin": [1, 1, CT.F32, "f"], "cos": [1, 1, CT.F32, "f"], "tan": [1, 1, CT.F32, "f"], "atan2": [2, 2, CT.F32, "ff"],
	"log": [1, 1, CT.F32, "f"], "log10": [1, 1, CT.F32, "f"], "exp": [1, 1, CT.F32, "f"], "floor": [1, 1, CT.F32, "f"], "ceil": [1, 1, CT.F32, "f"], "round": [1, 1, CT.I32, "f"],
	"fabs": [1, 1, CT.F32, "f"], "isnan": [1, 1, CT.BOOL, "f"], "bitRead": [2, 2, CT.U8, "ii"], "bit": [1, 1, CT.U32, "i"], "highByte": [1, 1, CT.U8, "i"], "lowByte": [1, 1, CT.U8, "i"],
	"strcmp": [2, 2, CT.I16, "ss"], "strlen": [1, 1, CT.U16, "s"], "atoi": [1, 1, CT.I16, "s"], "atof": [1, 1, CT.F32, "s"], "sprintf": [2, 14, CT.I16, "xsaaaaaaaaaaaa"],
	"snprintf": [3, 15, CT.I16, "xisaaaaaaaaaaaa"], "dtostrf": [4, 4, CT.CSTR, "fiix"], "F": [1, 1, CT.CSTR, "s"], "isDigit": [1, 1, CT.BOOL, "i"],
	"ledcAttach": [3, 3, CT.BOOL, "iii"], "ledcWrite": [2, 2, CT.VOID, "ii"], "ledcSetup": [3, 3, CT.F32, "iii"], "ledcAttachPin": [2, 2, CT.VOID, "ii"],
	"dacWrite": [2, 2, CT.VOID, "ii"],
}
const ESP_ONLY := ["ledcAttach", "ledcWrite", "ledcSetup", "ledcAttachPin", "dacWrite"]

const CONSTS := {"HIGH": 1, "LOW": 0, "INPUT": 0, "OUTPUT": 1, "INPUT_PULLUP": 2, "INPUT_PULLDOWN": 3, "true": 1, "false": 0, "RISING": 3, "FALLING": 2, "CHANGE": 1,
	"DEFAULT": 1, "INTERNAL": 3, "DEC": 10, "HEX": 16, "OCT": 8, "BIN": 2, "DHT11": 11, "DHT22": 22, "DHT21": 21, "AM2302": 22, "WL_IDLE_STATUS": 0, "WL_NO_SSID_AVAIL": 1,
	"WL_CONNECTED": 3, "WL_CONNECT_FAILED": 4, "WL_CONNECTION_LOST": 5, "WL_DISCONNECTED": 6, "WIFI_STA": 1, "WIFI_AP": 2, "WIFI_OFF": 0, "SSD1306_SWITCHCAPVCC": 2, "SSD1306_WHITE": 1,
	"SSD1306_BLACK": 0, "WHITE": 1, "BLACK": 0, "MQTT_CONNECTED": 0, "MQTT_DISCONNECTED": -1, "MQTT_CONNECT_FAILED": -2, "MQTT_CONNECTION_TIMEOUT": -4}
const FLOAT_CONSTS := {"PI": 3.14159265, "TWO_PI": 6.2831853, "HALF_PI": 1.5707963, "NAN": NAN}


static func class_index(nm: String) -> int:
	return CLASS_NAMES.find(nm)


## All completion words with a category, used by Code Studio.
static func completion_words() -> Array:
	var out := []
	for f in FUNCS:
		out.append([f, "function"])
	for c in CONSTS:
		out.append([c, "constant"])
	for k in CParser.TYPE_WORDS:
		out.append([k, "type"])
	for k in ["if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "return", "const", "static", "unsigned"]:
		out.append([k, "keyword"])
	for o in GLOBAL_OBJECTS:
		out.append([o, "object"])
		for m in METHODS[GLOBAL_OBJECTS[o]]:
			out.append([o + "." + m, "method"])
	return out
