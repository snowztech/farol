import AppKit
import SwiftUI

/// A scroll bar that sits on the theme: no track, and a slim knob in the text's color.
/// macOS still decides when it shows, from the trackpad or mouse and System Settings. Only the drawing is Farol's.
/// The system's draws a light track that stands out on a dark theme.
final class ThemeScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let slot = rect(for: .knob)
        guard !slot.isEmpty else { return }
        let thickness: CGFloat = 6
        let knob = bounds.height > bounds.width
            ? NSRect(x: slot.midX - thickness / 2, y: slot.minY + 2, width: thickness, height: slot.height - 4)
            : NSRect(x: slot.minX + 2, y: slot.midY - thickness / 2, width: slot.width - 4, height: thickness)
        // The label color as the window's appearance resolves it, which follows the theme. Stronger while dragged.
        NSColor.labelColor.withAlphaComponent(hitPart == .knob ? 0.45 : 0.25).setFill()
        NSBezierPath(roundedRect: knob, xRadius: thickness / 2, yRadius: thickness / 2).fill()
    }
}

extension NSScrollView {
    /// Farol's scroll bars in place of the system's, for each one this scroll view shows.
    func useThemeScrollers() {
        if hasVerticalScroller, !(verticalScroller is ThemeScroller) { verticalScroller = ThemeScroller() }
        if hasHorizontalScroller, !(horizontalScroller is ThemeScroller) { horizontalScroller = ThemeScroller() }
    }
}

extension View {
    /// Farol's scroll bars for the SwiftUI scroll view this is inside. Put it on the scroll view's content.
    func themeScrollers() -> some View {
        background(ScrollerSwap())
    }
}

/// Finds the scroll view SwiftUI made around the content and gives it Farol's scroll bars.
private struct ScrollerSwap: NSViewRepresentable {
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) {}

    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Once SwiftUI has finished putting the scroll view together around it.
            DispatchQueue.main.async { [weak self] in self?.enclosingScrollView?.useThemeScrollers() }
        }
    }
}
