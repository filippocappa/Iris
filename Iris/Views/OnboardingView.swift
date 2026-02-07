import SwiftUI
import ApplicationServices

struct OnboardingView: View {
    @State private var screenRecordingGranted: Bool = false
    @State private var accessibilityGranted: Bool = false
    @State private var pollingTask: Task<Void, Never>?

    var onComplete: () -> Void

    private var allGranted: Bool {
        screenRecordingGranted && accessibilityGranted
    }

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "eye.circle.fill")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            Text("Welcome to Iris")
                .font(.title2.bold())

            Text("Iris needs two permissions to work.\nGrant them below, then continue.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            VStack(spacing: 16) {
                PermissionRow(
                    title: "Screen Recording",
                    description: "Capture screen regions for OCR",
                    isGranted: screenRecordingGranted,
                    action: requestScreenRecording
                )

                PermissionRow(
                    title: "Accessibility",
                    description: "Register global keyboard shortcuts",
                    isGranted: accessibilityGranted,
                    action: requestAccessibility
                )
            }
            .padding(.vertical, 8)

            Button("Continue") {
                pollingTask?.cancel()
                onComplete()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!allGranted)
        }
        .padding(32)
        .frame(width: 440, height: 380)
        .onAppear {
            checkPermissions()
            startPolling()
        }
        .onDisappear {
            pollingTask?.cancel()
        }
    }

    // MARK: - Permission Checks

    private func checkPermissions() {
        screenRecordingGranted = CGPreflightScreenCaptureAccess()
        accessibilityGranted = AXIsProcessTrusted()
    }

    // MARK: - Permission Requests

    private func requestScreenRecording() {
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
        openSystemSettings(pane: "Privacy_ScreenCapture")
    }

    private func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private func openSystemSettings(pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Polling

    private func startPolling() {
        pollingTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled {
                    checkPermissions()
                }
            }
        }
    }
}

// MARK: - Permission Row

struct PermissionRow: View {
    let title: String
    let description: String
    let isGranted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(isGranted ? .green : .secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.bold())
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !isGranted {
                Button("Grant") {
                    action()
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
    }
}
