# Verify Cuefin

[Mac and Linux CI](https://github.com/Vraj1103/Clicky/actions/workflows/verify.yml) · [Local vision result](evidence/qwen3-vl.json) · [Input image](../Tests/Fixtures/travel.jpg) · [Manual acceptance checklist](RUNBOOK.md#manual-mac-acceptance-checklist)

## Offline browser tour

Open a completed [Verify run](https://github.com/Vraj1103/Clicky/actions/workflows/verify.yml), download **Cuefin-browser-tour** from **Artifacts**, extract it and open `Cuefin-tour.html`. GitHub may ask you to sign in. You can also build both pages from source with Python 3.

```sh
make tour
```

Open `dist/Cuefin-tour.html` in a browser. Select a panel to see the native Mac render. Under **Animations**, play the prepared screen walkthrough or retry diagram, pause or replay, or step through the captions by hand. The examples do not use a model or capture the screen. Under **Pointing test**, switch between the original input and the recorded result. **Replay point** animates the saved coordinates. The page works offline. GitHub links need a connection. Running the actual menu-bar app requires macOS.

Open `dist/Cuefin-flight.html` to [ask about NASA’s 747](FLIGHT.md). It includes a standalone NASA clip and Mac window replay. In recorded mode, no model service is needed. [Browser tests](../Tests/Integration/flight_demo.py) check playback, accessible controls, panel movement during an answer, resize and restore, draft preservation, and opt-in YouTube loading. CI intercepts the YouTube iframe request. It verifies the URL and control flow without contacting YouTube. The optional server tests use a simulated model.

To check a different vision model, save the JSON output from `cuefin-probe` using the same unmarked fixture. For example, with the local server [described below](#a-real-local-vision-request) running, use these commands.

```sh
swift build -c release --product cuefin-probe
CUEFIN_KEY='' CUEFIN_BASE_URL=http://127.0.0.1:18299/v1 CUEFIN_MODEL=qwen3-vl \
  .build/release/cuefin-probe compatible --guide Tests/Fixtures/travel.jpg > dist/result.json
```

Choose **Check your own JSON** and select `dist/result.json`. The page measures the first point on image 1, just like the command-line scorer. File contents stay in the page. **Restore Qwen result** brings back the recorded example. The build cards link to the specific verified revision in [build.json](evidence/build.json). The **Latest builds** link opens the current workflow.

## Check an animated explanation on macOS

Run `make run` on macOS 14.2 or later and configure your model and voice. Use a fictional example rather than private information.

1. Select **Explain** and ask “Show me how a retry avoids writing the same job twice, in three steps.” Choose **No screen**. Look for a diagram and a caption for each step. Follow the highlighted node as the explanation moves on.
2. Open a fictional document, use **Select area**, then ask for a two- or three-step visual walkthrough of controls inside that region. Highlights should point to controls in the capture, and the overlay must not activate them.
3. Replay and step backward and forward. Replay lets you inspect the visuals silently. Clear the drawing or start a new question during playback and make sure the old visuals disappear.
4. Change apps, move to another display, or scroll while the explanation is visible. Coordinates are tied to the captured frame, not a live content anchor. A scroll or external click should dismiss the overlay; ask again after the screen changes.
5. Try with voice disabled and with Reduce Motion enabled. Captions and manual navigation should still work. With a remote voice, step timing is estimated from playback position, not provider word timestamps.

Use `swift test` for the Swift checks. The browser tour verifies sample playback separately; it cannot establish live recognition, coordinate accuracy or speech timing on macOS.

## What ran on a Mac

The [verification run for 0d054c6](https://github.com/Vraj1103/Clicky/actions/runs/49756614374) passed on Apple Silicon, Intel and Linux. Both Mac jobs ran 51 Swift tests each. They also ran a separate loopback HTTP suite, built the release app, verified the signature and unpacked ZIP, and launched the actual menu bar, welcome panel and chat. A temporary home directory exercised installation, replacement and a conflicting app name. Subsequent changes can increase the test count. See the latest workflow for the revision you plan to use.

- [Keychain integration](../Tests/CuefinMacTests/PrivacyTests.swift) writes and updates synthetic credentials on the macOS login keychain. Reset removes all matching entries while preserving an unrelated service.
- [Screen to drawing](../Tests/CuefinMacTests/ScreenToDrawingTests.swift) feeds a fictional document through the native JPEG encoder, request builder, simulated response, parser and real click-through panel. It checks pointer placement and replay.
- [Window tests](../Tests/CuefinMacTests/PanelWindowTests.swift) move an AppKit panel and exercise its resize grip during a reply, then restore the saved layout in a new instance. The [flight replay](../Tests/CuefinMacTests/FlightReplayTests.swift) uses a fixed NASA frame and recorded response while resizing the live native view.
- [Action review](../Tests/CuefinMacTests/ReviewTests.swift) simulates app and image changes to verify that stale or repeated approvals cannot dispatch another action.
- [UI rendering](../Tests/CuefinMacTests/RenderTests.swift) uses SwiftUI and AppKit on Mac runners with invented data. The README images come from these renders.
- [HTTP tests](../Tests/Integration/provider_roundtrip.py) run the compiled probe against a loopback server. Eight provider profiles, two response modes and two input types give 32 combinations, plus a blocked redirect, a redacted rate-limit error and one custom question about a video frame. Blank and oversized prompts must fail locally. These tests do not spend credits or establish access to any paid service.

## A real local vision request

The Swift client also sent the **unmarked** 960 × 704 document below to [Qwen3-VL-2B-Instruct](https://huggingface.co/Qwen/Qwen3-VL-2B-Instruct-GGUF) through a local [llama.cpp b13335](https://github.com/ggml-org/llama.cpp/releases/tag/b13335) server on a Linux CPU. Streaming and plain JSON both produced the [same saved result](evidence/qwen3-vl.json). No OCR or Mac screen permission was used in this probe.

![The unmarked test input, a travel document with a small Share control](../Tests/Fixtures/travel.jpg)

The model answered “Click the Share button in the top right corner of the window.” It returned a point labelled Share at `(710, 125)` on a 0–1000 canvas. Converting it to image pixels gives `(681.6, 88.0)`. The [fixture](../Tests/CuefinMacTests/ExampleDesktop.swift) places the Share button at `(679, 92)`. The point is **4.8 pixels** from the center, inside the 21-pixel ring. This is a single example, not a general accuracy estimate.

Run the scorer from the repository root to independently check the saved output. It needs Python 3 and no network.

```sh
python3 scripts/check-point.py < docs/evidence/qwen3-vl.json
```

To run inference again, use a local llama.cpp server with the model and matching vision projector from the Qwen repository. Substitute the paths on your computer. The model weights are not distributed with Cuefin.

```sh
llama-server -m Qwen3VL-2B-Instruct-Q8_0.gguf \
  --mmproj mmproj-Qwen3VL-2B-Instruct-Q8_0.gguf \
  --host 127.0.0.1 --port 18299 --alias qwen3-vl \
  -c 4096 -t 2 -tb 2 -np 1 --offline --temp 0 --no-warmup --no-webui
```

In a second terminal, from the repository root, run the following commands. For GUI use, choose **OpenAI compatible**, enter `http://127.0.0.1:18299/v1` and model ID `qwen3-vl`, then leave the key blank.

```sh
swift build -c release --product cuefin-probe
for stream in 1 0; do
  CUEFIN_KEY='' CUEFIN_BASE_URL=http://127.0.0.1:18299/v1 \
    CUEFIN_MODEL=qwen3-vl CUEFIN_STREAM="$stream" \
    .build/release/cuefin-probe compatible --guide Tests/Fixtures/travel.jpg \
    | python3 scripts/check-point.py
done
```

Model weights and machine performance can change the output and timing. The first run took about 70 seconds on a two-core CPU allocation. The local client allows 300 seconds between chunks on loopback and 90 seconds on hosted model connections.

## What still needs a physical Mac

The automated suite does not grant real Screen Recording, Microphone or Accessibility permissions. Test a real microphone, speakers, multiple monitors, third-party app controls and macOS prompts on a Mac before relying on those workflows. The packaged development build is ad hoc signed. Apple Developer ID distribution and notarization require a maintainer’s certificates and credentials. See the [runbook](RUNBOOK.md) for those steps.
