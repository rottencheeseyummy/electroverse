# MicroPython on the ESP32: LED with a resistor from IO2 to GND.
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
    print('blink', count)
