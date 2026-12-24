# Measuring
## Multimeter
| Range | Connection | Typical mistake |
|---|---|---|
| V DC, V AC | parallel to the part | wrong range: a DC range shows 0 for mains voltage |
| mA DC, A DC | in series, the circuit is opened | connected across a source: the fuse blows |
| OHM | without supply | other parts in parallel falsify the value |
| CONT | without supply | beeps below 50 Ω |
| DIODE | without supply | shows the forward voltage, reversed: OL |

**OL** means over limit: the value is larger than the range, or there is no connection.

A negative sign means that the red probe has the lower potential.

## Oscilloscope
A voltmeter shows a number, an oscilloscope shows the course over time.
- **Time per division:** choose it so that two or three periods are visible.
- **Volts per division:** the signal should fill about two thirds of the height.
- **Trigger level:** place it between the lowest and the highest value. Without a trigger the picture runs.
- **GND** belongs to the ground of the circuit.

## Finding faults
1. Start at the source. Is the supply voltage there?
2. Follow the path to the load. Between the last point with voltage and the first point without it lies the interruption.
3. Halve the search area instead of checking every wire.
4. Change only one thing at a time and measure again.
