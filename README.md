# Code To Blend

A native macOS workbench for reviewing Blender Python and turning it into editable Blender files. Use an editor, a coding assistant, a shell script or an optional local model.

[Download for Mac](https://michaelbrandonfalk.github.io/CodeToBlend/) · [Releases](https://github.com/MichaelBrandonFalk/CodeToBlend/releases) · [Integration guide](docs/integration.md)

![Create](docs/create.png)

## New in 1.3.1

Create automatically connects to installed local services on demand. It checks provider tools across app bundles, package managers and custom paths, with sign-in help and fallback to working installations.

Open **Create**, describe a scene and click **Make video**. Use a local model or a supported signed-in coding CLI. The app generates editable Blender Python from validated scene commands, tests it, requests up to two repairs and plays the MP4 using a native macOS player. Select a detected text model or download a hardware-based recommendation through a running model service.

[First prompt walkthrough](docs/start.md) · [Watch the local test](https://michaelbrandonfalk.github.io/CodeToBlend/quick.mp4)

## New in 1.2.0

- **Shot planner** times representative frames, estimates storage and hourly cost, flags budget overruns and queues Draft or Final PNG sequences.
- **Resume** checks the Blender build and file hashes, locks each target and quarantines invalid frames. Review [dependencies and recovery](docs/production.md#reuse-and-recovery) before running long jobs.
- **Inspector and Asset library** handle collection instances, source fingerprints, relinking and packed copies.
- **Camera rigs** generate editable Orbit, Dolly and Track scripts.
- **Blender extension** keeps the review sidebar available after restart. Use the bundled Connector.zip or the [separate download](https://github.com/MichaelBrandonFalk/CodeToBlend/releases/download/v1.3.1/Code-To-Blend-Connector-1.3.1.zip).

[Production and setup guide](docs/production.md)

## New in 1.1.0

- **Characters** generates an editable fox, rabbit or robot with optional motion. [Watch the fox demo](https://michaelbrandonfalk.github.io/CodeToBlend/character-demo.mp4).
- **Inspector** searches objects, outlines projected bounds and checks preview frames for exposure, contrast and transparency. It also reports missing files.
- **Asset library** bookmarks named collections from runs. Append a copy to another scene while keeping the original run and external files available. [Workflow and report format](docs/integration.md#reading-a-11-report).

## First run

1. Install [Blender](https://www.blender.org/download/). This release targets Blender 4.5 LTS. Use macOS 14 or newer. The universal binary contains Apple Silicon and Intel slices. Runtime testing was on Apple Silicon.
2. Extract the ZIP, move **Code To Blend.app** to Applications and open it. The build is ad hoc signed, without Apple notarization. Check the release checksum first. If macOS blocks a trusted download, follow [Apple’s app-specific guidance](https://support.apple.com/en-us/102445). Keep Gatekeeper enabled.
3. Choose Blender if prompted. In **Create**, choose a model, describe the shot and click **Make video**. Click **Open scene** to edit the result. **Script studio** still offers the Orbit example.
4. For another pass, use **Base file** to load an existing .blend. The runner saves in a fresh folder. It does not copy all external files or simulations. Keep dependencies accessible. Scripts themselves have full account access and can still change the original file.

## Workflows

- Drop a UTF-8 .py script into the Inbox folder, or use the bundled command-line helper. The inbox never automatically runs new scripts. Use unique filenames up to 80 characters before the extension, beginning with a letter or digit, using ASCII letters, digits, hyphens and underscores. Imports are limited to 2 MB. Move completed jobs out of Inbox in Finder to clear the list.
- Use **Connections → Reveal Connect.py** and run that file from Blender’s Text Editor. The sidebar stays available for the current Blender session. Back up the open file, send a script from the app, review it in Blender and confirm execution. Live edits have no automatic save or rollback.
- Choose **Examples → Audio levels from WAV** to map up to 12 aligned tracks to separate groups of bars. Use uncompressed 16-bit PCM WAVs you own or can use. The first minute is sampled at 24 fps. The loudness envelope is normalized per track, so quiet and loud tracks can both produce full motion. Change each empty’s gain property or edit its level keys in Blender. Switch the active camera between Front and Oblique. Source audio remains linked. This effect does not separate stems or recognize notes.
- Open **Local model** to use [Ollama](https://ollama.com/download/mac). Install and start it separately. Check connection, choose Qwen2.5-Coder, download the weights and draft a script. The app sends your prompt and formatting instructions to the selected endpoint. Downloading requires network access. Generated code can contain mistakes or harmful instructions. Read it before running.

| Optional local model | Weight download | Suggested total memory | Free space check |
|---|---:|---:|---:|
| [Qwen2.5-Coder 1.5B](https://ollama.com/library/qwen2.5-coder:1.5b) | 986 MB | 8 GB | 3 GB |
| [Qwen2.5-Coder 7B](https://ollama.com/library/qwen2.5-coder:7b) | 4.7 GB | 16 GB | 8 GB |

These estimates are conservative admission checks for new downloads, not measured working-set guarantees. Disk estimates use the home volume. A custom Ollama storage path may be elsewhere. Available RAM depends on other apps and prompt length. The model request uses a 4,096-token context and asks Ollama to unload after generation. Check [Ollama’s Mac requirements](https://docs.ollama.com/macos) separately. The models are distributed by their providers under [1.5B](https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct) and [7B](https://huggingface.co/Qwen/Qwen2.5-Coder-7B-Instruct/blob/main/LICENSE) Apache 2.0 terms. The app bundles no model weights.

## Safety and privacy

The app can start local model services and use their loopback HTTP endpoints. Optional coding CLIs use the selected provider. Review [connection and billing details](docs/start.md). **Blender Python is unrestricted code.** Automatic script execution is disabled for background file loads. Explicitly run scripts still have your permissions. A new output directory is not a security boundary. Never run a file merely because it came from an AI tool. Live scripts can change unsaved work. Logs, scripts, generated files and paths persist locally. Review them before sharing. Keeping a second copy of a project is recommended.

## Build and test

Install Xcode Command Line Tools and run the following in the checkout.

```sh
./build.sh
BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
Tests/snapshot.sh 7
python3 Tests/Repair.py
python3 Tests/Production.py "$BLENDER"
"$BLENDER" --command extension validate dist/Code-To-Blend-Connector-1.3.1.zip
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PWD/Tests/Extension.py" -- "$PWD/dist/Code-To-Blend-Connector-1.3.1.zip"
python3 Tests/Studio.py "$BLENDER"
python3 Tests/test.py "$BLENDER"
python3 Tests/Audio.py "$BLENDER"
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PWD/Tests/Live.py"
```

Run `Tests/snapshot.sh connections` for isolated provider tests.

The build uses SwiftUI, AppKit, Foundation and macOS command-line tools. The smoke tests use real Blender, a simulated local Ollama HTTP endpoint and two generated impulse signals. They cover the background runner, save-as behavior, intentional script failure, the connector’s review check and audio-driven animation. Tests do not measure actual model generation quality. Optional developer UI snapshot via Tests/snapshot.sh.
