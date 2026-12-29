# Production guide · Code To Blend 1.2

## First sequence

1. In Characters, choose Fox, create the script and run it in the background. Alternatively use Inspector → Inspect .blend with a trusted file.
2. In Inspector, choose **Plan shot**. This fills the timeline range from the report. Adding a file directly in Shot planner starts with frame 1 only. Set your desired inclusive range inside the saved scene's timeline (nonnegative frames).
3. Give the shot a name. Set the profile, optional time budget in minutes and an hourly rate in USD. Click **Sample**. The first, middle and last distinct frames render to disk and count toward the finished sequence.
4. Check the images with **Output**. The estimate multiplies the mean measured seconds and bytes by the number of frames. The high estimate uses the slowest measured frame. Times include per-frame input checks and exclude app startup, video encoding and editorial work. Heavy unsampled scenes can exceed these estimates. Totals cover approved, measured shots only. Disk estimates describe a full set of images, including any frames already cached.
5. Approve your shots and choose **Render approved**. The queue runs in list order, one Blender process per shot. Stop interrupts the active job. On error the queue stops. Check Output for the log and choose **Render / resume** when ready. Removing a card keeps files on disk. Duplicate creates a fresh output identity. To keep both budgets visible, duplicate a Draft and switch the copy to Final.

![Two measured shots in the Mac app](planner.png)

**Draft** uses 50% of the scene's base dimensions, eight EEVEE samples, and bypasses the compositor and sequencer. **Final** uses the saved engine, resolution percentage, samples, compositor and sequencer. Both write full-frame, single-view, 8-bit RGB or RGBA PNGs. Use an active camera. Disable compositor File Output nodes and bake simulations before sampling. Final is a reviewable image sequence. For sound or movie delivery, import the numbered frames in Blender's Video Sequencer at the reported rate. Preserve the original for EXR, multiview or render-region work. See [Blender's animation workflow](https://docs.blender.org/manual/nl/4.5/render/output/animation.html).

## Reuse and recovery

Shot definitions live in ~/Library/Application Support/Code To Blend/Shots.json. Outputs are under Shots, grouped by shot UUID, profile and range. Keep the original scene available. Use a new shot for a different source file.

The worker locks each output before opening a scene. It records the Blender version and build, worker identity, scene hash, render parameters and file hashes in inputs.json. It checks Blender-reported paths, linked libraries, numbered image sequences, UDIM patterns, volumes, default blendcache directories and a custom OCIO directory. Keep dependencies stable during rendering. A changed input blocks adding frames to that output. Duplicate the card to start a fresh sequence.

Declare additional caches or runtime inputs in a JSON array beside the scene. For example, for House.blend, save House.inputs.json containing `["bakes/smoke", "settings.csv"]`. Directories are hashed recursively. Use dedicated paths. This can add substantial disk I/O on large scenes. Custom scripts, network services, unsaved simulation state and device differences cannot be inferred reliably.

Frame validation checks the PNG structure, checksums, decompressed scanlines, dimensions, bit depth, channels, frame number and content digest. Invalid images move to quarantine before replacement. The app writes a temporary image and renames it after validation. Preserve the frame JSON records for resume.

## Cameras, instances and assets

**Camera rig** in Shot planner creates an editable script on a chosen base file. Adjust settings at the top before running. Orbit uses a pivot and a lens aimed at Focus. A full circle puts its closing key one frame beyond the playback range. Dolly moves toward Focus. For Track, set TARGET to the exact name of a moving object. The camera stays in place and aims at the target. The generated scene assigns the new rig to existing camera cuts. The source stays unchanged.

Inspector uses [evaluated instances and their transforms](https://docs.blender.org/api/4.5/bpy.types.Depsgraph.html). Select the instancer to see combined bounds. Per-copy measurements appear under shots[].instances in scene.json. This is a bounding-box estimate from the evaluated scene. Render-only modifier differences, occlusion and objects crossing the camera plane require visual review.

Bookmark a collection and open **Asset library**. New bookmarks pin the source .blend digest. Older bookmarks pin on first use. Relink displays the proposed path, fingerprint and match status before you confirm. Check collection names when accepting a different file. Relinking does not move any files.

**Create packed copy** drafts a script that appends the chosen collection into a new file and packs supported resources. Review it, run it and use Open run history to copy Scene.blend to your library. No camera is needed. Packing stops if Blender still reports external paths. Keep the originals and test the copy before moving a project. [Blender's packing limits](https://docs.blender.org/manual/id/4.5/files/blend/packed_data.html) apply. Custom caches and scripted dependencies may still need separate transfer.

## Optional persistent connector

In Connections, reveal Connector.zip or download the connector ZIP from the release. In Blender 4.5 on macOS, choose Preferences → Add-ons → Install from Disk and select the ZIP without unpacking. Enable Code To Blend. Restart Blender if the older Connect.py script is already running. Use the Text Editor sidebar (N) to review each pending script. Only run trusted scripts. This edits your active file using your account permissions. Save a backup first. The extension has no network listener. Disable it in Preferences to remove the sidebar.

The bundled connector uses the [Blender extension manifest and validation workflow](https://docs.blender.org/manual/en/4.5/advanced/command_line/extension_arguments.html). The separate connector archive is the same as the copy in the app.
