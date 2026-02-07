import AppKit
import ScreenCaptureKit

final class CaptureManager {

    private var overlayPanel: CaptureOverlayPanel?

    func beginCapture() async throws -> CGImage {
        guard let screen = NSScreen.main else {
            throw IrisError.noScreen
        }

        let panel = CaptureOverlayPanel(for: screen)
        self.overlayPanel = panel
        panel.makeKeyAndOrderFront(nil)

        let appKitRect: CGRect
        do {
            appKitRect = try await withCheckedThrowingContinuation { continuation in
                let selectionView = panel.contentView as! SelectionView

                selectionView.onSelectionComplete = { rect in
                    continuation.resume(returning: rect)
                }

                selectionView.onCancel = {
                    continuation.resume(throwing: IrisError.captureCancel)
                }
            }
        } catch {
            panel.orderOut(nil)
            self.overlayPanel = nil
            throw error
        }

        let sckRect = convertToSCKCoordinates(appKitRect: appKitRect, screen: screen)

        let image = try await captureRegion(
            sckRect,
            on: screen,
            excludingPanelWithNumber: panel.windowNumber
        )

        panel.orderOut(nil)
        self.overlayPanel = nil

        return image
    }

    // MARK: - Coordinate Conversion

    /// Convert AppKit coordinates (bottom-left origin) to ScreenCaptureKit
    /// coordinates (top-left origin) relative to the given screen.
    ///
    /// Formula: sckY = screenHeight - relativeY - selectionHeight
    private func convertToSCKCoordinates(
        appKitRect: CGRect,
        screen: NSScreen
    ) -> CGRect {
        let relativeX = appKitRect.origin.x - screen.frame.origin.x
        let relativeY = appKitRect.origin.y - screen.frame.origin.y
        let screenHeight = screen.frame.height

        let sckY = screenHeight - relativeY - appKitRect.height

        return CGRect(
            x: relativeX,
            y: sckY,
            width: appKitRect.width,
            height: appKitRect.height
        )
    }

    // MARK: - ScreenCaptureKit Capture

    private func captureRegion(
        _ rect: CGRect,
        on screen: NSScreen,
        excludingPanelWithNumber windowNumber: Int
    ) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )

        guard let display = content.displays.first(where: {
            $0.displayID == screen.displayID
        }) else {
            throw IrisError.noDisplay
        }

        let panelWindowID = CGWindowID(windowNumber)
        let excludeWindows = content.windows.filter { $0.windowID == panelWindowID }

        let filter = SCContentFilter(display: display, excludingWindows: excludeWindows)

        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int(rect.width * screen.backingScaleFactor)
        config.height = Int(rect.height * screen.backingScaleFactor)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.captureResolution = .best

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )

        return image
    }
}
