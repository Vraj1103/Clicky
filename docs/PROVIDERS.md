# Bring your own model

Choose **Settings → Model**. A profile selects the HTTP protocol, headers and default values. You control the base URL, exact model ID, response streaming and whether the model can receive images. Cuefin makes requests directly from the Mac. You do not need a hosted Cuefin service.

<p>
  <img src="images/settings-Model.png" width="320" alt="Model profile, endpoint, key and connection test">
  <img src="images/settings-Voice.png" width="320" alt="Independent input and output voice services">
</p>

## Chat profiles

Enter the **base URL** only. Cuefin adds the route in the next column. Model IDs are editable examples and availability varies by account, region and date.

| Profile / probe ID | Default or example base URL | Route added | Example model ID |
| --- | --- | --- | --- |
| OpenAI · `openAI` | `https://api.openai.com/v1` | `/chat/completions` | `gpt-4.1-mini` |
| OpenAI Responses · `responses` | `https://api.openai.com/v1` | `/responses` | `gpt-4.1-mini` |
| Anthropic · `anthropic` | `https://api.anthropic.com/v1` | `/messages` | `claude-sonnet-4-6` |
| Google Gemini · `gemini` | `https://generativelanguage.googleapis.com/v1beta` | `/models/{id}:streamGenerateContent?alt=sse` or `/models/{id}:generateContent` | `gemini-2.5-flash` |
| OpenRouter · `openRouter` | `https://openrouter.ai/api/v1` | `/chat/completions` | `openai/gpt-4.1-mini` |
| Ollama · `ollama` | `http://127.0.0.1:11434` | `/api/chat` | `gemma3:4b` |
| LM Studio · `lmStudio` | `http://127.0.0.1:1234/v1` | `/chat/completions` | Exact ID returned by `/v1/models` |
| OpenAI compatible · `compatible` | e.g. `http://127.0.0.1:8080/v1` | `/chat/completions` | Loaded model or alias |

For OpenAI-compatible services, the server needs to accept a chat messages array, system instructions and bearer authentication when a key is present. Screen questions require multimodal message parts with inline JPEG data URLs. Use **Text only** for a text model. Disable **Stream replies** if a server supports regular JSON only. For Responses, Cuefin sends `store: false`. That setting does not override vendor abuse-monitoring or retention policies.

### Credentials and cost

- Use an API key created in your provider’s developer console. A consumer chat subscription may not include API access. Configure spending caps at the provider.
- Review the host and path before entering a key. **Test connection** uses the draft settings and sends only a short text request. **Save model** stores an entered key in Keychain. A blank field reuses a stored key for that service and URL. **Forget key** removes it.
- The account is scoped to service, scheme, host, port and path. Changing a model name on the same endpoint reuses that key. A different provider profile or voice service gets a separate account. For a routing provider, changing model ID may change the upstream company processing the content.
- Use HTTPS for remote services. Unencrypted HTTP and an empty key are allowed only on `localhost`, `127.0.0.1` or `[::1]`. Remote servers require a key. Credentials, URL queries, fragments and redirects are rejected. Use a TLS gateway if your server needs custom authentication or runs on your LAN.
- Images, recent text and audio can carry personal data. Only enable features for destinations you trust. A remote service may charge even after cancellation.

## Local inference

### Ollama

