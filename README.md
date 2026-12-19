<p align="center">
  <img src="docs/images/icon.png" alt="" width="92">
</p>

<h1 align="center">Cuefin</h1>

<p align="center"><strong>Ask about your screen. Hear the answer. See where to click.</strong></p>

<p align="center">
  <a href="https://github.com/Vraj1103/Clicky/actions/workflows/verify.yml"><img src="https://github.com/Vraj1103/Clicky/actions/workflows/verify.yml/badge.svg" alt="Verify"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14.2%2B-333" alt="macOS 14.2 or newer">
</p>

Cuefin is a native Mac menu-bar companion inspired by [Clicky](https://github.com/farzaa/clicky). Hold **Control + Option** to ask a question, or type in the floating panel. With screen sharing enabled, Cuefin can circle a button, point across monitors, or walk you through a task one step at a time.

Use your own API key or a local model. **No Cuefin account, hosted proxy, subscription, or telemetry.** Your provider may charge for requests.

![The Cuefin chat panel answers a question about sharing a document. The blue cursor highlights the Share button.](docs/images/guide.png)

*Native panel and overlay rendered with an example response and a fictional document. Pointing accuracy depends on the vision model.*

[Watch the 18-second Mac demo](docs/flight/mac-window.mp4) · [Try the YouTube example](docs/FLIGHT.md) · [Tour the app in a browser](docs/VERIFICATION.md#offline-browser-tour) · [See the test evidence](docs/VERIFICATION.md) · [Read the runbook](docs/RUNBOOK.md)

## Run on a Mac

Requires macOS 14.2 or newer, Apple Silicon or Intel, and a recent Xcode or Command Line Tools installation with Swift 5.10+ and the macOS SDK. Use `xcode-select --install` if developer tools are missing.

```sh
git clone https://github.com/Vraj1103/Clicky.git
cd Clicky
make install
open ~/Applications/Cuefin.app
```

For a development run, `make run` builds and opens `dist/Cuefin.app`. Use one copy at a time. Local builds are ad-hoc signed. macOS may block downloaded development binaries that lack Apple notarization. Building from source is the recommended way to try Cuefin.

1. Click **Connect a model**. Select a provider, enter the model ID, and supply a key for a hosted endpoint. **Test connection** sends a text-only request.
2. Choose **Save & continue**. Start with typed chat, or enable the permissions you want. Screen sharing has its own switch.
3. Open a non-sensitive window. Choose **Select area**, ask “Where do I click to share this document?” and drag around the window. Press **Esc** to stop or clear the drawing.

**Prefer a local model?** Start [Ollama](https://ollama.com/), run `ollama pull gemma3:4b`, select **Ollama**, and leave the key blank. You can also use LM Studio or an OpenAI-compatible server such as llama.cpp. Pick a model with image input for screen guidance. [See all provider settings](docs/PROVIDERS.md).

## What you can do

| Feature | How it works |
| --- | --- |
| Guide | Ask by voice or text. See streamed answers, captions, labels, rings, boxes, lines and arrows. Replay a drawing in the same session. |
| Screen context | Choose No screen, This display, Select area or All displays. Exclude apps and refine points with on-device text recognition. |
| Agent | Review a proposed click, scroll, text insertion or navigation key. Each action needs separate approval. A changed target stops the task. |
| Dictation | Hold **Option + Shift + D** in a supported field. Dictation skips screenshots and the chat model. |
| Voice | Choose on-device recognition, Apple Speech, AssemblyAI or an OpenAI-compatible transcription API. Listen with a Mac voice, ElevenLabs or a compatible speech API. |
| History | Search and export chats. Enable encrypted on-device persistence if you want chats after quitting. |
| Personalization | Choose the cursor color, talk shortcut, speaking rate, custom terms and response preferences. Drag, resize, pin or expand the panel. Cuefin remembers its placement. |

**Option + Shift + Space** toggles chat. Left-click the cursor icon in the menu bar to open Cuefin. Drag the title to move the panel, even while an answer is arriving. Use a window edge or the lower-right grip to resize it. Right-click the menu-bar icon for **Reset Window Layout**.

## Ask about a YouTube video

Right-click Cuefin and choose **Try a YouTube question…** after setup. Pause NASA’s video at 4:24, choose **Select area**, send the editable question and select the frame, title and description. A local vision model identified the NASA 747 and space shuttle Endeavour. See the [exact input, replies and one mistake](docs/FLIGHT.md).

To try this without a Mac or API key, run `make tour` with Python 3 and open `dist/Cuefin-flight.html`. It includes the NASA clip, recorded Qwen answers, a draggable browser panel and a [walkthrough of the native window](docs/flight/mac-window.mp4). You can [enable live questions locally](docs/FLIGHT.md#ask-your-own-question-in-the-browser).

<p align="center">
  <img src="docs/images/welcome.png" alt="Welcome and interactive pointing demo" width="30%">
  <img src="docs/images/response-dark.png" alt="Dark-mode answer with suggested follow-ups" width="30%">
  <img src="docs/images/review.png" alt="A single proposed action waiting for approval" width="30%">
</p>

## Privacy and limits

- Screen sharing and persistent history start off. Screenshots are taken on demand. Agent approval can trigger a local recheck and a follow-up screenshot of the reviewed area.
- Model, transcription and speech keys live in macOS Keychain. Each service receives the input for its job. Provider retention policies apply.
- A screenshot can include notifications, private tabs and visible secrets. Use **Select area** or **No screen** for sensitive work. Review every proposed action and handle consequential steps yourself.
- This independent implementation covers the public Clicky companion workflow and adds supervised actions. It has its own name and artwork. It does not include HeyClicky’s hosted integrations, background jobs, billing service or Windows client.

## Develop and operate

| Start here | What’s inside |
| --- | --- |
| [Runbook](docs/RUNBOOK.md) | Installation, permissions, first-use checks, troubleshooting, updates, rollback, removal and release signing |
| [Providers](docs/PROVIDERS.md) | API formats, local inference, BYOK voice setup and the standalone probe |
| [Architecture](docs/ARCHITECTURE.md) | Swift targets, data flow, coordinate format and action checks |
| [Security](SECURITY.md) | Data exposure, threat model and vulnerability reporting |
| [Contributing](CONTRIBUTING.md) | Build, test and extend the app |

`make test` runs Swift tests and a local HTTP integration suite. Linux builds the portable client and probe. Mac runners also test the app, render the UI, build and sign the bundle, verify the ZIP and launch the panel.

[MIT licensed](LICENSE) · Independent of HeyClicky and Humansongs.
