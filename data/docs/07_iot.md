# Network and MQTT
## The laboratory network
| | |
|---|---|
| Network name | ELECTRO-LAB |
| Password | electro2026 |
| Broker | broker.local (192.168.10.10), port 1883 |

## How MQTT works
A **client** connects to the **broker**, publishes messages to a **topic** or subscribes to topics. The sender does not know the receivers.

- Topics are levels separated by slashes: home/kitchen/temperature
- Subscriptions may contain wildcards: **+** stands for one level, **#** for all following levels.
- Messages may never be published to a topic with a wildcard.
- A **retained** message is stored and delivered to every new subscriber immediately.
- The **last will** is sent by the broker when a client disappears without saying goodbye.
- Every client needs its own name. If a second client uses the same name, the broker disconnects the first one.

## Error numbers
| Message | Meaning |
|---|---|
| WiFi.status() = 1 | network name not found |
| WiFi.status() = 4 | password rejected |
| WiFi.status() = 5 or 6 | connection lost or not connected |
| mqtt.state() = -2 | broker not reachable |
| mqtt.state() = -4 | broker does not answer |
| mqtt.state() = 4 or 5 | user name or password wrong, not authorised |

## Dashboard
A widget subscribes to its topic. It only shows what the broker delivers. If a value is missing, check the sender in the log of the Network Manager first.
