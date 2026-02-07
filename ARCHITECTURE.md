# Iris — Architecture Documentation

## Overview

Iris is a discrete macOS menu-bar agent that captures multiple-choice questions (MCQs) from the screen, reads them via OCR, sends the raw text to an LLM for reasoning, and signals the correct answer back through haptic feedback or a visual dot — all without any visible window.

### Data Flow

```
Hotkey (Cmd+Shift+1)
    |
    v
 CaptureManager  — drag-select a region on screen
    |
    v
  OCRManager      — Vision framework extracts text from the screenshot
    |
    v
ReasoningEngine   — sends raw OCR text to OpenRouter (LLM chain-of-thought)
    |
    v
 SignalEngine      — haptic taps or a colored dot at a screen corner
```

The entire pipeline typically completes in 2-4 seconds.

---

## Project Configuration

| Setting | Value |
|---------|-------|
| Platform | macOS 26.2 |
| Language | Swift 5 |
| UI Framework | AppKit + SwiftUI |
| Build System | Xcode 26.2 |
| Actor Isolation | `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` |
| File Discovery | `PBXFileSystemSynchronizedRootGroup` (auto) |
| App Type | LSUIElement (no Dock icon) |
| Sandbox | Enabled (network.client only) |
| Dependencies | `KeyboardShortcuts` 2.x (SPM) |

---

## File-by-File Breakdown

### Entry Point

#### `IrisApp.swift`
The `@main` entry point. Defines three things:

1. **`KeyboardShortcuts.Name.captureQuestion`** — the default hotkey binding (Cmd+Shift+1).
2. **`AppDelegate`** — creates the `IrisPipeline` on launch, registers the hotkey, and listens for API key changes via `NotificationCenter`.
3. **`IrisApp`** — a SwiftUI `App` with a `MenuBarExtra` (eye icon in the menu bar). Clicking it opens the `SettingsView` popover. No main window.

### Config

#### `Config/AppConstants.swift`
A `nonisolated enum` (not a class/struct) holding all compile-time constants. Marked `nonisolated` because the project-wide default actor isolation is `@MainActor`, but background actors like `ReasoningEngine` and `OCRManager` need to read these values without crossing actor boundaries.

Constants include:
- **`openRouterEndpoint`** — the OpenRouter chat completions URL.
- **`modelFallbackChain`** — ordered list of LLM models to try: claude-3.5-haiku (fastest), claude-3.5-sonnet, gpt-4o-mini.
- **`maxResponseTokens`** — maximum tokens the LLM can generate (512, enough for chain-of-thought reasoning + JSON answer).
- **`llmTemperature`** — 0.1 (nearly deterministic).
- **`ocrConfidenceThreshold`** — 0.8; if fast OCR exceeds this, skip the slower accurate pass.
- **`minimumSelectionSize`** — 10pt minimum drag selection to avoid accidental clicks.
- **`keychainService` / `keychainAccount`** — identifiers for Keychain storage.

### Models

#### `Models/IrisError.swift`
A unified `enum IrisError: LocalizedError, Sendable` covering every failure mode in the app:
- `noScreen` / `noDisplay` — ScreenCaptureKit setup failures
- `captureCancel` — user pressed Escape during selection
- `captureFailed(underlying:)` — ScreenCaptureKit returned an error
- `ocrNoResults` — Vision framework found no text
- `noAPIKey` — no API key in Keychain
- `keychainError(status:)` — macOS Keychain operation failed
- `apiError(statusCode:)` — HTTP error from OpenRouter
- `parseError` — LLM response couldn't be parsed
- `allModelsFailed` — every model in the fallback chain errored

#### `Models/ReasoningResponse.swift`
A simple `Sendable` struct with three fields:
- `answer: String` — the letter (A/B/C/D) or "?" on error
- `confidence: Double` — 0.0 to 1.0
- `rawContent: String` — the full LLM response text (includes chain-of-thought reasoning for debug logs)

