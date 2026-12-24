# Programming the boards

Programs are compiled and executed inside the simulation. No program text, library or command reaches the operating system of the player.

```
source -> lexer -> parser -> compiler -> byte code (VmProgram) -> McuVm on the board
          CLexer   CParser   CCompiler                             VmNatives, LibObjects
                             PyCompiler
```

Neither compiler claims compatibility with Arduino C++ or MicroPython. Everything that is not listed here is rejected with a message and a line number, or is simply unknown to the compiler.

## C++ subset (`.ino`), all boards

**Supported**

- Types `bool`, `char`, `byte`, `int`, `long`, their unsigned variants, the fixed-width names, `float`, `double`, `String`, `const char*`, one-dimensional arrays
- `const`, `static`, `#define` for constants, `#include` for the libraries below
- all common operators, `if`, `else`, `switch`, `while`, `do`, `for`, `break`, `continue`, `return`, `? :`
- own functions, also as callback for MQTT messages and interrupts
- integer overflow with the real width: `int` has 16 bits on Uno and Mega, 32 bits on the ESP32
- several files in one sketch

**Functions**

| Group | Names |
|---|---|
| Pins | `pinMode digitalWrite digitalRead analogRead analogWrite analogReference` |
| Time | `delay delayMicroseconds millis micros` |
| Signals | `tone noTone pulseIn attachInterrupt detachInterrupt` |
| Numbers | `map constrain min max abs sqrt pow sin cos tan round floor ceil random` |
| Text | `sprintf snprintf dtostrf strcmp strlen atoi atof` |
| ESP32 | `ledcAttach ledcSetup ledcAttachPin ledcWrite dacWrite` |

**Libraries**: WiFi, WiFiClient, PubSubClient, DHT, Servo, ESP32Servo, LiquidCrystal_I2C, Wire, SPI, MFRC522, Adafruit_SSD1306 with GFX, Adafruit_Sensor. Only the usual methods are available; code completion in Code Studio lists them. `Wire` and `SPI` exist because the display and RFID libraries need them. There is no access to raw bus transfers.

**Not supported**: `struct`, `class`, templates, `typedef`, references, pointers to numbers, multi-dimensional arrays, macros with parameters, range-based `for`, `long long`, `auto`, EEPROM, direct register access.

## MicroPython-inspired subset (`.py`), ESP32 only

**Supported**: integers, floats, strings, f-strings, lists, dictionaries, `if`, `while`, `for` with `range` or a list, functions, `global`, `try` and `except`, `print` with `sep` and `end`.

| Module | Content |
|---|---|
| `machine` | `Pin`, `ADC`, `PWM` |
| `time`, `utime` | `sleep sleep_ms sleep_us ticks_ms ticks_us ticks_diff time` |
| `dht` | `DHT11`, `DHT22` |
| `network` | `WLAN`, `STA_IF` |
| `umqtt.simple`, `umqtt.robust` | `MQTTClient` |
| `random`, `math` | `randint`, `sqrt`, `pi` |

**Not supported**: `class`, `lambda`, `with`, `yield`, `async`, `del`, `assert`, `nonlocal`, `finally`, list comprehensions, keyword arguments for own functions.

## Runtime and protection

| Limit | Value |
|---|---|
| Instructions per simulation tick | 2400, about 144 000 per second |
| Endless loop without input, output or time function | stopped after 400 000 instructions, reported as a blocked program |
| Call depth | 64 |
| Value stack | 512 |
| Memory | compared with the real size of the board (2 kB, 8 kB, 320 kB) |
| Serial output kept | 32 kB |

Computation is slower than on real hardware. The time base is exact: `delay`, `millis`, `micros`, `tone`, PWM and servo pulses follow simulated time. A runtime error stops the program and is shown in the Serial Monitor and in the Device Manager. RESET starts it again.

## How a program acts on the circuit

`digitalWrite(13, HIGH)` changes a circuit element: pin 13 becomes a 5 V source with 25 Ω. The LED lights only if the solver then finds a current. `digitalRead` and `analogRead` first solve the circuit and then convert the node voltage. The logic thresholds, internal pull-up resistors and current limits are listed in [GPIO_MAPPING](GPIO_MAPPING.md).
