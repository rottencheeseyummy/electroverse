# Component models

Definitions (pins, sizes, parameters) are in `data/components`, the behaviour is in `scripts/electronics` and `scripts/industrial`. The complete parts list is in [COMPONENT_LIST](COMPONENT_LIST.md).

## Heat and damage

Heating uses one thermal resistance Rth and one time constant τ per part:

```
T(t+dt) = T + (25 °C + P * Rth - T) * (1 - exp(-dt / τ))
```

Failure is gradual. A part first shows a warning with the measured and the permitted value, then its temperature or damage rises, and only then it fails. The message names the cause. Failed parts are open circuits, except where noted.

| Part | Electrical model | Limit and failure |
|---|---|---|
| Resistor | fixed value inside the tolerance band, set once per part | Rth = 105 K / rated power, τ = 3.5 s; burns open at 250 °C |
| Potentiometer | two resistors, minimum 1 Ω | warning above 0.2 W, fails at 200 °C |
| Capacitor | C with series resistance 0.3 Ω (electrolytic) or 0.05 Ω | overvoltage or reverse voltage below -1 V causes damage, then vents |
| Inductor | L with winding resistance | saturation is reported, L stays constant |
| Fuse | 50 mΩ | (I/In)² - 1 is integrated above 1.1 In; 10 x In opens in less than 0.05 s |
| LED | 6 Ω in series with a diode, calibrated to the forward voltage at 20 mA (red 1.9 V, green 2.2 V, blue and white 3.1 V) | above 30 mA average the damage grows with (I/Imax)² |
| Diode, Zener | exponential, series resistance; Zener with exponential breakdown | 200 °C; diodes also fail at their reverse voltage |
| Bipolar transistor | Ebers-Moll, gain β | 175 °C, collector current, base current above 0.2 A |
| MOSFET | square law, threshold Vth, body diode, 50 MΩ gate leakage | 175 °C, warning at 110 °C |
| Linear regulator | output voltage, dropout, current limit; input current equals output current | thermal shutdown at 150 °C, restart below 110 °C; destroyed above its maximum input voltage |
| Buck and boost converter | power balance with efficiency, dropout, current limit | destroyed by reversed input |
| Battery | source voltage falls with the state of charge, internal resistance, capacity in mAh | heats up in a short circuit, vents at 90 °C |
| Bench supply | constant voltage or constant current | limits itself, never fails |
| DC motor | V = Ra·I + Ke·ω, J·dω/dt = Ke·I - load | winding burns at 160 °C, stall is reported |
| Servo | position from the pulse width, limited speed | needs a sufficient supply |
| Relay | coil resistance; pull-in at 75 %, drop-out at 15 % of the nominal voltage | coil burns at 160 °C |
| Relay module | input LED and optocoupler in series, 1 kΩ; needs 3.7 V supply and 1.2 mA | |
| Filament lamp | cold resistance 12 % of the hot value, brightness from the power | above 1.5 times the nominal voltage the filament burns |

LED brightness is the average current divided by 20 mA. With PWM the current is calculated for the on and off phase and averaged by charge.

## Instruments

| Range | Model |
|---|---|
| V DC, V AC | 10 MΩ |
| mA DC | 1 Ω shunt with a fuse |
| A DC | 10 mΩ shunt with a fuse |
| Ω, continuity | 0.4 V source with 1 kΩ, too low to open silicon junctions |
| Diode | 3.3 V source with 1.5 kΩ |

The meter is a part of the circuit. A voltmeter therefore loads high-resistance dividers slightly, and an ammeter across a supply causes a short circuit. Resistance measurements in a powered circuit are rejected.

The oscilloscope shows node voltages against its ground clip. Fast signals come from a separate transient calculation, slow ones from the history of the running simulation. Frequency and peak-to-peak values are calculated from the displayed samples.

## Industrial parts

| Part | Model |
|---|---|
| Three-phase supply | 3 x 230 V, 80 mΩ each; the upstream protection disconnects above 63 A after 0.3 s |
| 24 V supply | runs between 90 V and 265 V input, 5 A limit; destroyed by 400 V |
| Circuit breaker | magnetic trip above 7 x In, thermal trip by integrated I² above 1.13 x In |
| Contactor | closes at 80 %, opens at 40 % of the coil voltage; coil 24 V DC (192 Ω) or 230 V AC |
| Overload relay | heat integral: 1.2 times the setting trips after about 7 minutes, 1.5 times after 2 minutes, 6 times after 4 s; faster if a phase is missing; reset only after cooling |
| Emergency stop | latching, two NC contacts |
| Motor | see below |

### Three-phase motor

1.5 kW, 4 poles, star connection, single-cage equivalent circuit per phase:

R1 = 4.6 Ω, X1 = 5.2 Ω, R2 = 4.2 Ω, X2 = 5.2 Ω, Xm = 125 Ω, synchronous speed 1500 rpm.

The phase voltages are split into positive and negative sequence components. The torque is the difference of both contributions, so a lost phase, unbalance and a reversed phase sequence change starting, current and direction without special cases. The mechanical equation J·dω/dt = T - T_load uses a load that grows with the square of the speed. A jammed motor burns after about 14 s without protection.

## Low voltage and mains

Parts for low voltage fail after 0.15 s if one of their terminals carries more than 50 V AC. Mains parts can only be mounted in the control cabinet and on the installation wall.

## Soldering

`SolderBench` models each joint with the temperatures of the tip and the pad, wetting, flux and solder volume. The joint becomes a resistance in a real circuit with a resistor and an LED. A cold joint therefore has a high resistance, a missing joint is open, and too much solder causes a bridge. A pad is damaged above 330 °C or after 8 s above 250 °C.