#### `Models/SignalMode.swift`
An enum with two cases:
- `.dotPosition` — show a colored dot at a screen corner (A=top-left, B=top-right, C=bottom-left, D=bottom-right)
- `.hapticPulses` — deliver haptic taps (1=A, 2=B, 3=C, 4=D)

Persisted in `UserDefaults` under the key `"signalMode"`. Exposes a static `current` computed property for read/write access.

### Utilities

#### `Utilities/KeychainManager.swift`
A static-only enum wrapping the macOS Security framework. Three operations:
- **`getAPIKey()`** — queries the Keychain for the stored OpenRouter key. Returns `nil` if not found.
- **`setAPIKey(_:)`** — deletes any existing entry, then adds the new key. Throws `IrisError.keychainError` on failure.
- **`deleteAPIKey()`** — removes the key from Keychain.

Uses `kSecClassGenericPassword` with service `"dev.iris.openrouter"` and account `"api-key"`.

#### `Utilities/NSScreen+DisplayID.swift`
A tiny extension on `NSScreen` that extracts the `CGDirectDisplayID` from the screen's device description dictionary. This ID is needed to match an `NSScreen` to an `SCDisplay` in ScreenCaptureKit.

### Core Modules

#### `Core/CaptureManager.swift`
Orchestrates the screen capture flow:

1. **Overlay** — creates a `CaptureOverlayPanel` covering the entire main screen.
2. **Selection** — uses `withCheckedThrowingContinuation` to bridge the callback-based `SelectionView` mouse events into async/await. The user drags to select a region; pressing Escape throws `captureCancel`.
3. **Coordinate conversion** — AppKit uses a bottom-left origin; ScreenCaptureKit uses top-left. The conversion formula:
   ```
   relativeX = appKitRect.x - screen.frame.x
   relativeY = appKitRect.y - screen.frame.y
   sckY = screenHeight - relativeY - selectionHeight
   ```
4. **ScreenCaptureKit capture** — queries `SCShareableContent` for the matching display, excludes the overlay panel window, and calls `SCScreenshotManager.captureImage`. Captures at Retina resolution (`backingScaleFactor`).

#### `Core/CaptureOverlayPanel.swift`
An `NSPanel` subclass configured for invisible full-screen overlay:
- `styleMask: [.borderless, .nonactivatingPanel]` — no title bar, doesn't steal focus
- `level: .screenSaver` — floats above all other windows
- `backgroundColor: NSColor.black.withAlphaComponent(0.01)` — nearly invisible but captures mouse events
- Hosts a `SelectionView` as its content view

#### `Core/SelectionView.swift`
An `NSView` that tracks mouse drag to define a rectangular selection:
- `mouseDown` — records start point, begins selection
- `mouseDragged` — updates current point, triggers redraw
- `mouseUp` — finalizes selection, calls `onSelectionComplete` callback if the rect exceeds `minimumSelectionSize`
- `keyDown` — Escape key (keyCode 53) calls `onCancel`
- `draw` — renders a semi-transparent white rectangle with border during drag
- The `normalizedSelectionRect` computed property handles any drag direction

#### `Core/OCRManager.swift`
An explicit `actor` (to avoid blocking the MainActor) using Apple's Vision framework:
- **Two-tier OCR strategy**: first tries `.fast` recognition. If average confidence is below `ocrConfidenceThreshold` (0.8), falls back to `.accurate` (slower but better quality).
- Uses `VNRecognizeTextRequestRevision3` with English language.
- Language correction is enabled only for the `.accurate` pass.
- Joins all recognized text observations with newlines.

#### `Core/ReasoningEngine.swift`
An explicit `actor` that sends raw OCR text to OpenRouter and parses the response:

**Prompt (Chain-of-Thought)**:
The prompt instructs the LLM to:
1. Reason step by step about each option (2-4 sentences)
2. Output a JSON object `{"answer": "X", "confidence": 0.95}` on the last line

This chain-of-thought approach forces the model to "think through" the legal question before committing to an answer, significantly improving accuracy.

