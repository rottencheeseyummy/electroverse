# Network and MQTT

`scripts/networking/network_sim.gd` simulates a local network. Messages are queued packets with latency. Nothing is copied from a device to a widget directly.

## Default network

| | |
|---|---|
| SSID, password | `ELECTRO-LAB`, `electro2026` |
| Router | 192.168.10.1, DHCP from .100, at most 32 clients |
| Broker | `broker.local`, 192.168.10.10, port 1883 |
| ELECTRO OS computer | 192.168.10.20, wired |
| Broker login (if switched on) | `student` / `electro` |

These are invented values for the game. SSID, password, power and authentication can be changed in the Network Manager or at the router in the IoT laboratory.

## Wi-Fi

`WiFi.begin()` starts the association, which takes 1.1 s. The board then has an address or an error:

| `WiFi.status()` | Cause |
|---|---|
| 3 | connected |
| 1 | network name not found, router off |
| 4 | wrong password |
| 5, 6 | connection lost, not connected |

After a lost connection a board tries again every 3 s. The MQTT session is not restored automatically; the program must reconnect, as on real hardware.

## Broker

- Topics have up to 128 characters, payloads up to 1024.
- Filters support `+` (one level) and `#` (all following levels, only at the end).
- **Retained** messages are stored and sent to new subscribers. An empty retained message deletes the entry.
- **Last will** is published when a client disappears without a disconnect.
- A second client with the same id replaces the first one.
- Keep-alive: a program that does not call `client.loop()` for 25 s loses its session.
- There is one quality of service: a message is delivered once if the receiver is online (QoS 0).

| `client.state()` | Cause |
|---|---|
| 0 | connected |
| -2 | no network or wrong port |
| -4 | no answer: broker off, wrong address, other network (3 s timeout) |
| 2 | client id empty or rejected |
| 4, 5 | wrong user or password, login missing |

An invalid topic is rejected and logged. The log in the Network Manager and the terminal commands `stations`, `ping`, `scan` and `mqtt topics` help with troubleshooting.

## Dashboard

`DashboardModel` is an MQTT client of its own. Widgets (value, graph, gauge, state lamp, switch, slider, button, log) hold a topic filter and show only delivered payloads with their age. Controls publish messages. Widgets can have an upper and lower limit that raises an alert.

## Example

`data/projects/examples` contains complete programs: temperature with DHT22 (C++ and Python), smart light, smart door, plant watering, motion alarm and weather node. They are installed in ELECTRO OS under `/Examples`.
