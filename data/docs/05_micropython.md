# MicroPython on the ESP32
Files with the ending **.py** are compiled by a separate compiler for a **subset inspired by MicroPython**. They only run on the ESP32.

```python
from machine import Pin
import time

led = Pin(2, Pin.OUT)
count = 0

while True:
    led.value(1)
    time.sleep(0.5)
    led.value(0)
    time.sleep(0.5)
    count += 1
    print("blink", count)
```

## Modules
| Module | Content |
|---|---|
| machine | Pin, ADC, PWM |
| time | sleep, sleep_ms, sleep_us, ticks_ms, ticks_us, ticks_diff, time |
| dht | DHT11, DHT22 |
| network | WLAN, STA_IF |
| umqtt.simple | MQTTClient |
| random, math | randint, sqrt, pi |

## Language
Supported: numbers, strings, lists, dictionaries, functions, global, if, while, for with range or a list, try and except, f-strings, print with sep and end.

Not supported: class, lambda, with, yield, async, finally, list comprehensions and keyword arguments for your own functions.