**Model Fallback Chain**:
Tries each model in `AppConstants.modelFallbackChain` sequentially. If one fails (network error, rate limit, etc.), moves to the next. Only throws if all models fail.

**API Call**:
- POST to OpenRouter's `/v1/chat/completions` endpoint
- Bearer token authentication (API key from Keychain)
- Headers include `HTTP-Referer: Iris/1.0` and `X-Title: Iris` (OpenRouter requirements)

**Response Parsing** (three strategies, tried in order):
1. **Last-line JSON scan** — splits response by newlines, takes the last non-empty line, attempts JSON parse for `answer` + `confidence` fields
2. **JSON regex scan** — searches the full text for a `{"answer": "X", "confidence": N}` pattern anywhere
3. **Bare letter fallback** — searches for a standalone letter A-D using `\b([A-D])\b`, assigns confidence 0.5

#### `Core/SignalEngine.swift`
Delivers the answer to the user through two modes:

**Pipeline Step Feedback** — `stepTap()`: a soft `.levelChange` haptic at each pipeline step. This is distinctly softer than the answer taps, so the user can tell the difference between "pipeline progress" and "here's your answer."

**Dot Position Mode**:
- Creates a 16x16 `NSWindow` at a screen corner based on the answer letter
- A=top-left, B=top-right, C=bottom-left, D=bottom-right, error=center
- Window is floating, transparent, ignores mouse events
- Hosts a `PulseOverlayView` (SwiftUI) that fades in and out
- Confidence-based haptic: high (>=0.8) = double `.alignment` tap (200ms apart), medium (>=0.5) = single `.alignment` tap, low = soft `.levelChange` tap
- Auto-dismisses after 1.8s (2.5s for errors)

**Haptic Pulses Mode**:
- Sequence: one soft `.levelChange` "get ready" tap, then a 400ms pause, then strong `.alignment` counting taps spaced 300ms apart
- A=1 tap, B=2 taps, C=3 taps, D=4 taps
- Error "?" = 5 rapid `.generic` taps (120ms apart, no lead-in)
- The lead-in tap tells you "answer incoming" — then you just count the strong taps

### Views

#### `Views/SettingsView.swift`
The menu bar popover UI, built in SwiftUI:
- **Status indicator** — green dot + "Ready" or red dot + "API Key Required"
- **API key field** — `SecureField` with Save button. Stores to Keychain via `KeychainManager`, then posts `irisAPIKeyChanged` notification so the pipeline reloads
- **Response mode picker** — segmented control switching between Dot Position and Haptic Pulses
- **Hotkey recorder** — `KeyboardShortcuts.Recorder` for customizing the capture hotkey
- **Quit button** — terminates the app

#### `Views/PulseOverlayView.swift`
A SwiftUI `Circle` view used by `SignalEngine` for the dot position mode:
- Color reflects confidence: green (>=0.8), yellow (>=0.5), orange (<0.5), red (error)
- Animates: scale 0.3 -> 1.0 + fade in (0.15s), then fade out + scale down (0.3s after 1.2s delay)

### Pipeline

#### `Pipeline/IrisPipeline.swift`
The central orchestrator. Connects all modules:

1. **Init** — loads API key from Keychain, creates `ReasoningEngine` if key exists
2. **Hotkey registration** — uses `KeyboardShortcuts.onKeyDown` to trigger pipeline execution
3. **Pipeline execution** (async):
   - Guard against concurrent runs (`isRunning` flag)
   - Haptic tap: pipeline starting
   - Step 1: `CaptureManager.beginCapture()` + haptic tap
   - Step 2: `OCRManager.recognizeText()` + haptic tap
   - Step 3: `ReasoningEngine.reason()` + haptic tap
   - Step 4: `SignalEngine.signal()`
   - Full debug logging with `[Iris]` prefix and millisecond timing for each step
4. **Error handling** — cancel = silent, no API key = signal "?", other errors = signal "?" + log

### Configuration Files

#### `Iris.entitlements`
Two entitlements:
- `com.apple.security.app-sandbox` — required for App Store / notarization
- `com.apple.security.network.client` — allows outbound HTTP requests to OpenRouter

