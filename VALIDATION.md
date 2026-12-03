# Local validation — 1.1.0 — 2026-12-02

Environment: arm64 Mac, macOS 27.2.1 (26B131), Apple Swift 6.4.2. Tests used no paid APIs, external models, third-party packages or GitHub Actions.

| Status | Check | Evidence / limit |
| --- | --- | --- |
| PASS | `bash scripts/test.sh` | 29 cleanup cases, idempotence, safe/unsafe shortcut decoding and a 340,000 UTF-16 unit input. Latest large-input run: about 0.066 seconds on this Mac, not a cross-device benchmark. |
| PASS | Shortcut interception state machine | 15 transitions: the configured shortcut, unrelated keys/modifiers, held-key repeats, key release after modifier release, replayed native events, busy state, disabled settings, changed shortcut and tap reset. |
| PASS | `build/cleaner-tests --clipboard` | Separate private named pasteboard: plain text and HTML restoration, preservation of newer data, restoration of an empty board. The user's general pasteboard was not touched by these tests. |
| PASS | `bash scripts/build.sh` | Native arm64 app, macOS 13 deployment target. |
| PASS | `plutil -lint Info.plist` | Valid property list, version 1.1.0. |
| PASS | `codesign --verify --strict build/CleanRead.app` | Local ad-hoc signature. This is not Apple notarization. |
| PASS | Installed binary matches build | SHA-256 checked for both executable copies after installation. |
| PASS | Current system shortcut | Read as Option+/ (key code 44, Carbon modifiers 2048), matching System Settings. Speech preferences were not changed. |
| PASS | Actual permission and event tap | Read-only `--status` reported `trusted: true`, `tapEnabled: true`, `tapPlacement: HID`. The stale permission entry had to be removed and the exact current app added again; an enabled-looking old entry was insufficient after rebuilding. |
| PASS | End-to-end reading on physical Option+/ | Owner selected a paragraph in ChatGPT and explicitly confirmed full reading without the text window after the interruption fix. Earlier checks isolated stale permission and premature removal of the off-screen accessibility source; neither intermediate result was accepted as success. |
| PASS | Selection and handoff diagnostics | The running app reported interceptions, cleaned selections, accessibility capture and native forwards. Status contains no source text, clipboard data or source application identifier. Counts alone are not acoustic evidence. |
| NOT TESTED | Real copy fallback in an application with no AX selection | Snapshot/restoration was tested independently on a private pasteboard; this is not a real application copy integration test. ChatGPT exposed its selection through Accessibility in the physical test. |
| NOT TESTED | Services menu dispatch / every source app / every voice | Provider and registration compile. Native controller pause/stop behavior and original-document word highlighting are not reimplemented. |
| NOT TESTED | Live modification of macOS shortcut settings | Polling and shortcut decoding are implemented; remapping and safe pass-through are covered at the state-machine level. System settings were not changed for a test. |
| NOT TESTED | Intel / older macOS / unusual display arrangements | Only this arm64 Mac was exercised. The off-screen source uses fixed coordinates outside a normal desktop layout. |
| SKIP | Cloud CI | Local-only tests were requested; no workflow was added. |

The native reader must retain access to its off-screen source throughout speech. Returning focus and removing that source caused speech to stop after the first word; keeping it ordered off-screen corrected the observed interruption. The helper takes focus briefly, then returns to the source app if the user did not switch apps. Its text is not displayed on screen, and original-document word highlighting is not reproduced.

Public test fixtures use invented domains and identifiers. Screenshots, private chat identifiers, clipboard contents and permission-panel captures are excluded. App text processing has no network or subprocess calls. The optional read-only status command uses local distributed notifications and does not persist diagnostics. Clipboard fallback can be observed by installed clipboard-history tools or Universal Clipboard; see README.
