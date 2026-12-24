# Sensors

Sensors read `SimEnvironment`, the physical surroundings of a bench. The 3D world writes these values, and a sensor converts them into a voltage, a logic level or an answer to a bus request. A sensor without a sufficient supply delivers nothing.

## Where the values come from

| Quantity | Influence in the 3D world |
|---|---|
| Temperature | heat gun within 60 cm and ±28° of the sensor, delay about 7 s |
| Humidity | falls by 1.1 % per degree of heating |
| Illuminance | room light switch, flashlight (inverse square of the distance) |
| Distance, obstacle | nearest object in front of the sensor, beam ±7.5° |
| Movement | the player moves near the bench |
| Soil moisture | watering can, water pump, slow drying |
| Magnetic field | magnet, inverse cube of the distance |
| RFID card | card within 6 cm |
| Work-piece | conveyor in the workshop |
| Gas, rain | constant (300 ppm, 0 %) unless set in the Environment tab |

In the **Environment** tab of a bench each quantity can be switched to manual and set with a slider, as in a climate chamber. Switching it back returns to the values of the world.

## Transfer functions

| Sensor | Output |
|---|---|
| LDR | R = 15 kΩ · (E / 10 lx)^-0.7, between 100 Ω and 1 MΩ |
| LM35 | 10 mV/°C, from 0 °C up to supply minus 1 V |
| HIH-4030 | Vcc · (0.0062 · RH + 0.16) |
| TEMT6000 light sensor | 5 mV/lx, up to supply minus 0.2 V |
| Soil moisture | 2.8 V (dry) to 1.2 V (wet), linear |
| Rain | Vcc · (1 - 0.82 · intensity), digital output with threshold |
| MQ-2 gas | Rs / R0 = 9.83 · (ppm / 574)^(-1 / 2.222) · 0.35 against the load resistor; heater needs 15 s |
| DHT11 | whole degrees and percent, 0 to 50 °C, 20 to 90 %, one reading per second |
| DHT22 | 0.1 resolution, -40 to 80 °C, 0 to 100 %, one reading every 2 s |
| HC-SR04 | echo pulse = 2 · distance / speed of sound, 2 to 400 cm; the speed of sound depends on the temperature. TRIG must be HIGH for at least 10 µs |
| PIR | HIGH (3.3 V) during movement and for the hold time (3 s) |
| IR obstacle | LOW when an object is nearer than the set range (12 cm) |
| Hall A3144 | open collector, LOW above 10 mT; needs a pull-up resistor |
| RC522 RFID | card number over SPI |

Which sensors exist and their terminals are listed in [COMPONENT_LIST](COMPONENT_LIST.md).

## Errors

| Situation | Result |
|---|---|
| DHT without supply, data line or shared ground | `isnan()` is true; MicroPython raises an exception |
| DHT read too often | the previous value is returned |
| HC-SR04 without echo | `pulseIn` returns 0 after its timeout |
| RC522 wired to the wrong pins | no card is found |
| analog output not connected | floating input, see [GPIO_MAPPING](GPIO_MAPPING.md) |

Bus sensors check the real connections. The data line has to be connected to the pin that the program names, and supply and ground must be correct.
