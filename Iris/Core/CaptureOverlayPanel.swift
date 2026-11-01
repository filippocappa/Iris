import AppKit

final class CaptureOverlayPanel: NSPanel {

    init(for screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.level = .screenSaver
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.acceptsMouseMovedEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // Window-local coordinates: the content view starts at (0,0), whatever
        // the screen's position in the global desktop space.
        let selectionView = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
        self.contentView = selectionView
        self.setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
}
