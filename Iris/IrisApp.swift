import SwiftUI
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let captureQuestion = Self(
        "captureQuestion",
        default: .init(.one, modifiers: [.command, .shift])
    )
    static let hardExit = Self(
        "hardExit",
        default: .init(.x, modifiers: [.command, .shift])
    )
    static let softRestart = Self(
        "softRestart",
        default: .init(.r, modifiers: [.command, .shift])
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
    private var onboardingWindow: NSWindow?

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

        // Register notification observers
        registerNotificationObservers()

        // Check if onboarding is needed
        let permissionsGranted = CGPreflightScreenCaptureAccess() && AXIsProcessTrusted()

        if permissionsGranted {
            startPipeline()
        } else {
            showOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pipeline?.unregisterHotkey()
    }

    // MARK: - Setup

    private func registerNotificationObservers() {
        NotificationCenter.default.addObserver(
            forName: .irisAPIKeyChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.pipeline?.reloadAPIKey()
        }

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

    private func startPipeline() {
        pipeline = IrisPipeline()
        pipeline?.registerHotkey()
    }

    private func showOnboarding() {
        let onboardingView = OnboardingView { [weak self] in
            guard let self else { return }
            self.startPipeline()
            // Defer window teardown so the SwiftUI view can clean up first
            DispatchQueue.main.async {
                self.onboardingWindow?.close()
                self.onboardingWindow = nil
            }
        }

        let hostingController = NSHostingController(rootView: onboardingView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 380),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Iris Setup"
        window.contentViewController = hostingController
        window.center()
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        onboardingWindow = window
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
