# Connect any script writer

The interchange format is self-contained UTF-8 Python for Blender’s bpy API. A tool that writes another language must generate Python or call a translator first. Code To Blend does not need a plugin for each editor.

## Review queue

```sh
CLI="/Applications/Code To Blend.app/Contents/MacOS/code-to-blend"
"$CLI" inbox
ID=$("$CLI" submit "$PWD/my_script.py")
"$CLI" status "$ID"
```

Open the app, choose the queued filename, read the code and run it. Recheck the status with the same ID. The GUI reads a snapshot. Reload the file to pick up later edits. Each run gets a new folder. Reusing an ID replaces its latest status. Avoid simultaneous jobs with the same ID.

## Direct mode

For scripts you already trust, the following commands start Blender immediately and wait for a JSON result. They bypass the app’s review prompt.

```sh
"$CLI" run "$PWD/my_script.py"
"$CLI" run "$PWD/edit.py" "$PWD/base.blend"
```

Set CTB_BLENDER to a full Blender executable path to override detection for direct runs. Exit code 0 indicates success, 1 indicates failure and 64 indicates bad command syntax. A successful result contains id, status, message and folder. Early startup errors may go to stderr. The working directory is a new run folder, and the runner stores a copy of the script as script.py there. Use absolute asset paths and Blender’s embedded Python. The background render is a still. Use the saved .blend for production rendering.

## File protocol

Under `~/Library/Application Support/Code To Blend/` the app uses the following paths.

| Path | Purpose |
|---|---|
| Inbox/ID.py | External tool writes a complete script here, ideally by atomic rename |
| Results/ID.json | Latest status with id, status, message and optional folder |
| Runs/UUID/ | Background script copy, Blender log, scene report, .blend, optional PNG and completion marker |
| Live/ID.py | Queue awaiting review inside Blender |

The helper creates pending status at submission. For direct file drops the first result appears when a job is launched. The other statuses are running, complete, failed, live-pending and live-complete. An interrupted process can leave a running status. Check Blender.log and the completion marker. A failed preview can still leave a saved Scene.blend. Live completion means the script returned, with the edited scene still in memory.

## Live workflow

Open Blender’s Scripting workspace. Open the bundled Connect.py file in the Text Editor and use Run Script. Press N with the pointer over that editor to show the Code To Blend sidebar. In the app use Send to open Blender. Then choose Review next script in Blender and read it in full. Choose Run reviewed text and confirm. Changed text must be reloaded. To reject a script remove its pending file using Show live queue. Use one target Blender session per queue. The connector does not stream unsaved edits, accept network commands or save your file automatically.

A minimal test script follows.

```python
import bpy
bpy.ops.mesh.primitive_cube_add(size=1)
bpy.context.object.name = "From my tool"
```

A background script with no camera saves its .blend without a preview.