Install [Ollama](https://ollama.com/), start the app, and download a vision-capable model. If you run the command-line service yourself, start `ollama serve` in another terminal. Only one instance needs to listen on the port.

```sh
ollama pull gemma3:4b
ollama list
curl -fsS http://127.0.0.1:11434/api/tags
swift run cuefin-probe ollama
```

Select **Ollama** in Cuefin. Leave the key blank for the local service. Use the exact installed tag. Include no `/api` suffix in the base URL. A first reply can be slower while the model is loading. Use a model with a large enough context window for the prompt, history and screenshot. For a different installed model, override the probe with `CUEFIN_MODEL`.

### LM Studio or llama.cpp

Load a vision model in [LM Studio](https://lmstudio.ai/), start its local server, and use the model identifier reported by the API. With [llama.cpp](https://github.com/ggml-org/llama.cpp), load a compatible vision encoder or projector alongside the model, bind the server to loopback, then select **OpenAI compatible**. Use the actual server port.

```sh
curl -fsS http://127.0.0.1:1234/v1/models
CUEFIN_MODEL='your-loaded-model' swift run cuefin-probe lmStudio

CUEFIN_BASE_URL='http://127.0.0.1:8080/v1' CUEFIN_MODEL='your-alias' \
  swift run cuefin-probe compatible --image /path/to/public-sample.jpg
```

For a fully local session, select a local chat server, **On-device** recognition and **Mac voice**. A model that recognizes an image may still have difficulty following the drawing or action format. Try a strong instruction-following vision model, a new conversation and one narrowly cropped screenshot.

## Probe a provider

Run from the repository root. The command-line probe uses the same model request and response code as the app. It reads no Keychain entries, captures no screen or microphone, and sends an image only when you specify `--image`. The file must be a JPEG up to 4,000,000 bytes. Use a safe sample. The entire file, including metadata, goes to the chosen model.

| Environment variable | Behavior |
| --- | --- |
| `CUEFIN_KEY` | Credential for this process only. Leave unset for a keyless loopback server. |
| `CUEFIN_BASE_URL` | Override the base URL from the table. |
| `CUEFIN_MODEL` | Override the preset model. Required when the profile has no default. |
| `CUEFIN_STREAM` | Set to `0` to request ordinary JSON. Streaming is enabled otherwise. |

To evaluate pointing, use the included [fictional document](../Tests/Fixtures/travel.jpg). This sends only that file plus a fixed question asking where to share the document. The probe prints the visible answer and parsed marks as JSON. It never performs an action.

```sh
swift run cuefin-probe ollama --guide Tests/Fixtures/travel.jpg
```

The Share control is near `(707, 131)` on the normalized 0–1000 canvas. Look for a point near those coordinates. An empty marks array means the model supplied no valid drawing. This tests the model alone, before any local OCR refinement.

For a repeatable distance check, pipe the probe’s JSON into the optional scorer. It only reads standard input and prints the distance from the target. This is one test document. Successful pointing here does not guarantee accuracy in other apps.

```sh
swift run cuefin-probe ollama --guide Tests/Fixtures/travel.jpg | python3 scripts/check-point.py
```

The scorer returns 0 if the center of the Share control is inside a 21-pixel ring around the first point, 1 for a missed or missing point, and 2 for an unreadable report.

The text probe asks for the single word “Ready”. The image probe asks for a one-sentence description. Read the actual answer to assess quality. A zero exit code means a response was decoded. The GUI does not import these environment variables.

For a hosted test in Bash, prompt for the key so its value stays out of shell history. In a fresh shell, first build the probe without the key. Keep shell tracing off.

```bash
swift build --product cuefin-probe
(
  set +x
  unset CUEFIN_BASE_URL CUEFIN_MODEL
  read -r -s -p "OpenAI API key: " CUEFIN_KEY
  printf '\n'
  export CUEFIN_KEY
  .build/debug/cuefin-probe openAI
)
```

Most users should prefer the secure field in Cuefin. An exported environment variable is visible to the child process and can be exposed by debugging tools.

## Voice services

Voice settings are independent of the chat profile. In **Settings → Voice** choose input, output and playback policy, then **Save voice**. Check the displayed URL and key even if you use the same vendor for chat and speech.

| Input | Data and configuration |
| --- | --- |
| On-device | Apple’s local speech recognizer. Requires Microphone, Speech Recognition and supported language resources. Fails visibly if on-device recognition is unavailable. |
| Apple Speech | Apple may process audio remotely. Live partial transcripts are displayed when available. |
| AssemblyAI | Uses the [streaming WebSocket API](https://www.assemblyai.com/docs/streaming/api-spec/streaming-websocket). Choose a region, supported model ID and key. Sends custom terms after connection, then mono PCM while recording. Language detection is automatic. The client sends Terminate on release and drains the final turn. The server inactivity timeout is 15 seconds. Check the provider’s session pricing. |
| Custom API | OpenAI-compatible `POST /audio/transcriptions` with WAV audio, model, optional two-letter language and custom terms as prompt. Defaults to `https://api.openai.com/v1` and `whisper-1`. Audio is uploaded after recording. |

| Output | Data and configuration |
| --- | --- |
| Mac voice | Uses macOS speech synthesis with automatic language selection or a chosen installed voice. Can begin speaking complete sentences while the model streams. |
| Custom API | OpenAI-compatible `POST /audio/speech` requesting MP3. Defaults to `https://api.openai.com/v1`, `gpt-4o-mini-tts` and `coral`. |
| ElevenLabs | `POST /text-to-speech/{voiceID}` at `https://api.elevenlabs.io/v1`. Enter a voice ID available to the account and an appropriate model, such as `eleven_flash_v2_5`. |

Read-aloud uses up to the first 4,096 characters. Remote speech receives answer text, which may include details from the screen. **Voice questions** speaks only answers to voice turns. **All replies** includes typed questions and **Off** mutes automatic speech. The speaker button on an answer explicitly plays it with the selected voice.
