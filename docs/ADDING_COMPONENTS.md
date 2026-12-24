# Adding a component

A component consists of a definition, a behaviour class and a 3D model. This example adds an NTC thermistor.

## 1. Definition

Add a line to the list `sensors` in `tools/make_component_data.py`:

```python
bb("ntc", "NTC thermistor 10 k", "Sensors", "Resistance falls with temperature: 10 kΩ at 25 °C.",
   "RT", "ntc", ["1", "2"], [(0, 0), (1, 0)], [5.2, 9, 4.4],
   {"beta": par(3950, "K", 2000, 5000, "B value")}, level=3, symbol="resistor", mesh="ldr"),
```

Write the JSON files:

```powershell
python tools/make_component_data.py data/components
```

| Field | Meaning |
|---|---|
| `id`, `ref` | unique type name, prefix of the part number (`RT1`) |
| `model` | key of the behaviour class |
| `mount` | `breadboard`, `bench` or `panel`; set by the helpers `bb`, `bench`, `panel` |
| `pins`, `footprint` | terminals in millimetres, holes as (column, row) steps from the first pin |
| `size` | bounding box in millimetres, used for placing and picking |
| `params` | values the player can change, with unit and limits |
| `controls` | knobs and switches: `momentary`, `toggle`, `knob`, `select` |
| `level` | career level that unlocks the part |
| `symbol` | schematic symbol, see `scripts/os/sch_symbols.gd` |
| `mesh` | model in `assets/models/components`; the default is the `id` |

In a breadboard footprint every pin must hit a hole, and pins that are not connected inside the part must not share a column on the same side of the centre channel.

## 2. Behaviour

Add a class to `scripts/electronics/sensor_models.gd`:

```gdscript
class NtcModel:
	extends ComponentModel
	var el: CircuitElement

	func _ohms() -> float:
		var kelvin := sim.env.get_value("temperature") + 273.15
		return 10000.0 * exp(inst.num("beta", 3950.0) * (1.0 / kelvin - 1.0 / 298.15))

	func build(b: NetBuilder) -> void:
		el = b.resistor(b.node("1"), b.node("2"), _ohms())

	func on_tick(_dt: float) -> void:
		var r := _ohms()
		if absf(r - el.value) > el.value * 0.002:
			el.set_value(r)

	func readouts() -> Array:
		return [["Resistance", fmt(el.value, "Ω")], ["Voltage", fmt(el.v, "V")]] if el else []
```

Register it in `scripts/electronics/model_registry.gd`:

```gdscript
"ntc": return SensorModels.NtcModel.new()
```

Rules for models:

- `build()` creates the primitives and is called again after every change of the wiring. Keep persistent values in `inst.state`, not in variables of the class.
- Change values with `set_value()`, `set_enabled()` or `set_source()`. These calls mark the circuit for a new solution.
- Set `wants_steps = true` in `setup()` if the model has to average current or power over the steps (`on_step`).
- Use `warn()` for exceeded ratings and `fail()` for destruction, with the measured value and the permitted value in the text.
- `heat()` provides the thermal model.
- `readouts()` and `visual()` only report solved values.
- Low-voltage and mains parts use different primitives: `resistor` and `source` for DC, `ac_load` and `ac_source` for mains, `contact` and `any_resistor` for both.

## 3. 3D model

Add the part to `blender/components.py` and run the script, or reuse an existing model with `mesh`, as above. See [BLENDER_PIPELINE](BLENDER_PIPELINE.md).

## 4. Test

Add the expected behaviour to `tests/unit/test_components.gd`:

```gdscript
func test_ntc() -> void:
	var s := sim_new()
	wire_up(s, {"V1": ["ideal_vsource", {"volts": 5.0}], "R1": ["resistor", {"ohms": 10000, "tolerance": 0}], "RT1": ["ntc"]},
		[["V1.+", "R1.1"], ["R1.2", "RT1.1"], ["RT1.2", "V1.-"]])
	s.env.set_value("temperature", 25.0)
	run_for(s, 0.1)
	near(s.voltage_between("RT1.1", "RT1.2"), 2.5, 0.01, "half the voltage at 25 °C")
```

Run the suites `components` and `tools`. They also check that every definition is complete, has a model, and fits into the breadboard.
