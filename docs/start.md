# From your first prompt to an MP4

Install Blender 4.5 LTS and open Code To Blend on macOS 14 or later. The **Create** screen checks for Blender in Applications. Choose the app manually if needed. To check rendering immediately, click **Waving fox**. No model, connector or account is needed for either built-in example.

![Create screen](create.png)

## Use a local model

1. Choose **Local**. The app checks both Ollama and LM Studio on your Mac. If needed, use **Start Ollama** or **Start LM Studio**, then **Scan for local compatible models**. Starting a server makes it available to other local applications. Stop it in its own app when done.
2. Select an installed text model. Try **Spinning cube** and choose **Make video**. Quick video validates the model's choices against four shapes, three motions and nine colors. The bundled script builds the scene. The model cannot add Python statements in this mode. It can choose an approximate match for an unsupported request.
3. Watch the preview on Create. **Show MP4** reveals Preview.mp4 in Finder. **Open scene** opens the editable Scene.blend. Keep the run folder for later edits. [Watch a real local test](https://michaelbrandonfalk.github.io/CodeToBlend/quick.mp4).
4. For other subjects, choose **Custom Python**. Review the generated code in Script studio. Edit any mistakes, then choose **Make video**. If Blender reports an error, use Log to locate the failing line. A text-capable model can still write incorrect Blender code.

**Troubleshooting.** Open Local model to change the loopback ports. Save the change by scanning again. Code To Blend queries the [Ollama model list](https://docs.ollama.com/api/tags) on 11434 and checks each model for completion capability. Cloud entries and embedding-only models are excluded. For a fresh Ollama setup, start the service, choose a Qwen option and confirm the separate download after checking memory and free space. Older servers without capability metadata may require an update.

For [LM Studio](https://lmstudio.ai/docs/developer/rest/list), start the server under Developer or use the app's start button with the [lms CLI](https://lmstudio.ai/docs/cli/serve/server-start). The scanner uses /api/v1/models on 1234. Drafts use /v1/chat/completions. Load your model manually if automatic loading is disabled. Only unauthenticated loopback endpoints are supported. Keep server access local. The scanner does not index model files on disk. If your server requires authentication, use its own chat and import the returned Python instead.

## Use an existing ChatGPT, Claude or Gemini account

Select the provider on Create. Write a prompt and choose **Copy prompt & open**. Paste the prepared request into your provider's chat. Copy its complete Python code block and return to Code To Blend. Choose **Paste script for review**, check the script, then **Make video**. An imported .py works too. This path uses your existing browser sign-in. No API key goes into Code To Blend.

If a compatible command is installed in a recognized location, you can request a draft directly. Sign in first in Terminal using [Codex](https://developers.openai.com/codex/auth/), [Claude Code](https://code.claude.com/docs/en/setup) or [Gemini CLI](https://geminicli.com/docs/get-started/authentication/). The app passes the prepared request over standard input and asks for confirmation. The CLI uses its own credentials, configuration and tools. Check your account, API environment variables and billing first. A chat subscription does not guarantee CLI access. If a launcher is broken or unrecognized, use the browser path.

**Only run scripts you trust.** Generated Python runs with your account permissions. Cloud requests go to your chosen service. The live Blender connector is optional and is unnecessary for all the workflows above.

## Output

Make video saves the editable scene before rendering a silent H.264 MP4 with [Blender's built-in encoder](https://docs.blender.org/api/4.5/bpy.types.FFmpegSettings.html). It uses EEVEE, up to 120 frames from the start of the timeline, and a 640-pixel long edge. An active camera and multiple frames are required. Quick scenes use 640 × 360 at 24 fps. Compositor, sequencer and audio are omitted. For a larger render, use [Shot planner](production.md). For trusted automation use the [video command](integration.md#direct-mode).
