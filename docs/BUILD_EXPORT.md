# Build and export

## Requirements

| Tool | Version | Needed for |
|---|---|---|
| Godot | 4.8 stable | playing, tests, export |
| Export templates | 4.8 stable | `.exe` and Linux builds |
| Blender | 5.3 | only to rebuild models |
| Python | 3.12 with numpy, Pillow, scipy | only to regenerate data, textures, sounds |

The finished models, textures and sounds are part of the project. Blender and Python are not needed for an export.

## Export templates

The templates must have exactly the version of the editor. In the editor: **Editor > Manage Export Templates > Download and Install**. They are stored in `%APPDATA%\Godot\export_templates\4.8.stable`.

## Windows

```powershell
godot --headless --path . --export-release "Windows Desktop" build/windows/ELECTROVERSE.exe
```

Result: `ELECTROVERSE.exe` and `ELECTROVERSE.pck`. Both files belong together. The player needs a graphics card with Vulkan or Direct3D 12.

## Linux

```powershell
godot --headless --path . --export-release "Linux" build/linux/ELECTROVERSE.x86_64
```

On the Linux computer: `chmod +x ELECTROVERSE.x86_64`.

## Without templates

A data pack can be exported without templates and started with the normal Godot program:

```powershell
godot --headless --path . --export-pack "Windows Desktop" build/windows/ELECTROVERSE.pck
godot --main-pack build/windows/ELECTROVERSE.pck
```

## Test an export

The preset "Test pack" also contains the tests:

```powershell
godot --headless --path . --export-pack "Test pack" build/test/electroverse_tests.pck
powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1 -Godot <godot> -Pack build/test/electroverse_tests.pck
```

## Notes

- `export_presets.cfg` contains the filter `*.json, *.ino, *.py, *.ladder, *.circuit, *.md`. These are data files that Godot does not export by itself. Add a pattern when a new file type is introduced.
- `tests`, `tools`, `blender` and `docs` are not part of the game export. The manual inside the game is in `data/docs`.
- The version number is in `project.godot` (`config/version`) and in the presets.

## Regenerate everything

```powershell
python tools/make_component_data.py data/components
python tools/make_component_list.py
python tools/make_missions.py
python tools/make_lessons.py
python tools/make_world.py
python tools/make_faces.py
python tools/make_textures.py
python tools/make_icons.py
python tools/make_audio.py
```

Then run the Blender scripts ([BLENDER_PIPELINE](BLENDER_PIPELINE.md)), import and run the tests.
