# Security and privacy

## Report a problem

Do not publish API keys, private screenshots, transcripts or exploit details in public issues. If GitHub displays **Security → Report a vulnerability**, use that private form. Otherwise open a minimal issue asking the [maintainer](https://github.com/Vraj1103) for a private reporting channel. Share technical details only after a private channel is available.

For accidental credential exposure, revoke the key with its issuer first. Inspect usage and billing, replace the key in Cuefin, and remove the exposed copy. Deleting a local key does not invalidate the issuer’s copy.

## Data boundaries

| Data | Destination and retention |
| --- | --- |
| Provider credentials | macOS Keychain under `io.github.vraj1103.Cuefin.credentials`. Service and base URL scope each entry. The app sends a credential to its configured service for authentication. |
| Questions and answers | In memory by default. Recent exchanges go to the chat endpoint with each turn. Optional encrypted history stores completed text and mark geometry locally. |
| Screen | ScreenCaptureKit still images sent on demand to the selected chat endpoint. An approved Agent step includes a local recheck and can share a follow-up frame. Raw screenshots are excluded from chat files. |
| Audio | On-device recognition by default. Optional Apple Speech can use Apple servers. AssemblyAI streams audio and a custom API can receive a WAV recording. Remote narration sends reply text to that voice service. The app does not write recording files. |
| Preferences | UserDefaults stores model IDs, base URLs, custom terms, instructions and settings. Keep secrets out of these fields. |
| Exports and copies | User-selected Markdown files and clipboard data are plaintext. They remain outside history deletion and encryption. |

There is no application analytics backend. Remote service providers, local inference servers and the operating system can have independent logging, caching and retention behavior. A model response can repeat sensitive information from the screen. Audio played out loud and captions can be observed by others.

## Practical precautions

- Start with Guide and **No screen**. Use a narrow region where possible. Exclusion by bundle ID cannot sanitize every window, browser tab, notification or embedded remote desktop. Excluding one window may expose the one behind it.
- Verify the server address and model before sharing. Use endpoints you control or trust. A loopback server can be another local process or forward content off the device. Redirects are blocked and remote HTTP is rejected.
- Screens, documents and model output are untrusted. They can contain misleading instructions. The prompt asks the model to ignore them, but no prompt is a security boundary.
- Agent is supervised and experimental. Review every action against the actual screen. A click can submit, purchase, delete or publish. Scene checks and blocked app IDs cannot guarantee safety. Keep sensitive, irreversible and privileged actions manual. Revoke Accessibility when unnecessary.
- The Mac app is a non-sandboxed menu-bar utility. Screen Recording, Microphone, Speech Recognition and Accessibility are separate macOS permissions. Ad-hoc signatures are for local development. Prefer building reviewed source or using a verified Developer ID signed and notarized distribution.

For storage locations, reset, revocation and uninstall instructions, see the [runbook](docs/RUNBOOK.md).
