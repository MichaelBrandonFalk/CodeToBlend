# Your first prompt in Code To Blend 1.3

Install Blender 4.5 LTS and open Code To Blend on macOS 14 or later. If Blender is missing, use **Choose Blender**. To check rendering with no model, choose **Waving fox**.

## Create a video

1. Open **Create** and choose **Local**. Look for **Ready to use** and the highlighted **Selected** model. Click a different card to switch. The app remembers your choice.
2. Describe a subject, its colors, the motion and camera. Start with one main subject. Try “A small red sailboat with a white triangular sail, bobbing on a blue sea. Slow camera orbit.”
3. Click **Make video**. The app generates editable Blender Python, tests the scene in a new background Blender process and requests up to two corrections when a scene fails. Watch progress under the button. Choose **Cancel** to stop.
4. The MP4 plays in Create. **Code** opens the generated Python. **Open scene** opens Scene.blend. **Show MP4** reveals the file and **Open video** uses your Mac’s default player. Each attempt has a separate folder under **Open run history**. If a previous release quit during playback, check its most recent folder for Preview.mp4 and Scene.blend.

![Ready to generate with a local model](create.png)

[Watch a sample made with a local Gemma draft](https://michaelbrandonfalk.github.io/CodeToBlend/quick.mp4)

## Find or download a model

- **Server offline** means the app found possible model files in a standard Ollama or LM Studio folder. A running server confirms which can generate text. In LM Studio open **Developer → Start Server**, then **Scan again**. For Ollama, start the app. Scanning does not launch either app.
- **No active text model** means no compatible server response yet. If needed, install [Ollama](https://ollama.com/download/mac) or [LM Studio](https://lmstudio.ai/download) separately. Start one service. On **Local model**, set its loopback port if you changed it. Defaults are 11434 for Ollama and 1234 for LM Studio.
- **Download & select** appears when a service is running and a recommended model fits. The app suggests Qwen2.5-Coder 7B for at least 16 GB memory and 8 GB free or 1.5B for 8 GB memory and 3 GB free. It checks the home volume. Other workloads and custom storage locations can change the fit. Confirm the download inside Code To Blend. The local service fetches the weights and the app shows progress and rescans. If both services are available it uses Ollama. Stopping monitoring may leave a server-side download running.
- The scanner checks [Ollama tags](https://docs.ollama.com/api/tags) and completion capabilities, and [LM Studio text models](https://lmstudio.ai/docs/developer/rest/list). It excludes known cloud and embedding-only Ollama entries. For LM Studio, use a version with the [model download API](https://lmstudio.ai/docs/developer/rest/download). Only unauthenticated loopback endpoints are supported. Keep the server local.

## Use a signed-in coding tool

Choose **ChatGPT**, **Claude** or **Gemini**. For direct generation, install and sign in to the corresponding CLI first. See [Codex](https://developers.openai.com/codex/auth/), [Claude Code](https://code.claude.com/docs/en/setup) or [Gemini CLI](https://geminicli.com/docs/get-started/authentication/). If the app finds the command, choose **Generate & test**. Confirm your provider before sending. The CLI uses its own credentials, tools and billing. The original prompt, generated scene commands and a diagnostic may be sent, with up to three requests. A chat subscription alone does not guarantee CLI access. The optional browser handoff is manual.

## How automatic generation works

The model writes Python calls for named geometry, groups, custom mesh vertices and faces, lines, text, keyframes and a studio camera move. Code To Blend combines those calls with Blender helpers in script.py. The automatic path parses literal arguments and rejects unsupported operations, including arbitrary imports. It allows up to 150 objects and 400 calls per scene. Use Script studio for unrestricted bpy scripts after manual review. They run with your account permissions.

Code repair checks whether Blender can build and render the scene. It cannot guarantee visual accuracy, realistic physics or the requested likeness. Try a simpler prompt or edit the saved scene for fine control. The automatic preview is a silent 640 × 360 H.264 movie, 72 frames at 24 fps. Custom scripts can preview up to 120 frames at a 640-pixel long edge. The preview uses EEVEE and omits the compositor, sequencer and audio. See [Shot planner](production.md) for higher resolution and [video commands](integration.md#direct-mode) for trusted automation.
