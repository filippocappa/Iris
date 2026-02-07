# Iris

Iris is a discrete, native macOS utility that feels like part of the system. It captures MCQs from your screen, processes text instantly using Apple's Vision OCR, and signals the answer via Haptic Feedback or a subtle status icon. Lightweight, battery-friendly, and blazing fast.

## Quick Start

1. **Download** the latest release from [GitHub Releases](https://github.com/filippocappa/Iris/releases) — grab the `.zip` file.
2. **Install** by Unzipping and dragging `Iris.app` into your `/Applications` folder.
3. **Launch (Important):**
   Since this is a private tool and not signed with an Apple Developer ID, macOS may block the first launch. To bypass this:
   * **Right-click** (or Control-click) `Iris.app` in Finder.
   * Select **Open** from the menu.
   * Click **Open** in the dialog box that appears.
   *(You only need to do this once. Future launches will work normally.)*

   > **Note:** If you see a message saying the app is "damaged and can't be opened," open Terminal and run:
   > `xattr -cr /Applications/Iris.app`
   > Then try opening it again.

4. On first launch, grant the permissions it requests (Screen Recording and Accessibility).
5. Click the **eye icon** in the menu bar, open **Settings**, and paste your [OpenRouter](https://openrouter.ai/) API key.
6. Press **Cmd+Shift+1** to capture your first question.

## Requirements

- macOS 15.0 or later
- An [OpenRouter](https://openrouter.ai/) API key (free tier available)

## Development Setup

1. Clone the repo:
   ```
   git clone https://github.com/filippocappa/Iris.git
   cd Iris
   ```

2. Open in Xcode (16+):
   ```
   open Iris.xcodeproj
   ```

3. Build and run (Cmd+R). Iris appears as an eye icon in the menu bar.

4. Click the eye icon, then open **Settings** > **General** tab. Paste your OpenRouter API key and click **Save**.

5. Press **Cmd+Shift+1** to capture a question.

## How It Works

```
Hotkey (Cmd+Shift+1)
  --> Drag to select a screen region
  --> OCR extracts text (Vision framework, two-tier: fast then accurate)
  --> LLM reasons through the question (chain-of-thought via OpenRouter)
  --> Answer is signaled back to you
```

The full pipeline runs in 2-4 seconds.

## Signal Modes

Switch between modes using the **Response Mode** picker in the popover menu.

| Mode | How it works |
|------|-------------|
| **Dot** | A small dot appears at a screen corner: A = top-left, B = top-right, C = bottom-left, D = bottom-right |
| **Haptic** | Trackpad taps: A = 1 tap, B = 2 taps, C = 3 taps, D = 4 taps |
| **Menu Bar** | The menu bar icon changes to show the answer letter (a/b/c/d) for 3 seconds |

Errors show as a red dot (center), 3 rapid taps, or an exclamation icon.

## Keyboard Shortcuts

All shortcuts are configurable in **Settings > General > Shortcuts**.

| Shortcut | Default | Description |
|----------|---------|-------------|
| Capture | Cmd+Shift+1 | Capture a question from the screen |
| Hard Exit | Cmd+Shift+X | Immediately terminate Iris |
| Soft Restart | Cmd+Shift+R | Reset the pipeline (unstick a frozen run, reload API key) |

## Settings

Click the eye icon > **Settings** to open the settings window:

| Tab | What you can configure |
|-----|----------------------|
| **General** | API key (with live validation), keyboard shortcuts |
| **Models** | LLM fallback chain — add, remove, reorder, and enable/disable models |
| **Prompt** | Edit the system prompt sent to the LLM. Use `{OCR_TEXT}` as a placeholder for the captured text |
| **Language** | Choose OCR recognition languages (default: Italian + English) |
| **Haptics** | Toggle the pipeline haptic tap, adjust delay between answer taps |
| **History** | View past questions, answers, and LLM reasoning. Click an entry to expand details |

## Project Structure

```
Iris/
  IrisApp.swift              # Entry point, NSStatusItem + NSPopover
  Config/
    AppConstants.swift        # All constants (API endpoint, models, thresholds)
  Core/
    CaptureManager.swift      # Screen capture via ScreenCaptureKit
    CaptureOverlayPanel.swift # Invisible full-screen overlay for selection
    SelectionView.swift       # Mouse drag selection handling
    OCRManager.swift          # Vision framework OCR (actor)
    ReasoningEngine.swift     # OpenRouter LLM API calls (actor)
    SignalEngine.swift        # Haptic, dot, and menu bar icon signaling
  Models/
    IrisError.swift           # Unified error enum
    ReasoningResponse.swift   # LLM response struct
    SignalMode.swift          # Signal mode enum (dot/haptic/menubar)
  Pipeline/
    IrisPipeline.swift        # Orchestrates the full capture-to-signal flow
  Utilities/
    APIKeyValidator.swift     # Validates API key against OpenRouter
    HistoryManager.swift      # JSON persistence for question history
    KeychainManager.swift     # macOS Keychain wrapper for API key
    NSScreen+DisplayID.swift  # CGDirectDisplayID helper
  Views/
    OnboardingView.swift      # First-launch permission onboarding
    SettingsView.swift        # Popover + tabbed Settings window
    PulseOverlayView.swift    # Animated dot overlay
```

## Building a Standalone App

1. In Xcode: **Product > Archive**
2. In the Organizer: **Distribute App > Copy App**
3. Move the `.app` to `/Applications`

Iris runs as an LSUIElement (no Dock icon) — it lives entirely in the menu bar.

## License

Private project.
