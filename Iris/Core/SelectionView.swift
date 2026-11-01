import AppKit

final class SelectionView: NSView {

    private var startPoint: NSPoint = .zero
    private var currentPoint: NSPoint = .zero
    private var isSelecting = false

    var onSelectionComplete: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentPoint = startPoint
        isSelecting = true
    }

    override func mouseDragged(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseUp(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        isSelecting = false

        let rect = normalizedSelectionRect
        if rect.width > AppConstants.minimumSelectionSize
            && rect.height > AppConstants.minimumSelectionSize
        {
            complete(rect)
        } else {
            // A click without a real drag cancels instead of leaving the
            // invisible overlay stuck on screen.
            cancel()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            cancel()
        }
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // Visually invisible, but not fully transparent: macOS passes clicks on
        // alpha-0 pixels through to the windows underneath.
        NSColor(white: 0, alpha: 0.01).setFill()
        dirtyRect.fill()
    }

    /// Ends the selection as cancelled. Safe to call more than once.
    func cancel() {
        isSelecting = false
        let handler = onCancel
        clearHandlers()
        handler?()
    }

    private func complete(_ rect: CGRect) {
        let handler = onSelectionComplete
        clearHandlers()
        handler?(rect)
    }

    /// Each handler resumes a continuation, which must happen exactly once.
    private func clearHandlers() {
        onSelectionComplete = nil
        onCancel = nil
    }

    private var normalizedSelectionRect: CGRect {
        CGRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
    }
}
