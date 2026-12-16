# Architecture

Cuefin is a Swift Package Manager project with a thin app launcher. The app runs on macOS 14.2 and later. The protocol, request, validation, geometry and conversation code builds on macOS and Linux. There is no Cuefin backend.

```mermaid
flowchart LR
    U[Voice or chat] --> C[Companion]
    C -->|Question and optional images| M[ModelClient]
    S[ScreenCaptureKit] -->|Current area only| C
    M -->|HTTPS or loopback| P[Chosen model]
    P --> D[ResponseDecoder]
    D --> G[Guidance]
    G -->|Answer| T[Panel, captions and speech]
    G -->|Geometry| O[Click-through overlays]
    G -->|Agent proposal| R[Native review]
    R -->|User approval| V[Recheck app and image]
    V -->|One action| A[macOS Accessibility and events]
    A -->|Same area, bounded steps| C
```

## Code map

| Target / path | Responsibility |
| --- | --- |
| `Sources/CuefinCore` | Model and voice protocols, service configuration, streaming parsers, validation, drawing geometry, conversation limits and hotkey debounce |
| `Sources/Cuefin/App` | Application lifecycle, main-actor coordinator, permissions, preferences, Keychain and optional encrypted history |
| `Sources/Cuefin/Desktop` | Screen capture, area picker, focus checks, reviewed actions, global shortcuts and overlay panels |
| `Sources/Cuefin/Speech` | Audio engine, Apple recognition, optional API clients and speech playback |
| `Sources/Cuefin/UI` | SwiftUI onboarding, conversation, appearance, permissions and review views |
| `Sources/Launcher` | Entry point for `Cuefin.app` |
| `Sources/Probe` | A terminal client for testing chat and vision without the Mac UI |
| `Tests` | Unit tests, native interaction and preview fixtures, loopback HTTP integration |
| `Resources` and `scripts` | Info.plist, hardened-runtime entitlement, packaging, installation and diagnostics |

`Package.swift` conditionally adds `CuefinKit`, `Launcher` and Mac tests on macOS. A second OS can reuse `CuefinCore` and supply its own shell, platform permissions, secure storage, input capture, playback and desktop actions. The current coordinator uses AppKit types and lives with the Mac shell.

## From question to answer

1. A shortcut or the panel starts a turn. `Companion` issues a generation ID and cancels prior captures, listeners, speech and tasks. UI callbacks validate that ID. Hotkey voice and dictation have different release paths.
2. `Microphone` installs a tap only while recording. On-device recognition requires explicit local recognition support. An optional WAV route uploads on release. The streaming route queues 80 ms packets, replaces partial turns by index and waits for the final transcript. Dictation branches directly to field insertion or copy recovery.
3. `TurnEngine` snapshots settings and validates the model and key. `DesktopCapture` takes one image per selected area, excluding Cuefin and configured apps. A region uses ScreenCaptureKit’s source rectangle. The JPEG long side is capped at 1,568 pixels, or 1,280 for more than two screens.
4. `ModelInput` supplies the current question, instructions, up to eight complete recent exchanges within 16,000 characters, and current images. History cannot cross the provider and base URL boundary. Earlier images, raw OCR results and action objects are omitted.
5. `ProviderRequest` builds the dialect-specific payload. `PrivateHTTP` uses ephemeral sessions, no cookies, no credential storage, no URL cache and no redirects. Response bodies have byte limits. `ResponseDecoder` handles SSE, Ollama NDJSON and ordinary JSON, including split UTF-8 and incomplete streams.
6. `Guidance.visibleText` separates spoken text from metadata before updating the UI. `SentenceQueue` feeds the system voice at complete sentence boundaries. Remote speech synthesis receives the completed visible text. The optional on-device OCR pass can refine a guide point near matching text. It cannot alter an action.
7. `OverlayController` draws click-through layers on the relevant screens. The companion animates independently of the hardware pointer. A user click, scrolling, Esc, layout change or timeout removes stale guidance. Stored drawing geometry can be replayed during the session.
8. Only complete exchanges enter history. Optional AES-GCM persistence stores text and drawing geometry. The device-local key is held separately in Keychain. A locked or unreadable archive is never silently overwritten.

## Response format

Any model can return ordinary prose. For on-screen guidance, the system prompt requests one optional trailing `<cue>` block after a visible answer. A conventional JSON object lets the same decoder work across providers without vendor-specific tool calls.

```text
Choose Share in the upper-right corner.
<cue>{"marks":[{"type":"point","screen":1,"x":935,"y":148,"label":"Share"}],"next":["Where do I copy the link?"]}</cue>
```

The top left of each supplied image is `(0,0)` and the bottom right is `(1000,1000)`. Screens are numbered from 1 in request order, with the pointer display first for all-display requests. A region has its own coordinates. `CuefinCore.Canvas` converts these to bottom-left-origin AppKit points, independent of backing scale and negative monitor offsets.

| Field | Validation |
| --- | --- |
| `marks` | Up to eight marks. Each needs a captured screen number and valid coordinates. `point` uses x and y. `note` requires a label. `ring` and `box` use opposite corners. `arrow` and `line` use start and end coordinates x, y, x2, y2. Labels are single-line and at most 48 characters. |
| `next` | Up to three suggested user prompts, 80 characters each. Sending one starts a new question with the selected sharing mode. |
| `action` | One optional proposal in Agent. Guide always discards it. The app never evaluates model-generated code. |

Malformed metadata falls back to the visible answer where possible. An empty answer is an error. A parsed action is data awaiting local review. Example proposal objects follow.

```json
{"type":"click","screen":1,"x":410,"y":230}
```

```json
{"type":"scroll","screen":1,"x":450,"y":580,"direction":"down"}
```

```json
{"type":"type","screen":1,"text":"Draft itinerary"}
```

```json
{"type":"key","screen":1,"key":"tab"}
```

## Action boundary

The app creates a `ReviewTicket` bound to a process, bundle identifier, display and region, 96 × 64 grayscale image sample, capture time, goal and step. Keyboard requests require the original focused element inside the shared area. An insertion also requires an empty selection. The review marker is generated from the validated action. Model-provided marks are discarded for the review.

Approval consumes the exact ticket synchronously. The coordinator hides the panel, verifies the app and display, takes a local check image, compares the scene and rechecks the target. `MacActions` requires Accessibility access and checks application ownership, protected fields and focus where applicable. Keys are limited to Tab, Escape and arrows. A click, scroll, key or insertion dispatches at most once per approval. A follow-up cannot widen the capture region. A changed foreground app, stale sample, cancellation, expiration or the step cap ends the sequence.

Image sampling is a heuristic. Some content changes are too small to detect and a foreground app can change after a check. See the [security policy](../SECURITY.md) before enabling Agent.

## Extending the client

For an OpenAI-compatible server, try the existing profile first. To add a new wire protocol, add a `Provider` and `Dialect`, build the request in `ProviderRequest`, and parse streaming and plain responses in `ResponseDecoder`. Keep authorization scoped to the new service. Test image payloads, partial Unicode, truncation, redacted errors, cancellation and redirect blocking. Add a loopback case in `Tests/Integration/provider_roundtrip.py` and document settings in [Providers](PROVIDERS.md).

A different inference engine can implement `ModelClient.answer` and inject a factory into `Companion`. Keep screen capture, speech and action execution on the application side of that interface.
