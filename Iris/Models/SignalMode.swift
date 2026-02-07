import Foundation

enum SignalMode: String, CaseIterable, Sendable {
    case dotPosition = "dot"
    case hapticPulses = "haptic"
    case menuBarIcon = "menubar"

    var label: String {
        switch self {
        case .dotPosition: return "Dot"
        case .hapticPulses: return "Haptic"
        case .menuBarIcon: return "Menu Bar"
        }
    }

    var description: String {
        switch self {
        case .dotPosition: return "A=top-left, B=top-right, C=bottom-left, D=bottom-right"
        case .hapticPulses: return "1 tap=A, 2 taps=B, 3 taps=C, 4 taps=D"
        case .menuBarIcon: return "Menu bar icon changes to show the answer"
        }
    }

    static var current: SignalMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "signalMode") ?? "dot"
            return SignalMode(rawValue: raw) ?? .dotPosition
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "signalMode")
        }
    }
}
