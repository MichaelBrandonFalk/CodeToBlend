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

Use `"$CLI" video "$PWD/my_script.py"` to create Preview.mp4 alongside Scene.blend. An optional base .blend may follow the script. See [preview limits](start.md#output).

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

## Version 1.2

See the [production guide](production.md) for the optional persistent extension, shot queue, camera rigs, source fingerprints and packed assets. The 1.1 fields remain available. The collections array now includes instance sources. Each shot adds an instances array with owner, source object, persistent ID and normalized box for measured instances. The corresponding owner bounds combine visible boxes.

## Reading a 1.1 report

Read scene.json from the completed run folder. Wait for a successful status before consuming previews. A partial report may exist if rendering fails. Use the Inspector’s **Inspect .blend…** command to generate a new report for an older scene.

- `inventory` has an entry per scene object with name, kind, collection groups, materials, dimensions in Blender units and the render-hide flag. These describe the start frame. `collections` lists the named collections below the scene root. `missing` lists unresolved external paths. Check sequence patterns and paths on other volumes manually.
- `shots` contains the distinct first, middle (rounded down) and last frames with frame number, image filename, notes, histogram and bounds. It is empty with previews off or no active camera. The runner saves Scene.blend before switching to fast EEVEE previews with sequencer, multiview and compositing disabled.
- Each histogram counts visible PNG pixels in 24 brightness bins. A standard deviation below 0.015 flags low contrast. More than 87% below 0.055 flags darkness and more than 70% above 0.965 flags brightness. These are review hints. A night scene may intentionally trigger them.
- The inspector uses [Blender camera projection](https://docs.blender.org/api/main/bpy_extras.object_utils.html) on evaluated bounding boxes. Bounds use normalized [left, top, right, bottom] with origin at the top left. Values may extend beyond the image. An empty array means outside the measured frame or depth range. Missing entries mean no measurement. Use ordinary perspective or orthographic cameras without render borders. Boxes do not resolve occlusion, instances or shapes crossing the camera plane.

## Reusing a character

Choose **Characters**, adjust a design, then choose **Create editable script**. Review and run in the background. The generated scene uses [drivers](https://docs.blender.org/manual/en/4.5/animation/drivers/introduction.html) for head size, eye size, tilt and arm raise. Select the Controls empty in Blender and open Object Properties → Custom Properties. Edit the Coat material for color. The optional animation runs for 72 frames at 24 fps.

In Inspector, bookmark the character collection. In Asset library, choose an X offset in Blender units and **Append to…** to select a target file. Review the generated script before running. It uses [Append](https://docs.blender.org/manual/en/4.5/files/linked_libraries/link_append.html) to make an independent local copy. **New scene** starts empty, so add a camera and lighting to preview a character. The template collection excludes the studio set. Bookmarks live in Library.json and point to Scene.blend in the source run. Keep that folder and any external dependencies in place. Removing a bookmark leaves the scene on disk.
