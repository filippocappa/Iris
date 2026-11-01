import AppKit
import SwiftUI

final class SignalEngine {

    private var pulseWindow: NSWindow?
    /// Bumped for every menu-bar answer so only the latest one's timer reverts the icon.
    private var menuBarSignalID = 0
    private let performer = NSHapticFeedbackManager.defaultPerformer

    // MARK: - Pipeline Stage Tap

    /// Single strong tap for pipeline stage feedback.
    /// Uses `.default` timing so macOS can schedule it even if trackpad isn't active yet.
    func pipelineStageTap() {
        performer.perform(.alignment, performanceTime: .now)
    }

    // MARK: - Answer Signal

    func signal(answer: String) {
        // Error: distinct rapid buzz + visual
        if answer == "?" {
            signalError()
            return
        }

        let mode = SignalMode.current

        switch mode {
        case .dotPosition:
            showPulse(answer: answer)

        case .hapticPulses:
            deliverAnswerTaps(answer: answer)

        case .menuBarIcon:
            showMenuBarAnswer(answer: answer)
        }
    }

    // MARK: - Error Signal

    /// 3 rapid strong taps (80ms apart) — feels like one long powerful buzz.
    /// Also fires visual signal based on current mode.
    private func signalError() {
        // Strong error buzz
        for i in 0..<3 {
            let delay = Double(i) * 0.08
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
                performer.perform(.alignment, performanceTime: .now)
            }
        }

        // Visual error signal
        let mode = SignalMode.current
        switch mode {
        case .dotPosition:
            showPulse(answer: "?")
        case .menuBarIcon:
            showMenuBarAnswer(answer: "?")
        case .hapticPulses:
            break // haptic already fired
        }
    }

    func dismiss() {
        pulseWindow?.orderOut(nil)
        pulseWindow = nil
    }

    // MARK: - Haptic: Answer Taps

    /// A=1 tap, B=2 taps, C=3 taps, D=4 taps.
    /// Strong `.alignment` taps, spaced by `answerTapDelay` (UserDefaults, default 0.3s).
    private func deliverAnswerTaps(answer: String) {
        let count: Int
        switch answer {
        case "A": count = 1
        case "B": count = 2
        case "C": count = 3
        case "D": count = 4
        default:  count = 0
        }

        guard count > 0 else { return }

        let storedDelay = UserDefaults.standard.double(forKey: "answerTapDelay")
        let tapDelay = storedDelay > 0 ? storedDelay : 0.3

        for i in 0..<count {
            let delay = Double(i) * tapDelay
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
                performer.perform(.alignment, performanceTime: .now)
            }
        }
    }

    // MARK: - Menu Bar Icon Mode

    /// Temporarily change the menu bar icon to show the answer letter.
    /// Reverts to the normal icon after 3 seconds.
    private func showMenuBarAnswer(answer: String) {
        let iconName: String
        switch answer {
        case "A": iconName = "a.circle.fill"
        case "B": iconName = "b.circle.fill"
        case "C": iconName = "c.circle.fill"
        case "D": iconName = "d.circle.fill"
        default:  iconName = "exclamationmark.triangle.fill"
        }

        NotificationCenter.default.post(
            name: .irisMenuBarIconChange,
            object: nil,
            userInfo: ["icon": iconName]
        )

        // Revert after 3 seconds, unless a newer answer has replaced this one
        menuBarSignalID += 1
        let signalID = menuBarSignalID
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let self, self.menuBarSignalID == signalID else { return }
            NotificationCenter.default.post(
                name: .irisMenuBarIconChange,
                object: nil,
                userInfo: ["icon": "eye.circle"]
            )
        }
    }

    // MARK: - Visual Pulse (dot position mode)

    private func showPulse(answer: String) {
        dismiss()

        guard let screen = NSScreen.underMouse else { return }

        let dotSize = CGSize(width: 16, height: 16)
        let padding: CGFloat = 30
        let frame = screen.visibleFrame

        let origin: CGPoint
        switch answer {
        case "A":
            origin = CGPoint(
                x: frame.minX + padding,
                y: frame.maxY - dotSize.height - padding
            )
        case "B":
            origin = CGPoint(
                x: frame.maxX - dotSize.width - padding,
                y: frame.maxY - dotSize.height - padding
            )
        case "C":
            origin = CGPoint(
                x: frame.minX + padding,
                y: frame.minY + padding
            )
        case "D":
            origin = CGPoint(
                x: frame.maxX - dotSize.width - padding,
                y: frame.minY + padding
            )
        default:
            origin = CGPoint(
                x: frame.midX - dotSize.width / 2,
                y: frame.midY - dotSize.height / 2
            )
        }

        let window = NSWindow(
            contentRect: CGRect(origin: origin, size: dotSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]

        let isError = answer == "?"
        let pulseView = NSHostingView(
            rootView: PulseOverlayView(isError: isError)
        )
        window.contentView = pulseView
        window.orderFront(nil)
        self.pulseWindow = window

        let displayDuration: TimeInterval = isError ? 2.5 : 1.8

        // Only dismiss this dot, not a newer one shown in the meantime
        DispatchQueue.main.asyncAfter(deadline: .now() + displayDuration) { [weak self, weak window] in
            guard let self, let window, self.pulseWindow === window else { return }
            self.dismiss()
        }
    }
}
