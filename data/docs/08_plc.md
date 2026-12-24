# PLC and ladder logic
## The scan cycle
The PLC reads all inputs, solves the rungs from top to bottom and then writes the outputs. It repeats this about sixty times per second. The last rung that writes a coil wins, so use each coil only once.

## Instructions
| Symbol | Function |
|---|---|
| NO | power flows if the bit is 1 |
| NC | power flows if the bit is 0 |
| RISE | power flows for one scan when the bit changes from 0 to 1 |
| COIL | bit = power flow of the rung |
| SET, RESET | sets or clears the bit permanently |
| TON | on-delay, T bit is 1 after the preset time |
| TOF | off-delay |
| CTU, CTD | counts rising edges up or down, C bit is 1 from the preset value |
| RES | resets a timer or counter |

## Addresses
I0 to I7 inputs, Q0 to Q5 outputs, M0 to M63 internal relays, T0 to T15 timers, C0 to C15 counters.

## Wiring
- Supply: 24V and 0V
- Inputs: **1M** to 0 V, then +24 V through the contact to I0 to I7
- Outputs are relay contacts: **1L** feeds Q0 to Q2, **2L** feeds Q3 to Q5
- Lead the supply of 1L through the emergency stop. Then the outputs lose their voltage even if the program fails.

## STOP and emergency stop
These buttons are NC contacts. At rest they deliver 1. A broken wire therefore acts like a pressed button. In the program they are drawn as **NO** instructions.
