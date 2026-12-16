# Contributing to Cuefin

The app is written in Swift with SwiftUI, AppKit and Apple system frameworks. The protocol and inference library can also be developed on Linux. Please use a recent Swift toolchain and Python 3 for tests.

## Local development

```sh
git clone https://github.com/Vraj1103/Clicky.git
cd Clicky
make doctor
make test
```

On macOS, use `make run` to open the development app or `make install` to build a stable copy in your Applications folder. You can open `Package.swift` in Xcode to edit and debug. Use the packaged app to test macOS permissions. The [runbook](docs/RUNBOOK.md) includes the manual acceptance checklist.

To render SwiftUI fixtures into a new directory on a Mac, run the following commands. Fixtures use a fictional document, in-memory credentials and synthetic responses.

```sh
gallery="$(mktemp -d)"
CUEFIN_RENDER_DIR="$gallery" swift test --filter RenderTests
open "$gallery"
```

The native Keychain round-trip test runs in CI with a unique temporary service and synthetic credentials. It is skipped on a personal Mac unless you explicitly set `CUEFIN_TEST_KEYCHAIN=1`. Ordinary tests use in-memory credentials. The loopback integration tests use the synthetic travel document in `Tests/Fixtures`.

## Testing the browser tour

`make tour` runs with standard Python 3. The optional browser tests use Playwright and Chrome or Chromium. With Python 3.10+ and a browser installed, run the following commands.

```sh
make tour
python3 -m venv .venv
.venv/bin/python -m pip install --only-binary=:all: playwright==1.62.0
.venv/bin/python Tests/Integration/browser_tour.py
```

Set `CUEFIN_BROWSER` to your Chrome or Chromium executable if it is outside the search path. On macOS, for example, use `export CUEFIN_BROWSER='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'`. Alternatively install the matching test browser with `.venv/bin/python -m playwright install chromium`. Screenshots go to `dist/browser/`. Update `docs/evidence/build.json` only after verifying the referenced jobs and counts.

## Changes

1. Fork the repository and create a branch for one change. For larger behavior changes, describe the user problem and intended outcome in an issue first.
2. Keep platform-neutral logic in `CuefinCore`. Prefer injected clients and fake displays in tests. Read the [architecture](docs/ARCHITECTURE.md) before changing the model protocol or action boundary.
3. Add tests for successful and cancelled operations and for invalid or untrusted data. Include display and accessibility checks for UI work. Never require real API keys or paid services in CI.
4. Run `make test` and `git diff --check`. For macOS changes, also verify `make universal` and the [manual checks](docs/RUNBOOK.md#manual-mac-acceptance-checklist) that apply.
5. In a pull request, summarize the user-visible change, test evidence and any remaining limitations. Update the runbook when controls, data flow or installation changes.

Use fabricated samples in fixtures and screenshots. Keep secrets, signing materials, real transcripts, large model weights and build outputs outside Git. Report security issues using [SECURITY.md](SECURITY.md). Contributions are accepted under the repository’s [MIT license](LICENSE).
