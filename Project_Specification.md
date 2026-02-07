# 👁️ Iris: Project Specification

**Objective:** Build Iris as a zero-friction, ultra-discrete macOS agent that captures MCQs, reasons reliably, and communicates answers via minimal signals (visual or haptic) with sub-second latency.

**North Star:** *Capture → Reason → Signal → Vanish*

---

## 0. Principles
* **Discretion beats UX:** Less UI = better product.
* **Latency is a feature:** Every 100 ms matters.
* **Structure > verbosity:** Structured inputs win accuracy.
* **Confidence-aware output:** Signal strength must reflect certainty.
* **macOS-native always:** No hacks, no private APIs. Use Apple Silicon Neural Engine.

---

## 1. Product Scope

### In-Scope
* Multiple-choice questions (A–D primarily).
* On-device OCR (Vision Framework).
* Cloud LLM reasoning (OpenRouter).
* Visual pulses and/or trackpad haptics.
* Menu bar configuration (LSUIElement).

---

## 2. App Architecture

### App Type
* **Agent App:** No Dock icon, no visible window on launch.
* **Entry Point:** `MenuBarExtra` for settings and status.

### Layering (Strict)
* **AppKit:** Capture overlay (`NSPanel`), haptics (`NSHapticFeedbackManager`), global hotkeys.
* **SwiftUI:** Settings UI, Pulse UI configuration.
* **Foundation:** OCR pipeline, networking, response parsing.

### Core Modules
1.  **CaptureManager:** Handles `Cmd+Shift+1` and screen-to-buffer logic.
2.  **OCRManager:** Manages `VNRecognizeTextRequest`.
3.  **PreProcessor:** Cleans OCR text and structures it into JSON.
4.  **ReasoningEngine:** Manages OpenRouter API calls and model fallbacks.
5.  **SignalEngine:** Triggers the Visual Pulse or Taptic Engine.

---

## 3. Global Hotkey & Capture

### Hotkey
* **Combo:** `Command + Shift + 1` (Unused by macOS defaults).
* **Implementation:** Global listener via the `KeyboardShortcuts` package.

### Capture Overlay
* Full-screen transparent `NSPanel` (level: `.screenSaver`).
* Native drag-to-select rectangle logic.
* **Optimized Flow:** On release, grab `CGImage` from screen coordinates. No file is saved to disk.
* **UX Rules:** No animations, no shutter sound. Cancel instantly on `Esc`.

---

## 4. OCR Pipeline (Vision Framework)

### Configuration
* **Engine:** `VNRecognizeTextRequestRevision3`.
* **Language:** Fixed to English/User-choice (disable auto-detection for speed).
* **Optimization:** 1. Run `.fast` OCR.
    2. Evaluate character confidence.
    3. If confidence < 0.8, re-run specific blocks with `.accurate`.

---

## 5. Pre-Processing & Structuring (The Regex Layer)

### Regex Detection
* **Primary:** `(?i)^\s*([A-D])\s*[\.|\)|\-|:]`
* **Logic:** Identifies the start of option blocks to separate the question from the answers.

### Structured Payload
Iris converts raw text into a clean JSON schema before sending to the LLM:
```json
{
  "question": "The text found above the first option...",
  "options": {
    "A": "Text for A",
    "B": "Text for B",
    "C": "Text for C",
    "D": "Text for D"
  }
}