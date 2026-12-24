# Automated tests

## Run everything

```powershell
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1 -Godot "C:\path\Godot_v4.8-stable_win64_console.exe"
```

The script runs 24 parts in up to eight processes, prints one line per part and returns exit code 0 only if everything passed. It takes about 20 s. `-Only missions` limits the run, `-Pack <file>` tests an exported pack.

## Run one suite

```powershell
godot --headless --path . res://tests/test_runner.tscn -- --suite=solver
godot --headless --fixed-fps 60 --path . res://tests/test_runner.tscn -- --suite=gameplay --test=scenario_a
```

`--test` selects methods whose name contains the text. The gameplay suite needs `--fixed-fps 60` for repeatable timing.

After a new script with `class_name` or a new asset, run `godot --headless --path . --import` first. `res://tests/check_scripts.tscn` loads every script and reports syntax errors.

## Suites

| Suite | Content |
|---|---|
| `solver` | Ohm's law, networks, short and open circuits, invalid topologies, transients, semiconductors, mains |
| `components` | behaviour, limits and failure of the parts, breadboard, every part fits |
| `compiler` | both languages, error messages, unsupported features |
| `mcu` | GPIO, delay, serial output, endless loop protection, reset, libraries |
| `network` | Wi-Fi, routing, wildcards, retained messages, disconnection, reconnection, invalid messages |
| `industrial` | contactors, protection, motor, PLC instructions, emergency stop |
| `integration` | supply, resistor, LED; Arduino, LED, serial monitor; ESP32, sensor, MQTT, dashboard; saving |
| `tools` | multimeter, oscilloscope, soldering, cabinet wiring, manual |
| `missions` | every assignment: not complete without work, solvable, every fault blocks completion |
| `gameplay` | scenarios A to E in the real main scene with mouse and keyboard events, every control, every screen |

## Rules of the harness

- A suite extends `TestCase` and contains `test_*` methods with `check`, `near` and `equal`.
- `ErrorTrap` collects script errors. A test with a runtime error fails, even if all its assertions passed. A test without assertions fails as well.
- Tests save to `user://test_saves`, never to the folder of the player.

Messages such as "RID allocations were leaked at exit" can appear when a headless process ends. They come from the shutdown of the engine and do not affect the result.

## Visual check

```powershell
godot --path . res://tests/visual/tour.tscn -- --fixed-window --out=C:\temp\shots --steps=menu,rooms,panel,code
```

The tour operates the real game and stores screenshots. The step `rooms` also measures frame times. `res://tests/visual/profile.tscn` measures the cost of single graphics features.
