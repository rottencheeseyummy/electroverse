# Creating assignments

Assignments are data in `data/missions/<level>_<name>.json`. `tools/make_missions.py` writes these files together with the reference solutions for the tests. Change the generator, or edit the JSON files directly and stop using the generator.

## Fields

```json
{
  "id": "l1_first_led",
  "title": "Build your first LED circuit",
  "level": 1,
  "kind": "graded",
  "bench": "basic_a",
  "context": "Why the task matters",
  "objective": "What has to be achieved",
  "needs": {"resistor": 1, "led": 1},
  "expected": "Expected behaviour",
  "hints": ["first hint", "second hint"],
  "xp": 90,
  "credits": 40,
  "checks": [{"text": "The LED lights", "expr": "lit('led') >= 1"}],
  "quality": [{"text": "Series resistor between 150 and 680 Ω", "expr": "param('resistor', 'ohms') >= 150", "weight": 15, "why": "Reason shown in the report"}],
  "explain": "Explanation after success"
}
```

| Field | Values |
|---|---|
| `kind` | `guided` (lesson), `graded`, `trouble` (troubleshooting), `project` |
| `bench` | `basic_a`, `basic_b`, `adv_a`, `adv_b`, `iot_a`, `iot_b`, `install_a`, `ind_a` |
| `checks` | all must be true to complete the assignment |
| `quality` | affects the score by its weight, not the completion |
| `setup` | circuit that is prepared at the start: `parts`, `wires`, `controls`, programs |
| `faults` | list for troubleshooting; one of them is chosen at the start |

Options of a check: `hold` (seconds the condition must stay true), `latch` (once true, it stays true), `after` (index of a check that must be true first).

## Conditions

Conditions are Godot expressions on `scripts/objectives/mission_context.gd`. They can only call the functions of this class, and each function reads the running simulation. Frequently used functions:

| Topic | Functions |
|---|---|
| Circuit | `lit(type)`, `led_min_ma()`, `led_max_ma()`, `across(type)`, `pin_v(type, pin, ref)`, `connected(type, pin, type, pin)`, `param(type, name)` |
| Supply and faults | `psu_volts()`, `psu_ma()`, `faults()`, `has_fault(code)`, `destroyed()` |
| Instruments | `meter_in(mode, low, high)`, `meter_on(type)`, `scope_vpp(channel)`, `scope_freq(channel)`, `answer_near(id, value, tolerance)` |
| Programs | `program_running()`, `toggle_rate(pin)`, `pin_high(pin)`, `serial_has(text)`, `servo_angle()`, `display_text()` |
| Network | `board_online()`, `published(topic)`, `payload(topic)`, `commands(topic)`, `dashboard_shows(topic)` |
| Industrial | `rpm(type)`, `motor_dir()`, `estop_latched()`, `interlocked()`, `plc_running()`, `plc_out(n)`, `plc_count(n)` |

A new function belongs into `MissionContext` and must derive its result from the simulation.

## Faults

Each fault has an operation, its own progressive `hints` and an `explain` text that is shown only after the repair:

```json
{"op": "open", "a": "PS1.-", "b": "BB1.tn1", "hints": ["..."], "explain": "..."}
```

| `op` | Effect |
|---|---|
| `open` | removes a wire |
| `move`, `swap` | plugs a wire into the wrong terminal, exchanges two wires |
| `flip` | turns a part by 180° |
| `short` | adds a wire |
| `param`, `state` | wrong value, switch position or a destroyed part |
| `source`, `source_draft` | error in the program, uploaded or only in the editor |
| `ladder` | wrong instruction in the PLC program |
| `network` | changed SSID, password, router or broker state |

## Test

Each assignment needs a reference solution in `tests/fixtures/solutions.json` (parts, wires, steps). The suite `missions` checks:

1. An assignment is not complete without any work.
2. The reference solution completes it.
3. Every fault prevents completion until it is repaired.
4. All expressions are valid, and all parts exist and are unlocked at that level.
