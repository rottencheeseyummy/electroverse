# Pins of the boards
| | Uno | Mega | ESP32 |
|---|---|---|---|
| Logic level | 5 V | 5 V | 3.3 V |
| Digital pins | 0 to 13 | 0 to 53 | IO numbers |
| PWM | 3 5 6 9 10 11 | 2 to 13, 44 to 46 | all outputs |
| Analog inputs | A0 to A5, 10 bit | A0 to A15, 10 bit | ADC1: 32 to 39, 12 bit |
| I2C | A4 SDA, A5 SCL | 20 SDA, 21 SCL | 21 SDA, 22 SCL |
| SPI (SCK MISO MOSI) | 13 12 11 | 52 50 51 | 18 19 23 |
| Built-in LED | 13 | 13 | 2 |

## Limits
- A pin should not deliver more than 20 mA. 40 mA is the absolute limit.
- Motors, relays and lamps always need a transistor or a relay module and their own supply.
- **ESP32:** more than 3.6 V at an input damages the pin. Use a voltage divider for 5 V signals.
- **ESP32:** IO34, 35, 36 and 39 are inputs only and have no pull-up.
- **ESP32:** the ADC2 pins (0, 2, 4, 12 to 15, 25 to 27) do not measure while Wi-Fi is active.

## Common ground
Every signal needs a return path. If a module has its own supply, connect both grounds. A relay contact is the exception, because it separates both circuits.
