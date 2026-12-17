# Cuefin runbook

This guide covers the Mac app in [Vraj1103/Clicky](https://github.com/Vraj1103/Clicky). The executable and menu-bar item are named **Cuefin**. The bundle ID is `io.github.vraj1103.Cuefin`.

[Install](#install) · [First use](#first-use) · [Permissions](#permissions) · [Controls](#controls) · [Verification](#verification) · [Troubleshooting](#troubleshooting) · [Updates and rollback](#updates-and-rollback) · [Remove Cuefin](#remove-cuefin) · [Release procedure](#release-procedure)

## Install

Use a Mac running macOS Sonoma 14.2 or later. Both Apple Silicon and Intel are supported. Build in a logged-in graphical session. The icon renderer and launch check use AppKit. A hosted model requires a provider account with API access. For a local model, use a running inference server and allow enough memory for the model and its image encoder.

1. Install a current Xcode or Apple Command Line Tools with Swift 5.10 or later. If needed, run `xcode-select --install` and finish the installer. With full Xcode, launch it once to accept its license and finish installing components.
2. Check the active tools. Python 3.9+ is used by the integration tests. The app has no third-party Swift packages.

```sh
xcode-select -p
xcrun --sdk macosx --show-sdk-version
swift --version
git --version
```

3. Build and install to a stable user-owned path. These commands do not need administrator access.

```sh
git clone https://github.com/Vraj1103/Clicky.git
cd Clicky
make install
open ~/Applications/Cuefin.app
```

Look for a cursor with rays in the menu bar. Cuefin has no Dock icon. The welcome panel opens on first launch. Click **Try pointing**, then **Next step** to see how to share a fictional trip document. The demo uses no model, screen capture or clipboard.

For development, run `make run` from the checkout. It opens `dist/Cuefin.app`. Quit the installed copy first. Avoid launching the bare SwiftPM executable for normal use because permissions belong to the signed app bundle.

### Build outputs

| Command | Result |
| --- | --- |
| `make build` | Native release app, ZIP and SHA-256 checksum under `dist/` |
| `make run` | Build and show the local app panel |
| `make install` | Build and replace the matching app in `~/Applications` after you quit |
| `make universal` | Build both architectures and package `dist/Cuefin-macOS-universal.zip` |
| `make test` | Run unit, integration and, on macOS, native UI rendering tests |
| `make tour` | Assemble a [standalone browser tour](VERIFICATION.md#offline-browser-tour) with Python 3 on any OS |
| `make doctor` | Show tool versions and verify the local bundle if present |

The default signature is ad hoc. GitHub Actions stores the universal ZIP and checksum in the **Cuefin-macOS-universal** artifact of each successful Mac build. GitHub may require sign-in. Unpack the outer artifact, then check the inner ZIP with `shasum -a 256 -c Cuefin-macOS-universal.zip.sha256`. A matching checksum verifies file integrity. The development build has no Apple notarization. If Gatekeeper blocks a download, use the source installation above. Keep macOS security protections enabled.

## First use

1. Choose **Connect a model**. Select one of the [provider profiles](PROVIDERS.md), confirm the base URL and model ID, and paste a key into the secure field if required. Use **Text only** for models without vision.
2. Choose **Test connection**. A short text question goes directly to the selected server. Success establishes text access. Image input needs a separate test. Choose **Save & continue** to store the key and configuration.
3. Decide which [permissions](#permissions) to grant. You can leave them all off and type. If macOS requests a restart for Screen Recording, quit and open the same copy of Cuefin. The permissions step resumes after setup saved the model.
4. To share a screenshot per question, turn on **Share this display when I ask** or choose a mode in chat. A macOS permission by itself does not enable this switch. Choose **Start using Cuefin**.
5. Start with **Guide**. Open an ordinary window with no personal data. Select **Select area**, type “Where is the Share button?”, send, then drag a rectangle around the relevant window. Look for a written answer and, when the model returns coordinates, the blue pointer. If there is no Share button, ask about a visible control instead.

For an all-local setup, start a local vision model, set **Voice input** to **On-device**, and **Voice output** to **Mac voice**. Install language resources first. Ensure the chosen local model server itself is configured for local processing. A localhost gateway can still forward requests elsewhere.

## Permissions

Go to **Settings → Privacy** in Cuefin. The **Allow** buttons trigger macOS prompts or open the corresponding System Settings pane. To revoke access, use **System Settings → Privacy & Security** and turn off Cuefin for the relevant capability. Quit and reopen when macOS requests it.

| Permission | When it is needed | If you leave it off |
| --- | --- | --- |
| Screen Recording or Screen & System Audio Recording | Sending screenshots for guidance or reviewing Agent steps | Select **No screen** and use text or voice |
| Microphone | Voice questions and dictation | Type questions |
| Speech Recognition | On-device or Apple Speech transcription | Use typing or configure a remote transcription service |
| Accessibility | Dictating into another app or executing an approved step | Use Guide, or copy a transcript yourself |

The app reads the aggregate modifier state for push-to-talk and registers specific hotkeys. It does not need Input Monitoring or Accessibility for ordinary Guide questions. Screen capture uses still images and excludes the app itself. There is no continuous screen or system-audio recording.

**Sharing modes** persist until you change them. Switching to a new provider or base URL turns sharing off. Choosing a different model on the same endpoint can keep the current mode.

- **No screen** sends the question and recent text context.
- **This display** captures the display under your real pointer when the question is processed.
- **Select area** lets you choose a rectangle on one display for each question. Drag at least 32 points in each direction. Right-click or press Esc to cancel.
- **All displays** includes up to six screens. The display under the pointer is image 1.

In **Privacy**, add running apps to the exclusion list or enter comma-separated bundle IDs. An excluded window may reveal what lies behind it. Notifications, copied text, shared browser tabs and content embedded inside other apps can still appear. Hide sensitive information before asking.

## Controls

| Control | Result |
| --- | --- |
| Click the menu-bar icon | Open or hide the panel |
| Right-click or Control-click the icon | Open controls including Pause, Settings and Quit |
| Option + Shift + Space | Toggle the panel on the display under the pointer |
| Hold Control + Option | Speak after the listening indicator appears. Release to send |
| Microphone button | Start hands-free recording. Send or discard in the panel |
| Hold Option + Shift + D | Dictate directly into a compatible focused field |
| Return / Shift + Return | Send a question / insert a new line in chat |
| Esc | Cancel recording, selection, generation, speech or review, or clear a drawing |
| Pin / expand | Keep chat open when clicking outside / enlarge the panel |

When the panel is hidden, a voice answer can show suggested follow-ups at the top of the display. Click one to open an editable draft. Chat suggestions and example questions also prepare drafts. Check the screen selector and press Return to send. Clear a draft before choosing another prompt. Turn suggestions off in **General**.

The default hold shortcut has a short delay to ignore brief taps. Voice input finishes automatically after 55 seconds. If VoiceOver or another app uses the same modifiers, choose an alternative or **Off** in **Settings → General**. You can also change pointer color, idle visibility, top-center hover, captions, suggestions, login behavior and instructions there.

### Move and resize the panel

Drag the Cuefin name or the small bar at the top of the panel to move it. Drag any edge or the grip in the bottom-right corner to resize. These controls work during setup and while Cuefin is answering. Double-click the title area or use the expand button to switch between the expanded view and your previous size. Pin the panel to keep it visible when you click a different app.

Cuefin saves your placement on this Mac. If you disconnect a monitor or change resolution, the panel fits inside the available display. Right-click the menu-bar icon and choose **Reset Window Layout** to restore automatic placement and the default size. A position you set takes priority over automatically moving the panel out of the way of a drawing.

### YouTube question

Choose **Try a YouTube question…** from the menu-bar icon’s right-click menu. This opens NASA’s public video in the default browser and puts an editable draft in a pinned panel. The browser contacts YouTube. Cuefin waits for you to send the question. [Follow the video walkthrough](FLIGHT.md) to compare the impact of selecting the title and description with the frame.

### Guide, Explain and Agent

Guide is the default. It provides explanations and drawings. Click **Show drawing** on an answer to replay its geometry during the current session. A replay can be stale if the underlying window moved. New screen questions refresh the image.

Choose **Explain** at the top of chat for a visual walkthrough. Try “How does a camera work?” with **No screen**. If your model returns a valid sequence, Cuefin shows a diagram or highlights alongside your work. Click a numbered step in the answer to revisit it after playback, or **Replay visuals** to start over silently. Screen highlights need a fresh question if the screen changes.

Agent requires a shared display or area. Leave the target app in front and choose **Agent** at the top of chat. For a safe test, open a disposable TextEdit document and ask Cuefin to propose a click on a harmless toolbar button. Check the app name, target and action. Begin with **Decline**. Confirm that nothing changed. To run an action, ask again and press **Approve & continue** only after inspecting it.

Each approval is single-use. Cuefin checks the current app, layout and a local image sample again before dispatch. It can click, scroll by a bounded amount, press a navigation key or insert one line in a suitable focused field with an empty selection. Approving a step can send another screenshot of that same area to the same model for the next suggestion. There are at most eight approved steps per task. Proposals expire 75 seconds after capture. Switching spaces, a layout change or Esc invalidates a pending review.

**Always supervise Agent.** Apps and web pages can change between checks. One click may have irreversible consequences. Decline payment, account, credential, installation, publishing, sending and deletion requests. Keep terminals and sensitive applications out of the task. Stopping a task cannot undo an action already dispatched.

### Dictation and voice

Place the insertion point in a normal editable field, hold **Option + Shift + D**, speak, and release. Dictation goes through the configured recognizer and skips the chat model. It can replace a selection you made. If the app, field or selection changed, or if the field is unsupported, copy the transcript from Cuefin instead. Do not dictate secrets.

Choose a language and optional comma-separated custom words in **Settings → Voice**. Select when to read answers aloud, the voice and speed, then click **Save voice**. **Play saved voice** plays a short sample using the saved route. A remote service may charge for this. [Voice service setup](PROVIDERS.md#voice-services) covers authentication and data flow.

### History and keys

- Chats remain in memory until quit by default. History lists chats for the current provider and base URL. Changing models starts a new chat. Starting a new chat also clears recent context for the next question.
- **Keep encrypted chat history** saves up to 20 chats with 50 turns each under `~/Library/Application Support/Cuefin/conversations.v1`. AES-GCM uses a device-local key in Keychain. Turning persistence off deletes the saved archive and key while preserving this session's in-memory chats.
- **Clear chats** deletes all providers’ chat history, including the current conversation. **Reset app & keys** also removes all Cuefin credentials and resets settings. Both require a second click.
- **Forget key** removes the API key for the displayed service and URL. To remove a key for an old custom server, enter its original base URL and service before choosing **Forget key**, or reset all keys.
- Exported Markdown, clipboard contents and remote provider logs are outside the chat archive. Handle these separately. Never paste credentials into prompts, custom terms, instructions or base URLs.

## Verification

From the checkout, run the following checks. They require no provider key.

```sh
make doctor
make test
make universal
dist/Cuefin.app/Contents/MacOS/Cuefin --check-launch
lipo -archs dist/Cuefin.app/Contents/MacOS/Cuefin
codesign --verify --strict --verbose=2 dist/Cuefin.app
(cd dist && shasum -a 256 -c Cuefin-macOS-universal.zip.sha256)
```

Expect a passing Swift suite, passing loopback HTTP cases, a successful launch message, both `arm64` and `x86_64`, and an OK checksum. On Linux, run `make test` for the portable subset. Review the [Verify workflow](https://github.com/Vraj1103/Clicky/actions/workflows/verify.yml) for native results. UI images in the gallery artifacts are rendered from synthetic fixtures.

### Manual Mac acceptance checklist

A local graphical Mac with a microphone and a configured vision model is required for these checks. Use non-sensitive sample data.

- [ ] Fresh install opens the welcome panel. Type a question with all permissions off. Check that the provider receives text only.
- [ ] While a reply streams, move the panel by its title, resize a corner and an edge, then expand and restore. Reopen the panel and restart the app. Check that the custom placement, keyboard focus and scroll area remain usable. Try **Reset Window Layout**.
- [ ] Test a local model with a harmless JPEG via the probe. Repeat through **Select area** in the app.
- [ ] Deny Screen Recording, check the error, grant it and relaunch. Verify a selected region excludes adjacent windows. Repeat on a scaled external display beside or above the main display.
- [ ] Hold to talk. Check the level meter, transcript, spoken answer and captions. Press Esc during capture and again during playback. Confirm that cancelled answers cannot reappear in a later turn.
- [ ] Dictate into a blank TextEdit document. Change the insertion point during the next recording. Verify the transcript remains available for copying and the other field is unchanged.
- [ ] Decline a step, then try approving a harmless action. Change the foreground app before another approval to verify refusal. Check that Guide never dispatches anything.
- [ ] Change servers. Verify sharing returns to **No screen**, chats are separated and a stored key is never reused at another address.
- [ ] Test Dark Mode, Reduce Motion, the alternate shortcut, display disconnect, login item and wake from sleep.
- [ ] Turn history on, quit, reopen and search. Turn history off and confirm no chats persist across another quit.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No icon or panel | Look in the menu bar, including behind hidden menu items. Press Option + Shift + Space. Quit duplicate copies and try `open ~/Applications/Cuefin.app --args --show`. |
| SDK or Swift build error | Run `make doctor`. Select a current Xcode in Xcode → Settings → Locations. After a toolchain change, run `swift package clean` and rebuild. |
| Permission seems granted but capture or insertion fails | Quit Cuefin. Confirm which app path you launched. In the corresponding Privacy & Security pane, disable the old entry and add the installed copy again if needed. Relaunch. Local signatures can change after a rebuild. |
| Black or missing content | Protected video and excluded apps can be absent. Choose a regular document, check which display contains the pointer, and try a region. |
| Response has no marks | Check sharing, **Text only**, model image support and the response protocol. Small local models may describe a screen without producing coordinates. Try a narrower region or a stronger vision model. |
| Cursor or drawing looks stale | Clear it with Esc. Bring the relevant window to the front and ask again. Check **Follow the pointer while idle** and Pause. |
| Shortcut fails | Use the menu or microphone button. Check conflicting shortcuts, VoiceOver, and the **Hold to talk** selector. |
| No transcript or sound | Verify microphone, selected input/output devices and speech permissions. Install the language and voice resources in macOS. For unsupported on-device languages, explicitly choose Apple Speech or an API. Save changes before testing a voice. |
| Cannot insert text | Verify Accessibility and a normal editable field. Some browser editors and protected controls do not support selected-text replacement. Copy the transcript manually. |
| Connection rejected | Verify the [base URL and model ID](PROVIDERS.md). Use the final URL without redirects. Check billing and API access for 401, 402 or 403. For 429, respect the provider’s reset time. Disable streaming for servers that return an incompatible stream. |
| No local model response | Confirm the server and model are running. Use `curl -fsS http://127.0.0.1:11434/api/tags` for Ollama or `curl -fsS http://127.0.0.1:1234/v1/models` for LM Studio. Use the actual local port. |
| Keychain or history locked | Unlock the login keychain and reopen the same signed copy. A missing encryption key cannot recover old data. Only clear the archive if you accept losing it. |

For support, include OS version, architecture, commit, provider profile, sharing mode, safe error text and minimal reproduction steps. Remove credentials, private URLs, real screenshots, recordings, personal data and any model responses containing secrets.

## Updates and rollback

Quit Cuefin first. Record the current revision. Keep changes on their own branch and use a clean checkout for upgrades.

```sh
git rev-parse HEAD
git pull --ff-only
make test
make install
open ~/Applications/Cuefin.app
```

To roll back, use `git worktree add --detach ../Cuefin-rollback KNOWN_GOOD_COMMIT`, substituting the recorded revision. Quit the current copy, enter that worktree, run `make test` and `make install`, then reopen. Recheck permissions. Avoid clearing Keychain or the chat archive as a routine rollback step.

## Remove Cuefin

1. In **General**, switch off **Launch at login**. Check **System Settings → General → Login Items** for old copies.
2. To delete local credentials and conversations, choose **Privacy → Reset app & keys** and confirm. Export anything you need first.
3. Quit from the menu bar and move the app to Trash. Revoke any granted permissions in **Privacy & Security**.
4. If the app cannot open, inspect the Keychain Access items with service `io.github.vraj1103.Cuefin.credentials` and the folder `~/Library/Application Support/Cuefin`. Delete only Cuefin's items if you intend to discard them. Removing the encryption key makes the archive unreadable. Remove saved preferences after quitting with `defaults delete io.github.vraj1103.Cuefin`.
5. Revoke provider keys at the provider if needed. Local deletion leaves provider-side accounts, stored data and issued keys intact.

## Release procedure

1. Update `CFBundleShortVersionString` and increment `CFBundleVersion` in `Resources/Info.plist`. Keep the bundle ID stable. Review the changelog and run the verification and manual checks above on the release revision.
2. For a development build, run `make universal` and label the result as ad hoc and unnotarized. For distribution, use a Mac with a **Developer ID Application** certificate, its private key and an Apple notarization profile in Keychain. Configure the profile interactively with `xcrun notarytool store-credentials cuefin-notary`. Never commit signing credentials.
3. For a signed and notarized build, substitute the exact identity shown by `security find-identity -v -p codesigning`.

```sh
CODE_SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' \
NOTARY_PROFILE='cuefin-notary' make universal
xcrun stapler validate dist/Cuefin.app
spctl --assess --type execute --verbose dist/Cuefin.app
(cd dist && shasum -a 256 -c Cuefin-macOS-universal.zip.sha256)
```

The script signs with the hardened runtime and audio-input entitlement, submits the first ZIP, waits for notarization, staples the ticket, repackages and verifies the extracted app. Stop on any failure. Check the notary submission log before retrying. Developer ID signing alone does not notarize a build.

4. For an authorized release, attach the ZIP and its matching checksum from the same build. Include the source revision, minimum macOS, architectures, signing status, known limitations and rollback instructions. Verify the downloaded archive on a clean Mac before recommending it to users. Keep the previous release available for rollback.
