# MicroPython: ESP32 + DHT22 on IO4, publishes by MQTT.
import network, time, dht
from machine import Pin
from umqtt.simple import MQTTClient

wlan = network.WLAN(network.STA_IF)
wlan.active(True)
wlan.connect('ELECTRO-LAB', 'electro2026')
while not wlan.isconnected():
    time.sleep_ms(250)
print('IP', wlan.ifconfig()[0])

sensor = dht.DHT22(Pin(4))
client = MQTTClient('esp32-python', '192.168.10.10')
client.connect()

while True:
    time.sleep(2)
    try:
        sensor.measure()
        t = sensor.temperature()
        client.publish('lab/temperature', '{:.1f}'.format(t))
        print('Temperature', t)
    except OSError as e:
        print('Sensor error', e)
