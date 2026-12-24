# GPIO mapping

Source: `scripts/microcontrollers/board_profiles.gd`.

## Boards

| | Arduino Uno R3 | Arduino Mega 2560 | ESP32 DevKit V1 |
|---|---|---|---|
| Digital pins | 0 to 13, A0 to A5 = 14 to 19 | 0 to 53, A0 to A15 = 54 to 69 | see the table below |
| Logic voltage | 5 V | 5 V | 3.3 V |
| Highest permitted pin voltage | 5.5 V | 5.5 V | 3.6 V |
| Highest pin current | 40 mA | 40 mA | 40 mA |
| Output resistance | 25 Ω | 25 Ω | 30 Ω |
| Pull-up | 35 kΩ | 35 kΩ | 45 kΩ |
| ADC | 10 bit, A0 to A5 | 10 bit, A0 to A15 | 12 bit |
| PWM (`analogWrite`) | 3, 5, 6, 9, 10, 11 at 490 Hz (5 and 6: 980 Hz) | 2 to 13, 44 to 46 at 490 Hz | all output pins, 1000 Hz |
| I2C (SDA, SCL) | 18 (A4), 19 (A5) | 20, 21 | 21, 22 |
| SPI (SS, MOSI, MISO, SCK) | 10, 11, 12, 13 | 53, 51, 50, 52 | 5, 23, 19, 18 |
| Built-in LED | 13 | 13 | 2 |
| RAM, flash | 2 kB, 32 kB | 8 kB, 248 kB | 320 kB, 1.25 MB |
| `int` | 16 bit | 16 bit | 32 bit |
| Supply terminal | 5V | 5V | VIN |
| Brown-out | below 4.0 V | below 4.0 V | below 2.9 V |

## ESP32 pins

| GPIO | Function |
|---|---|
| 1, 3 | serial interface (TX, RX) |
| 2, 4, 12 to 15, 25 to 27 | digital, PWM, ADC2 (not while Wi-Fi is active) |
| 5, 16 to 19, 21 to 23 | digital, PWM |
| 25, 26 | additionally DAC |
| 32, 33 | digital, PWM, ADC1 |
| 34, 35, 36, 39 | input only, ADC1, no pull-up |

Use GPIO 32 to 39 for analog sensors in programs with Wi-Fi.

## Electrical behaviour

| Mode | Element in the circuit |
|---|---|
| `OUTPUT` HIGH or LOW | voltage source with output resistance |
| PWM | the same source, switched with duty cycle and frequency |
| `INPUT` | 100 MΩ |
| `INPUT_PULLUP` | pull-up resistor to the logic voltage |

- `digitalRead` returns 1 above 60 % and 0 below 30 % of the logic voltage. In between the last value stays.
- An open input has no defined level. The simulation returns a mains hum pattern and shows a hint in the Device Manager.
- `analogRead` returns voltage / reference x 1023 (or 4095).
- A pin with too much current or voltage collects damage and fails permanently. The message names pin, value and limit.
- A board that loses its supply stops, and its program starts again when the voltage returns.