#### `.gitignore`
Excludes: Xcode build artifacts, DerivedData, xcuserdata, .DS_Store, Swift Package Manager cache, secret files (*.env, secrets.plist, credentials.json), and the .claude/ directory.

---

## Concurrency Architecture

The project uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, meaning every type is implicitly `@MainActor` unless opted out. This is handled as follows:

| Type | Isolation | Why |
|------|-----------|-----|
| `IrisPipeline` | `@MainActor` (default) | UI orchestration, hotkey handling |
| `CaptureManager` | `@MainActor` (default) | NSPanel/NSView management |
| `SignalEngine` | `@MainActor` (default) | NSWindow management, haptics |
| `SettingsView` | `@MainActor` (default) | SwiftUI view |
| `OCRManager` | explicit `actor` | Vision framework work off main thread |
| `ReasoningEngine` | explicit `actor` | Network I/O off main thread |
| `AppConstants` | `nonisolated enum` | Readable from any isolation context |
| `IrisError` | `Sendable enum` | Throwable across actor boundaries |
| `ReasoningResponse` | `Sendable struct` | Passable across actor boundaries |
| `SignalMode` | `Sendable enum` | Readable from any context |

---

## Signal Modes

### Dot Position Mode
The answer letter maps to a screen corner:
```
 A (top-left)          B (top-right)
      *                      *




 C (bottom-left)       D (bottom-right)
      *                      *
```
A colored 16px dot appears at the corresponding corner and fades away after ~1.8 seconds. Dot color indicates confidence (green/yellow/orange/red).

### Haptic Pulses Mode
The answer is delivered as a sequence of trackpad taps:

1. **Lead-in**: one soft `.levelChange` tap ("get ready")
2. **400ms pause**
3. **Counting taps**: strong `.alignment` taps, 300ms apart

| Answer | Counting Taps |
|--------|--------------|
| A | 1 strong tap |
| B | 2 strong taps |
| C | 3 strong taps |
| D | 4 strong taps |
| Error | 5 rapid taps (no lead-in) |

The lead-in tap feels distinctly softer than the counting taps, making it easy to know when to start counting.

### Pipeline Step Taps
During the pipeline, soft `.levelChange` taps fire at each step (capture done, OCR done, LLM sent, etc.). These feel distinctly different from the strong `.alignment` answer taps.

---

## Build & Run

### Prerequisites
- macOS 26.2+
- Xcode 26.2+
- An OpenRouter API key

### Steps
1. Open `Iris.xcodeproj` in Xcode
2. Build and run (Cmd+R) — the app appears as an eye icon in the menu bar
3. Click the eye icon, paste your OpenRouter API key, click Save
4. Press Cmd+Shift+1 to capture a question
5. Drag to select the question area on screen
6. Wait ~2-4 seconds for the answer signal

### Building as .app
1. In Xcode: Product > Archive
2. In the Organizer: Distribute App > Copy App
3. The `.app` bundle can be placed in `/Applications`

---

## Debug Logging

All pipeline activity is logged to the terminal with the `[Iris]` prefix:
```
[Iris] ========== Pipeline started (mode: Dot Position) ==========
[Iris] Step 1: Waiting for screen selection...
[Iris] Step 1: Captured 1200x800 image (1523ms)
[Iris] Step 2: Running OCR...
[Iris] Step 2: OCR complete (234ms)
[Iris] Step 2: Text [450 chars]:
[Iris]   > Quale tra i seguenti principi...
[Iris] Step 3: Sending to LLM...
[Iris] Step 3: LLM answered: B (confidence: 0.92) (1847ms)
[Iris] Step 3: Raw response: [full chain-of-thought + JSON]
[Iris] Step 4: Signaling — dot at top-right
[Iris] ========== Done in 3604ms ==========
```

With chain-of-thought enabled, the "Raw response" field shows the model's reasoning, which is invaluable for understanding why a particular answer was chosen.
