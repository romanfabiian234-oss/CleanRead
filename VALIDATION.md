# Local validation — 2026-12-02

Environment: Mac, arm64, macOS 27.2.1 (26B131), Apple Swift 6.4.2. No paid APIs, external models, third-party packages or GitHub Actions were used for tests.

| Status | Check | Evidence / limit |
| --- | --- | --- |
| PASS | `bash scripts/test.sh` | 29 cleanup cases, idempotence for each case, safe/unsafe shortcut decoding, 340,000 UTF-16 unit input. Latest large-input run: approximately 0.06 seconds; this is one local measurement, not a cross-device benchmark. |
| PASS | `bash scripts/build.sh` | Native arm64 app compiled with a macOS 13 deployment target. Older macOS versions and Intel hardware were not exercised. |
| PASS | `plutil -lint Info.plist` | Valid property list. |
| PASS | `codesign --verify --strict build/CleanRead.app` | Local ad-hoc signature verified. This is not Apple notarization. |
| PASS | CLI `--clean` smoke test | URL removed; `32 ГБ`, `INT8`, `LoRA` retained. |
| PASS | Native GUI paste and cleanup | Tested through macOS UI. The first prototype lacked a standard Edit menu; it was corrected and Command+V was retested successfully. |
| PASS | Current system shortcut discovery | Local preference decoded as Option+/ (key code 44, Carbon modifiers 2048); matched the System Settings UI. No system speech settings were modified. |
| PASS | Accessibility permission | CleanRead shown enabled in the macOS permission panel after the owner explicitly approved access. |
| PASS | System speech and controller | The app sent the owner's configured shortcut. The owner explicitly confirmed audible speech and the macOS reading controller. This is owner-observed integration evidence, not an audio recording or automated acoustic analysis. |
| PASS | Physical Control+Option+R from another application | Owner explicitly confirmed selection capture, cleanup and speech. Automated synthetic key input did not reproduce this system hotkey, so it is not counted as automated verification. |
| NOT TESTED | Services menu dispatch | Provider, signature and Info.plist registration were compiled; the actual service invocation was not exercised. |
| NOT TESTED | Every source application / language / voice | Applications differ in accessibility support. Clipboard and editable-window flows are provided as fallbacks. Pronunciation quality was not scored. |
| SKIP | Cloud CI | Tests were requested on the owner's Mac without paid test services. No workflow was added. |

Public test fixtures use invented domains and identifiers. User screenshots, chat identifiers, clipboard contents and permission-panel screenshots are not included in this repository.

Application text processing has no network or subprocess calls. Text is kept in memory for the current window, and the application never writes the system pasteboard. Publication uses GitHub separately from the application.
