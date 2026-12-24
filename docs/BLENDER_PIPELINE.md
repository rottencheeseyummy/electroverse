# Blender asset pipeline

All models are built by Python scripts in Blender. The scripts are the source; the `.blend` files in `blender/src` are saved by them for viewing and manual work.

| Script | Result |
|---|---|
| `blender/components.py` | electronic parts, boards, instruments |
| `blender/industrial.py` | switchgear, motor, PLC, installation parts |
| `blender/props.py` | furniture, tools, computers, cabinets |
| `blender/building.py` | the building |
| `blender/lib.py` | shared modelling functions, materials, export |

Run from the project folder:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python blender/components.py
```

Each run writes one `.glb` (glTF 2.0) per asset to `assets/models` and the `.blend` file. Open the Godot editor afterwards, or run `godot --headless --path . --import`.

> Changes made by hand in a `.blend` file are lost with the next run of the script. Put permanent changes into the script, or export the edited object to its `.glb` yourself.

## Scale and axes

- Dimensions in the scripts are **millimetres** with Godot axes: x right, y up, z towards the viewer. The library converts them to Blender metres.
- 1 Godot unit is 1 metre. Components have real dimensions, for example 2.54 mm between breadboard holes.
- The origin of a breadboard part is its first terminal, of a bench part the centre of its base.
- Terminal positions come from `data/components/*.json`. The electrical model and the 3D model use the same coordinates.

## Nodes

An asset consists of named nodes. The game moves or changes every node that starts with `dyn_`:

| Name | Use |
|---|---|
| `dyn_lens` | light of LEDs and lamps |
| `dyn_knob_<control>` | rotary control |
| `dyn_lever`, `dyn_press` | switch, push button |
| other `dyn_` nodes | rotor, servo arm, display, relay armature and so on, see `scripts/world/component_visual.gd` |

`col()` adds a collision box. Collision shapes are always boxes, never triangle meshes.

## Materials and textures

- `data/world/materials.json` defines each material once: colour, roughness, metal, emission and texture set. Blender and Godot both read it.
- The `.glb` files contain material names and no images. `MaterialLib` applies the Godot materials when an asset is loaded, so all models share the same materials.
- Names beginning with `T_` are printed surfaces: `T_faces/psu` uses `assets/textures/faces/psu.png`.

| Script | Result |
|---|---|
| `python tools/make_textures.py` | tileable albedo, normal and roughness maps |
| `python tools/make_faces.py` | circuit board prints, front panels, labels; pin names come from the component data |
| `python tools/make_icons.py` | icons |
| `python tools/make_audio.py` | all sounds, synthesised |

They need Python 3 with numpy, Pillow and scipy. All models, textures, icons and sounds were created for this project.

## Performance

Godot generates LODs during the import. Small parts disappear beyond 14 m. The largest assets have about 5000 triangles. The complete building needs 120 000 to 370 000 triangles per frame depending on the view.
