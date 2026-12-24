# Arduino programs
Code Studio compiles a **subset** of Arduino C++ into byte code. A virtual machine on the simulated board executes it. Nothing runs outside the simulation.

```cpp
const int ledPin = 13;

void setup() {
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
}

void loop() {
  digitalWrite(ledPin, HIGH);
  Serial.println("on");
  delay(1000);
  digitalWrite(ledPin, LOW);
  delay(1000);
}
```

## Supported
- Types: bool, char, byte, int, long, unsigned, float, double, String, const char*, one-dimensional arrays
- const, static, #define for constants, #include for the listed libraries
- if, else, switch, while, do, for, break, continue, return, ? :
- Your own functions with parameters, also as callbacks for MQTT messages and interrupts
- Integer overflow as on the real board: int has 16 bits on the Uno and 32 bits on the ESP32

## Functions
| Group | Functions |
|---|---|
| Pins | pinMode, digitalWrite, digitalRead, analogRead, analogWrite, analogReference |
| Time | delay, delayMicroseconds, millis, micros |
| Signals | tone, noTone, pulseIn, attachInterrupt, detachInterrupt |
| Numbers | map, constrain, min, max, abs, sqrt, pow, sin, cos, tan, round, floor, ceil, random |
| Text | sprintf, snprintf, dtostrf, strcmp, strlen, atoi, atof |
| ESP32 | ledcAttach, ledcSetup, ledcAttachPin, ledcWrite, dacWrite |

## Libraries
WiFi, PubSubClient, DHT, Servo, ESP32Servo, LiquidCrystal_I2C, Wire, SPI, MFRC522, Adafruit_SSD1306

## Not supported
struct, class, template, typedef, references, pointers to numbers, arrays with several dimensions, macros with parameters, range-based for, long long and auto. The compiler reports each of them with the line number.

## Protection
A program without any delay, input or output is stopped after a fixed number of steps, because it would block the board. Memory use is checked against the real size of the board.
