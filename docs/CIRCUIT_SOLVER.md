# Circuit solver

## Overview

Component models are expanded by `NetBuilder` into primitive elements. Two solvers work on them:

| Solver | Used for | Result |
|---|---|---|
| `MnaSolver` | DC and transient circuits | node voltages, branch currents |
| `PhasorSolver` | 230 V and 400 V, 50 Hz | complex RMS voltages and currents |

Parts such as contacts, fuses and lamps exist in both networks, so the same contactor can switch 24 V DC or 400 V AC. Digital logic (programs, PLC) is a third layer: it reads solved voltages and changes elements.

## Modified nodal analysis

For the unknown node voltages **v** and the currents **j** of ideal voltage sources:

```
| G  B | | v |   | i |
| BT 0 | | j | = | e |
```

- A resistor R between nodes a and b adds g = 1/R to G[a][a] and G[b][b] and -g to G[a][b] and G[b][a].
- A current source adds its current to the right side.
- A source with internal resistance is stamped as its Norton equivalent and needs no extra row.
- An ideal source gets a row in B.

The system is solved by Gaussian elimination with partial pivoting (`LinearSolver`). Circuits in the game have up to about a hundred nodes, for which a dense matrix is sufficient.

**Islands.** A union-find pass splits the network into independent sub-circuits. Each island gets its own reference node: a ground terminal if there is one, otherwise the negative pole of a source. A circuit without ground is therefore solvable and is only reported as floating. A small conductance GMIN = 1e-12 S from every node to the reference keeps nodes behind open switches defined.

## Nonlinear parts

Newton-Raphson with companion models. In every iteration a diode is replaced by

```
gd = Is / (n VT) * exp(vd / (n VT))        Id = Is * (exp(vd / (n VT)) - 1)
Ieq = Id - gd * vd
```

- Junction voltages are limited between iterations as in SPICE (`_pnjlim`), otherwise the exponential overflows.
- Convergence: every node changes by less than 1 µV + 1e-6 of its value; at most 120 iterations.
- After 40 iterations the change per step is limited to 2 V.
- If Newton fails, the circuit is solved again with a shunt of 1 mS and 1 µS at every node, and that result is the starting point for the real circuit.
- Bipolar transistor: Ebers-Moll transport model. MOSFET: square law with triode and saturation regions, symmetrical in drain and source.
- Current-limited sources and regulators switch between constant voltage and constant current; a changed mode starts another iteration.

## Transients

Backward Euler with step h:

```
capacitor:  g = C / h     Ieq = g * v(t-h)
inductor:   g = h / L     Ieq = i(t-h)
```

Backward Euler is stable for every step size but damps oscillations. Resonant circuits therefore decay faster than in reality, most visibly when the period is close to the step.

In `solve_dc()` a capacitor is open and an inductor is a 0.1 mΩ connection.

### Time steps

| Situation | Steps |
|---|---|
| static circuit | solved only after a change |
| capacitors or inductors | 4 steps per tick (about 4 ms each) |
| program changes a pin | the circuit is solved for each distinct pin state, at most 14 times per tick |
| PWM | one solution per section of the duty cycle; parts see the on and off state and average the current |
| signal generator | 16 steps over one real period represent the whole tick |

The oscilloscope and the AC range of the multimeter do not use these coarse steps. `WaveformCapture` saves the state, runs a separate transient with 320 samples over the selected window, and restores the state.

## Mains and three-phase circuits

`PhasorSolver` solves (G + jB) V = I as a real system of twice the size. Sources are 230 V behind 80 mΩ with phase angles of 0, -120 and +120 degrees. The motor is an impedance that depends on the slip, see [COMPONENT_MODELS](COMPONENT_MODELS.md).

## Errors

| Code | Meaning |
|---|---|
| `singular` | no unique solution, for example two ideal sources in parallel |
| `no_convergence` | Newton iteration failed; all values of this island are set to zero and a fault is shown |
| `short`, `current_limit` | a source delivers its limit current |
| `mains_on_elv` | a low-voltage part touches 230 V; it is destroyed after 0.15 s |
| `unconnected`, `open_pin`, `floating` | static review of the wiring, shown in the Diagnosis tab |

## Reference results

These cases are checked by `tests/unit/test_solver.gd`:

| Circuit | Expected |
|---|---|
| 5 V, 1 kΩ | 5 mA, 5 V, 25 mW |
| series, parallel and mixed resistors, divider, Wheatstone bridge | calculated values |
| current source and superposition | calculated values |
| RC and RL transients | time constants RC and L/R |
| RC low-pass | attenuation at a known frequency |
| short circuit, open circuit, conflicting ideal sources, empty and floating circuits | reported, no crash |
| diode, LED colours, Zener diode, reversed polarity | forward voltages, no reverse current |
| bipolar transistor, MOSFET, regulator, converters | operating regions and power balance |
| bench supply | change from constant voltage to constant current |
| three-phase source | 230 V phase, 400 V line voltage |
