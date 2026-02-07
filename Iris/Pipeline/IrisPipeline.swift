import AppKit
import CoreGraphics
import Foundation
import KeyboardShortcuts

final class IrisPipeline {

    private let captureManager = CaptureManager()
    private let ocrManager = OCRManager()
    private let signalEngine = SignalEngine()

    private var reasoningEngine: ReasoningEngine?
    private var isRunning = false

    init() {
        reloadAPIKey()
        print("[Iris] Pipeline initialized")
    }

    func reloadAPIKey() {
        if let key = KeychainManager.getAPIKey(), !key.isEmpty {
            reasoningEngine = ReasoningEngine(apiKey: key)
            print("[Iris] API key loaded from Keychain")
        } else {
            reasoningEngine = nil
            print("[Iris] No API key found")
        }
    }

    // MARK: - Hotkey

    func registerHotkey() {
        KeyboardShortcuts.onKeyDown(for: .captureQuestion) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await self.executePipeline()
            }
        }

        KeyboardShortcuts.onKeyDown(for: .hardExit) {
            print("[Iris] Hard Exit triggered — terminating")
            NSApplication.shared.terminate(nil)
        }

        KeyboardShortcuts.onKeyDown(for: .softRestart) { [weak self] in
            guard let self else { return }
            print("[Iris] Soft Restart triggered — flushing pipeline")
            self.resetPipeline()
        }

        print("[Iris] Hotkeys registered (Capture, Hard Exit, Soft Restart)")
    }

    func unregisterHotkey() {
        KeyboardShortcuts.disable(.captureQuestion)
        KeyboardShortcuts.disable(.hardExit)
        KeyboardShortcuts.disable(.softRestart)
        print("[Iris] Hotkeys unregistered")
    }

    func resetPipeline() {
        isRunning = false
        reloadAPIKey()
        signalEngine.pipelineStageTap()
        print("[Iris] Pipeline reset — ready")
    }

    // MARK: - Pipeline Execution

    /// Capture -> OCR -> Reason -> Signal
    private func executePipeline() async {
        guard !isRunning else {
            print("[Iris] Pipeline already running, ignoring")
            return
        }
        isRunning = true
        defer { isRunning = false }

        let startTime = CFAbsoluteTimeGetCurrent()
        let mode = SignalMode.current
        print("[Iris] ========== Pipeline started (mode: \(mode.label)) ==========")

        do {
            let defaults = UserDefaults.standard

            // Step 1: Capture
            print("[Iris] Step 1: Waiting for screen selection...")
            let image = try await captureManager.beginCapture()
            let captureTime = CFAbsoluteTimeGetCurrent()
            print("[Iris] Step 1: Captured \(image.width)x\(image.height) image (\(ms(from: startTime, to: captureTime))ms)")

            // Step 2: OCR
            print("[Iris] Step 2: Running OCR...")
            let rawText = try await ocrManager.recognizeText(in: image)
            let ocrTime = CFAbsoluteTimeGetCurrent()
            print("[Iris] Step 2: OCR complete (\(ms(from: captureTime, to: ocrTime))ms)")
            print("[Iris] Step 2: Text [\(rawText.count) chars]:")
            for line in rawText.components(separatedBy: "\n") {
                print("[Iris]   > \(line)")
            }

            // Step 3: Reason (send raw text directly to LLM)
            guard let engine = reasoningEngine else {
                throw IrisError.noAPIKey
            }

            // Haptic: about to send to LLM (toggleable in Settings)
            let sendingHapticEnabled = defaults.object(forKey: "hapticSendingToLLM") == nil
                ? true
                : defaults.bool(forKey: "hapticSendingToLLM")
            if sendingHapticEnabled {
                signalEngine.pipelineStageTap()
            }

            print("[Iris] Step 3: Sending to LLM...")
            let response = try await engine.reason(rawText: rawText)

            let reasonTime = CFAbsoluteTimeGetCurrent()
            print("[Iris] Step 3: LLM answered: \(response.answer) (confidence: \(String(format: "%.2f", response.confidence))) (\(ms(from: ocrTime, to: reasonTime))ms)")
            print("[Iris] Step 3: Raw response: \(response.rawContent)")

            // Record in history
            HistoryManager.add(HistoryManager.Entry(
                id: UUID(),
                date: Date(),
                ocrText: rawText,
                answer: response.answer,
                confidence: response.confidence,
                reasoning: response.rawContent
            ))

            // Step 4: Signal the answer
            let signalDesc: String
            switch mode {
            case .dotPosition:
                signalDesc = "dot at \(answerPosition(response.answer))"
            case .hapticPulses:
                signalDesc = "\(tapCount(response.answer)) tap(s)"
            case .menuBarIcon:
                signalDesc = "menu bar icon → \(response.answer)"
            }
            print("[Iris] Step 4: Signaling — \(signalDesc)")

            signalEngine.signal(answer: response.answer)

            let totalTime = CFAbsoluteTimeGetCurrent()
            print("[Iris] ========== Done in \(ms(from: startTime, to: totalTime))ms ==========")

        } catch IrisError.captureCancel {
            print("[Iris] Cancelled by user (Esc)")
            return

        } catch IrisError.noAPIKey {
            print("[Iris] ERROR: No API key configured")
            signalEngine.signal(answer: "?")

        } catch {
            print("[Iris] ERROR: \(error.localizedDescription)")
            signalEngine.signal(answer: "?")
        }
    }

    // MARK: - Helpers

    private func ms(from start: CFAbsoluteTime, to end: CFAbsoluteTime) -> Int {
        Int((end - start) * 1000)
    }

    private func answerPosition(_ answer: String) -> String {
        switch answer {
        case "A": return "top-left"
        case "B": return "top-right"
        case "C": return "bottom-left"
        case "D": return "bottom-right"
        default: return "center (error)"
        }
    }

    private func tapCount(_ answer: String) -> Int {
        switch answer {
        case "A": return 1
        case "B": return 2
        case "C": return 3
        case "D": return 4
        default: return 5
        }
    }
}
