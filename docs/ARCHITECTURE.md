# Architecture

## Layers

```
 World, player, UI, ELECTRO OS        scripts/world  player  interaction(view)  ui  os
        |  reads state, sends commands
 Game (autoload)                      scripts/core/game.gd
        |  owns benches, career, missions, network, virtual disk, solder bench
 Bench                                scripts/interaction/bench.gd
        |  parts and wires of one workplace, physical surroundings of its sensors
 CircuitSimulation                    scripts/circuits/circuit_simulation.gd
        |  time, component models, faults
 CircuitGraph -> NetBuilder -> MnaSolver / PhasorSolver
```

Lower layers never know the layers above them. The simulation, the compilers, the network and the missions are plain `RefCounted` classes and run without a scene, which is why most tests need no window.

**One source of truth.** A bench owns exactly one `CircuitGraph`. The 3D bench (`Workstation`), the Circuit Designer (`SchematicView`), the instruments and the missions all read and edit this object. A wire exists only as an entry in the graph; the 3D cable is drawn from that entry and never creates a connection.

## Autoloads

| Name | Responsibility |
|---|---|
| `Settings` | options and key bindings, stored in `user://settings.cfg` |
| `Sfx` | sounds; plays them only in response to simulation events |
| `Game` | session state, benches, career, missions, network, saving |

`Game.reset()` and `Game.from_dict()` replace all benches. Afterwards `main.build_world()` must rebuild the 3D world, because every `Workstation` holds a reference to its bench.

## Folders

| Folder | Content |
|---|---|
| `scripts/circuits` | graph, solvers, breadboard, component library, waveform capture |
| `scripts/electronics`, `scripts/industrial` | behaviour of the components, ladder program, PLC |
| `scripts/microcontrollers` | board model and pin maps |
| `scripts/programming` | lexer, parsers, compilers, virtual machine, libraries |
| `scripts/networking` | Wi-Fi, MQTT broker, dashboard data |
| `scripts/objectives`, `scripts/progression` | missions, fault injection, project review, career |
| `scripts/world`, `scripts/player`, `scripts/interaction` | building, 3D parts and wires, player |
| `scripts/ui`, `scripts/os` | HUD, dialogs, bench interface, ELECTRO OS |
| `data` | component definitions, missions, lessons, manual, examples, world layout |
| `tools`, `blender` | generators for data, textures, sounds and models |
| `tests` | see [TESTING](TESTING.md) |

## Interfaces between the systems

| Interface | Members |
|---|---|
| `CircuitGraph` | `add_component`, `connect_terminals`, `why_not_connect`, `plug`, `remove_connection`, `set_param`, `to_dict`, `from_dict`; signals `topology_changed`, `component_added`, ... |
| `CircuitSimulation` | `tick(dt)`, `voltage_between(a, b)`, `solve_dc()`, `faults`, `env`, `network`; signals `event`, `component_failed`, `faults_changed` |
| `ComponentModel` | `build(NetBuilder)`, `on_step(h)`, `on_tick(dt)`, `set_control`, `get_control`, `readouts()`, `visual()` |
| `Bench` | `place`, `place_plugged`, `connect_wire`, `remove`, `undo`, `objects`, `overrides` |
| `McuModel` | `compile`, `upload`, `reset_board`, `serial_text`, `pins` |
| `NetworkSim` | `wifi_begin`, `mqtt_connect`, `publish`, `subscribe`, `tick` |
| `MissionRunner` | `start`, `progress_changed`, `completed` |

Terminals are addressed as `"<component id>.<pin>"`, for example `R1.1`, `U1.13` or `BB1.a10`.

## Update loops

| Loop | Rate | Work |
|---|---|---|
| `Game._physics_process` | 60 Hz | network, every bench with parts, dashboard, missions |
| program of a board | inside the bench tick | up to 2400 instructions per tick, the circuit is solved again whenever a pin changes |
| rendering | display rate | reads `visual()`; never solves a circuit |
| oscilloscope capture | on demand | a separate transient run, spread over several frames |
| mission conditions | 5 Hz | expressions on the live simulation |

A circuit without changes, capacitors, inductors or signals is not solved again. Islands (independent sub-circuits) are solved separately.

## Save files

`user://saves/career.json` and `user://saves/practice.json`: `{format, version, checksum, payload}`. The file is written to a temporary name, read back, and only then replaces the old one, which stays as `.bak`. If the checksum of the main file is wrong, the backup is loaded and the player is told. Unknown parts are skipped and reported. The payload contains the player, career, stock, all benches with circuits, parameters, component state and programs, the network, the dashboard, the virtual disk, the solder bench, the active mission, room lights and the open windows of ELECTRO OS.

Increase `SaveSystem.VERSION` and add a migration step when the payload changes in an incompatible way.
