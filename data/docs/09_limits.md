# What the simulation calculates
## Circuit
- DC circuits are solved by modified nodal analysis. Diodes, LEDs and transistors are solved by Newton iteration.
- Capacitors, inductors and relays are calculated in time steps.
- Mains and three-phase circuits are calculated with complex phasors at 50 Hz.
- Pulse width modulation is calculated separately for the on and off phase and then averaged for slow parts.

## Simplifications
- Wires have a small fixed resistance. Inductance and capacitance of wires are neglected.
- Transistors use a simplified Ebers-Moll or square-law model without capacitances. Switching edges are therefore ideal.
- Regulators and converter modules are modelled by voltage, limit current, dropout and efficiency, not by their inner circuit.
- The three-phase motor is a steady-state model with inertia. It reproduces starting current, slip, load, phase loss and direction of rotation.
- Temperature is calculated with one thermal resistance and one time constant per part.
- Programs run at a fixed number of steps per second, slower than a real processor. The timing of delay, millis, tone and servo pulses is exact.
- Radio waves are not simulated. Range and signal strength are simplified.

These models are sufficient to learn how circuits behave. They do not replace a professional design tool, and never a safety check.
