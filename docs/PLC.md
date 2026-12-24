# PLC and ladder logic

`PlcModel` is the device in the control cabinet, `LadderProgram` the program and its evaluator, PLC Studio the editor.

## Device

| | |
|---|---|
| Supply | 24 V DC |
| Inputs I0 to I7 | 4.7 kΩ to terminal 1M, logic 1 above 15 V |
| Outputs Q0 to Q2, Q3 to Q5 | relay contacts, fed by 1L and 2L |
| Memory | M0 to M63, timers T0 to T15, counters C0 to C15 |

Inputs and outputs are ordinary circuit elements. An output closes a contact; whether the contactor pulls in depends on the wiring behind it.

## Scan

Each simulation tick (60 per second) does one scan:

1. read all inputs into the process image
2. solve the rungs from top to bottom, a changed bit is visible in the next rung
3. write the outputs

If two rungs write the same coil, the last one wins.

## Program

A rung has 8 columns and 4 rows. Power enters at the left rail, passes closed contacts, and vertical links join parallel branches.

| Instruction | Function |
|---|---|
| NO, NC | power passes if the bit is 1 or 0 |
| RISE | power passes for one scan after a change from 0 to 1 |
| COIL | bit = power |
| SET, RESET | sets or clears the bit and keeps it |
| TON | done bit after the preset time with power |
| TOF | done bit immediately, off after the preset time without power |
| CTU, CTD | counts rising edges, done bit from the preset value |
| RES | resets a timer or counter |

`validate()` reports invalid addresses, wrong address types, outputs outside the last column, rungs without an output and double coils. PLC Studio leaves the PLC in STOP if there is an error; a double coil is only a warning.

Not supported: analog values, comparisons, arithmetic, jumps, subroutines, function blocks and structured text.

File format (`.ladder`, JSON): `rungs`, each with `comment`, `cells` (`"row,column": {t, a, p}`) and `links` (`"row,column": true`), and an optional `safety_input`.

## Protection has priority

- The emergency stop, the overload contact and the breakers act in the circuit, not in the program. In the reference wiring the emergency stop interrupts the supply of the output group 1L. The contactor drops out even if the program still demands the output.
- `safety_input` names an input that has to be 1. If it is 0, all outputs are switched off after the scan.
- STOP and emergency stop are NC contacts, so a broken wire acts like a pressed button.
- An unlocked emergency stop does not restart the motor: the seal-in contact has opened.

This is a teaching model. It is not a safety PLC, and machine safety in reality requires certified equipment and a risk assessment.
