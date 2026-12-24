# Limitations

## Simulation

- Time steps are 4 to 17 ms in normal operation. Fast processes are calculated separately for PWM, signal generators and the oscilloscope. Oscillating circuits with capacitors and inductors are damped by the integration method.
- Transistors have no capacitances. Switching losses and edge shapes do not exist.
- Wires have a small fixed resistance, no inductance or capacitance. There is no interference between wires.
- Converters and regulators are modelled from the outside, not by their internal circuit.
- Each part has one temperature and one time constant. Parts do not heat each other.
- Mains circuits are calculated in the steady state at 50 Hz. Switching transients and arcs are missing.
- Radio propagation is not simulated. All rooms are within reach of the router.

## Boards and programs

- Two language subsets, see [PROGRAMMING](PROGRAMMING.md). Real sketches with structs, classes or register access do not compile.
- A board executes about 144 000 instructions per second.
- I2C and SPI are checked for correct wiring and answered at library level. The oscilloscope does not show their bits.
- No EEPROM, no Bluetooth, no web server, no HTTP, no deep sleep, no FreeRTOS tasks.

## Industrial automation

- One PLC type with digital inputs and outputs, ladder logic only.
- One motor size. No frequency converter, no star-delta motor terminals.
- The control cabinet draws wires in ducts automatically. The path has no influence on the circuit.

## Game

- The language of the interface is English.
- There is no controller support and no multiplayer.
- Parts are picked and placed with the mouse. There is no hand model.
- Not tested on macOS. The Linux build passes the simulation tests and the five main scenarios on Ubuntu without a display; its graphics have not been tested.
