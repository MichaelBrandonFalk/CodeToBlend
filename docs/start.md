# Your first prompt in Code To Blend 1.3

Install Blender 4.5 LTS and open Code To Blend on macOS 14 or later. If Blender is missing, use **Choose Blender**.

## Create a video

1. Open **Create**. Choose **Local**, **ChatGPT**, **Claude** or **Gemini**. You can switch without losing your prompt.
2. Describe a subject, its colors, the motion and camera. Start with one main subject. Try “A small red sailboat with a white triangular sail, bobbing on a blue sea. Slow camera orbit.”
3. Click **Make video**. The app generates editable Blender Python, tests the scene in a new background Blender process and requests up to two corrections when a scene fails. Watch progress under the button. Choose **Cancel** to stop.
4. The MP4 plays in Create. **Code** opens the generated Python. **Open scene** opens Scene.blend. **Show MP4** reveals the file and **Open video** uses your Mac’s default player. Each attempt has a separate folder under **Open run history**. If a previous release quit during playback, check its most recent folder for Preview.mp4 and Scene.blend.

![Ready to generate with a local model](create.png)

[Watch a sample made with a local Gemma draft](https://michaelbrandonfalk.github.io/CodeToBlend/quick.mp4)

## Find or download a model

- If you see an installed model, click **Make video**. Code To Blend connects to LM Studio or Ollama on this Mac as needed. With several models, choose one in the menu. **Change** opens the detailed scanner.
- If you have no models, pick the recommended download. The app checks the service for existing models before asking you to confirm a download. You can watch progress here. If you need a local service, install [Ollama](https://ollama.com/download/mac) or [LM Studio](https://lmstudio.ai/download) separately, then return to Create.
- Scanning reads standard model folders and checks local endpoints. Connecting may launch a service and leave it running locally. If automatic startup fails, open Ollama or use **Developer → Start Server** in LM Studio. Check **Local model** for custom ports. Defaults are 11434 for Ollama and 1234 for LM Studio. Then click **Scan again**. A running service can report models stored outside the standard folders.
- **Model sizing** depends on available memory and disk space. The app suggests Qwen2.5-Coder 7B for at least 16 GB memory and 8 GB free or 1.5B for 8 GB memory and 3 GB free. It checks the home volume. Other workloads and custom storage locations can change the fit. Confirm the download inside Code To Blend. The local service fetches the weights and the app shows progress and rescans. If both services are available it uses Ollama. Stopping monitoring may leave a server-side download running.
- The scanner checks [Ollama tags](https://docs.ollama.com/api/tags) and completion capabilities, and [LM Studio text models](https://lmstudio.ai/docs/developer/rest/list). It excludes known cloud and embedding-only Ollama entries. For LM Studio, use a version with the [model download API](https://lmstudio.ai/docs/developer/rest/download). Only unauthenticated loopback endpoints are supported. Keep the server local.

## Use a signed-in coding tool

- **ChatGPT** checks for [Codex](https://developers.openai.com/codex/auth/) in installed desktop apps and common CLI locations. A broken copy is skipped. If asked, click **Sign in with ChatGPT** and finish in the browser.
- **Claude** checks [Claude Code](https://code.claude.com/docs/en/setup) and its sign-in status. Use a current version with the auth commands.
- **Gemini** checks the [Gemini CLI](https://geminicli.com/docs/get-started/authentication/) executable. Complete the first Google sign-in in Gemini CLI. The installed indicator alone cannot verify a Google account.
- If the tool is elsewhere, use **Choose executable** to select its trusted command. **Connection** lets you switch back to automatic discovery. Return after setup and use **Check again** if needed.

Click **Make video** and confirm the provider. Its credentials, tools, plan and usage charges apply. Up to three requests may include the prompt, generated scene commands and a diagnostic. Subscription and CLI access vary. Choose Local to keep the prompt on this Mac.

## How automatic generation works

The model writes Python calls for named geometry, groups, custom mesh vertices and faces, lines, text, keyframes and a studio camera move. Code To Blend combines those calls with Blender helpers in script.py. The automatic path parses literal arguments and rejects unsupported operations, including arbitrary imports. It allows up to 150 objects and 400 calls per scene. Use Script studio for unrestricted bpy scripts after manual review. They run with your account permissions.

Code repair checks whether Blender can build and render the scene. It cannot guarantee visual accuracy, realistic physics or the requested likeness. Try a simpler prompt or edit the saved scene for fine control. The automatic preview is a silent 640 × 360 H.264 movie, 72 frames at 24 fps. Custom scripts can preview up to 120 frames at a 640-pixel long edge. The preview uses EEVEE and omits the compositor, sequencer and audio. See [Shot planner](production.md) for higher resolution and [video commands](integration.md#direct-mode) for trusted automation.
