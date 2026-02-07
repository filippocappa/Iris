import SwiftUI
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let captureQuestion = Self(
        "captureQuestion",
        default: .init(.one, modifiers: [.command, .shift])
    )
}

extension Notification.Name {
    static let irisAPIKeyChanged = Notification.Name("irisAPIKeyChanged")
    static let irisMenuBarIconChange = Notification.Name("irisMenuBarIconChange")
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var pipeline: IrisPipeline?
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create status bar item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "eye.circle", accessibilityDescription: "Iris")
            button.action = #selector(togglePopover)
            button.target = self
        }

        // Create popover with SettingsView
        popover = NSPopover()
        popover.contentSize = NSSize(width: 280, height: 180)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: SettingsView())

        // Create pipeline
        pipeline = IrisPipeline()
        pipeline?.registerHotkey()

        NotificationCenter.default.addObserver(
            forName: .irisAPIKeyChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pipeline?.reloadAPIKey()
        }

        // Listen for menu bar icon changes
        NotificationCenter.default.addObserver(
            forName: .irisMenuBarIconChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            if let icon = notification.userInfo?["icon"] as? String,
               let button = self?.statusItem.button {
                button.image = NSImage(systemSymbolName: icon, accessibilityDescription: "Iris")
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pipeline?.unregisterHotkey()
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}

@main
struct IrisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Empty scene — UI is handled via NSStatusItem + NSPopover in AppDelegate
        Settings { EmptyView() }
    }
}
