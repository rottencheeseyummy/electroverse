# ELECTROVERSE

A first-person 3D simulator for electrical engineering, electronics, microcontrollers, IoT and industrial automation, made with Godot 4.8, GDScript and Blender.

Every value on a display comes from the simulation: an LED lights because the circuit solver finds a current, a relay clicks because its coil voltage is high enough, and a dashboard shows a number because a message arrived through the simulated broker.

![Breadboard with a lit LED and meter probes](docs/images/bench.jpg)

## Download

Ready-to-play builds are on the [Releases page](https://github.com/rottencheeseyummy/electroverse/releases/latest).

| System | File | Start |
|---|---|---|
| Windows 10/11, 64 bit | `ELECTROVERSE-1.0.0-windows-x64.zip` | extract everything, run `ELECTROVERSE.exe` |
| Linux, 64 bit | `ELECTROVERSE-1.0.0-linux-x64.tar.gz` | extract everything, run `./ELECTROVERSE.x86_64` |

A graphics card with Vulkan support is required. The Windows program is not signed, so SmartScreen may show a warning at the first start.

## Mulai cepat (Bahasa Indonesia)

1. Unduh file ZIP Windows dari halaman [Releases](https://github.com/rottencheeseyummy/electroverse/releases/latest), ekstrak semua isinya, lalu jalankan `ELECTROVERSE.exe`.
2. Pilih **Free Practice** untuk mencoba semua komponen, atau **New Game** untuk mode karier.
3. Dekati meja kerja dan tekan **E**. Pilih komponen di panel kiri, klik lubang breadboard, lalu gunakan alat **Wire** untuk memasang kabel.
4. Dekati komputer dan tekan **E** untuk membuka ELECTRO OS (Code Studio, PLC Studio, IoT Dashboard, dan lainnya).

Teks di dalam game memakai bahasa Inggris. Panduan pemain ada di dalam game: ELECTRO OS, aplikasi **Documentation**.

## Screenshots

| | |
|---|---|
| ![Code Studio](docs/images/code-studio.jpg) Code Studio | ![Circuit Designer](docs/images/circuit-designer.jpg) Circuit Designer |
| ![Control cabinet](docs/images/control-cabinet.jpg) Control cabinet | ![PLC Studio](docs/images/plc-studio.jpg) PLC Studio |
| ![IoT Dashboard](docs/images/iot-dashboard.jpg) IoT Dashboard | ![Soldering station](docs/images/soldering.jpg) Soldering station |
| ![IoT lab](docs/images/iot-lab.jpg) IoT lab | ![Main menu](docs/images/menu.jpg) Main menu |

## Run from source

Blender and Python are only needed to rebuild models and data.

| Task | Command (in this folder) |
|---|---|
| Play | import `project.godot` in Godot 4.8 and press F5 |
| Test | `powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1 -Godot <path to godot console exe>` |
| Export | see [docs/BUILD_EXPORT.md](docs/BUILD_EXPORT.md) |

## Controls

| Key | Function |
|---|---|
| W A S D, mouse | walk and look |
| Shift, C, Space | sprint, crouch, jump |
| E | interact, pick up |
| Left / right mouse button | primary / secondary action of the tool; at a bench the right button orbits the camera |
| R | rotate the held or selected part |
| Tab | inventory and parts store |
| 1 to 5 | bench tools: hand, wire, meter probes, scope probes, cutter |
| Z, Delete | undo on the bench, remove part or wire |
| J | assignment journal |
| Esc | close the current screen, pause |

All keys can be changed in Settings, Controls.

## Content

- 11 rooms: reception, corridor, classroom, basic and advanced electronics labs, IoT lab, computer room, installation area, industrial workshop, storage, presentation area
- 82 component types, from resistor to PLC ([docs/COMPONENT_LIST.md](docs/COMPONENT_LIST.md))
- 43 assignments in 6 levels, 28 faults for troubleshooting, 13 lessons with quizzes
- Arduino Uno, Arduino Mega and ESP32 with real compilers for a C++ subset and a MicroPython subset
- ELECTRO OS with 12 applications
- 230 V and 400 V panels, contactors, protection, a three-phase motor and a PLC with a ladder editor

## Repository

| Folder | Content |
|---|---|
| `scripts`, `scenes` | game code and scenes |
| `data` | components, assignments, lessons, example programs, in-game manual |
| `assets` | models (glTF), textures, icons, sounds |
| `blender` | Blender scripts and `.blend` files |
| `tests` | automated tests |
| `tools` | data, texture and sound generators, test script |
| `docs` | technical documentation |

## Documentation

| Document | Content |
|---|---|
| [ARCHITECTURE](docs/ARCHITECTURE.md) | layers, data flow, folders, update loops, save files |
| [CIRCUIT_SOLVER](docs/CIRCUIT_SOLVER.md) | mathematics of the DC, transient and mains solvers |
| [COMPONENT_MODELS](docs/COMPONENT_MODELS.md) | equations, ratings and failure behaviour |
| [PROGRAMMING](docs/PROGRAMMING.md) | supported language subsets and their limits |
| [GPIO_MAPPING](docs/GPIO_MAPPING.md) | pins of the three boards |
| [SENSORS](docs/SENSORS.md) | transfer functions and what influences each sensor |
| [IOT](docs/IOT.md) | network, broker, error codes |
| [PLC](docs/PLC.md) | ladder logic, scan cycle, safety |
| [BLENDER_PIPELINE](docs/BLENDER_PIPELINE.md) | models, materials, textures, sounds |
| [ADDING_COMPONENTS](docs/ADDING_COMPONENTS.md) | step by step with an example |
| [CREATING_MISSIONS](docs/CREATING_MISSIONS.md) | data format, conditions, faults |
| [TESTING](docs/TESTING.md) | automated tests |
| [BUILD_EXPORT](docs/BUILD_EXPORT.md) | Windows and Linux builds |
| [LIMITATIONS](docs/LIMITATIONS.md) | what is simplified or missing |

## Safety

The mains and three-phase areas are a virtual training system. Never use wiring from this game as a template for a real installation.

## License

Code, models, textures, sounds and documentation are released under the [MIT License](LICENSE). The game runs on the [Godot Engine](https://godotengine.org/license), which has its own MIT license; its text is included in the release files.
