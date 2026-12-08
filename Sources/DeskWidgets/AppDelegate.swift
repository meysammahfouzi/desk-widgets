import AppKit
import SwiftUI
import Combine

/// Borderless, always-on-top panel that can be dragged by its background
/// and never steals focus from the app you are working in.
final class FloatingPanel: NSPanel, NSWindowDelegate {
    /// How many widgets sit side by side in the row.
    private(set) var columns: Int

    /// How many drop-down panels are open under the widgets (0 = closed; the window is taller when open).
    private(set) var trayPanels = 0

    /// Size at 100% in the current state, including any open drop-down panels.
    private var currentBase: NSSize {
        WidgetLayout.size(count: columns, panels: trayPanels)
    }

    /// Blurs whatever is behind the widget. Only visible in glass mode.
    private let glassView = NSVisualEffectView()

    /// Holds the blur layer at the back and the SwiftUI widget in front.
    /// (The blur layer is hidden when glass is off, so it must not be the parent of the widget.)
    private let container = NSView()

    init(scale: CGFloat, columns: Int) {
        self.columns = columns
        let base = WidgetLayout.size(count: columns, panels: 0)
        super.init(
            contentRect: NSRect(
                origin: .zero,
                size: NSSize(width: base.width * scale, height: base.height * scale)
            ),
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        delegate = self

        // The glass follows the system appearance: light glass in light mode, dark glass in dark mode.
        glassView.material = .popover
        glassView.blendingMode = .behindWindow
        glassView.state = .active
        // Partly see-through, so the desktop behind shows through the blur and the tint
        // visibly follows whatever is under the widget.
        glassView.alphaValue = 0.55
        glassView.isHidden = true
        contentView = container
        glassView.frame = container.bounds
        glassView.autoresizingMask = [.width, .height]
        container.addSubview(glassView)
    }

    /// Puts the SwiftUI widget on top of the (optional) blur layer.
    func install(content: NSView) {
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
    }

    /// Turns the blurred glass background on or off.
    func setGlass(_ on: Bool) {
        glassView.isHidden = !on
        updateGlassMask()
        invalidateShadow()
    }

    /// Rounds the blur to the widget's corners (24 pt at 100%).
    private func updateGlassMask() {
        let size = glassView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let s = scale
        let radius = 24 * s
        let widgetSize = NSSize(width: WidgetLayout.widget.width * s, height: WidgetLayout.widget.height * s)
        let trayHeight = WidgetLayout.trayHeight * s
        let panels = trayPanels
        let columns = self.columns
        glassView.maskImage = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            // Each widget sits at the top of its column; its drop-down panels, when open, are more rounded shapes below it.
            let gap = WidgetLayout.trayGap * s
            for column in 0..<columns {
                let x = WidgetLayout.columnX(column) * s
                let top = NSRect(x: x, y: rect.height - widgetSize.height, width: widgetSize.width, height: widgetSize.height)
                NSBezierPath(roundedRect: top, xRadius: radius, yRadius: radius).fill()
                // The drop-down panels stack under the widget, the first one at the very bottom.
                for index in 0..<panels {
                    let y = CGFloat(index) * (trayHeight + gap)
                    let tray = NSRect(x: x, y: y, width: widgetSize.width, height: trayHeight)
                    NSBezierPath(roundedRect: tray, xRadius: radius, yRadius: radius).fill()
                }
            }
            return true
        }
    }

    func windowDidResize(_ notification: Notification) {
        updateGlassMask()
    }

    /// Edge-dragging keeps the widget's proportions and stays between 25% and 300%.
    /// This only shapes what the user drags; sizes we set in code are applied as they are.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let base = currentBase
        let width = min(max(frameSize.width, base.width * 0.25), base.width * 3)
        return NSSize(width: width, height: width * base.height / base.width)
    }

    /// Current size as a multiple of the base size (1 = 100%).
    var scale: CGFloat { frame.width / currentBase.width }

    /// Resizes to a multiple of the base size, keeping the top-left corner in place.
    func setScale(_ requested: CGFloat, animate: Bool = true) {
        let base = currentBase
        let scale = min(3, max(0.25, requested))
        let newSize = NSSize(width: base.width * scale, height: base.height * scale)
        var newFrame = frame
        newFrame.origin.y += frame.height - newSize.height
        newFrame.size = newSize
        setFrame(newFrame, display: true, animate: animate)
    }

    /// Shows that many drop-down panels (0 closes them) by growing or shrinking the window downward.
    func setTray(panels: Int, animate: Bool = true) {
        setLayout(columns: columns, panels: panels, animate: animate)
    }

    /// Shows that many widgets side by side, keeping the on-screen scale and the top-left corner.
    func setColumns(_ count: Int, animate: Bool = true) {
        setLayout(columns: count, panels: trayPanels, animate: animate)
    }

    /// Changes the number of widgets and drop-down panels together, keeping the scale and the top-left corner.
    func setLayout(columns newColumns: Int, panels: Int, animate: Bool = true) {
        guard newColumns != columns || panels != trayPanels else { return }
        let s = scale
        columns = newColumns
        trayPanels = panels
        let newSize = NSSize(width: currentBase.width * s, height: currentBase.height * s)
        var newFrame = frame
        newFrame.origin.y += frame.height - newSize.height   // keep the widgets where they are
        newFrame.size = newSize
        if let visible = (screen ?? NSScreen.main)?.visibleFrame {
            // Slide back on screen if the new size would overflow it.
            if newFrame.maxX > visible.maxX { newFrame.origin.x = max(visible.minX, visible.maxX - newFrame.width) }
            if newFrame.minY < visible.minY { newFrame.origin.y = visible.minY }
        }
        setFrame(newFrame, display: true, animate: animate)
        updateGlassMask()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private let deck = DeckState()
    private let timerState = TimerState()
    private let ipState = IPState()
    private var panel: FloatingPanel?
    private var cancellables = Set<AnyCancellable>()

    private let panelName = "DeskWidgetsPanel"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let stored = UserDefaults.standard.object(forKey: "scale") as? Double ?? 1
        let scale = CGFloat(min(3, max(0.25, stored)))

        let panel = FloatingPanel(scale: scale, columns: deck.modules.count)
        let hosting = NSHostingView(
            rootView: ScaledMeter()
                .environmentObject(settings)
                .environmentObject(deck)
                .environmentObject(timerState)
                .environmentObject(ipState)
        )
        hosting.sizingOptions = []   // the window decides the size, not the SwiftUI content
        panel.install(content: hosting)

        // Restore the last position, or start in the top-right corner.
        if panel.setFrameUsingName(panelName) {
            panel.setScale(scale, animate: false)
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(
                x: visible.maxX - panel.frame.width - 24,
                y: visible.maxY - panel.frame.height - 24
            ))
        }
        panel.setFrameAutosaveName(panelName)
        panel.orderFrontRegardless()
        self.panel = panel

        // Apply the saved glass choice now, and again whenever it changes.
        settings.$glass
            .sink { [weak panel] glass in panel?.setGlass(glass) }
            .store(in: &cancellables)

        // Grow or shrink the window as widgets are switched on or off.
        // (@Published fires before the value is set, so read the deck on the next turn.)
        deck.$enabled
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak panel, weak deck] _ in
                guard let deck else { return }
                panel?.setLayout(columns: deck.modules.count, panels: deck.panelCount)
            }
            .store(in: &cancellables)

        // Grow or shrink the window under the widgets as the drop-down opens or closes.
        deck.$isOpen
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak panel, weak deck] _ in
                guard let deck else { return }
                panel?.setLayout(columns: deck.modules.count, panels: deck.panelCount)
            }
            .store(in: &cancellables)

        // Remember the size the user picked (menu or edge drag).
        NotificationCenter.default
            .publisher(for: NSWindow.didResizeNotification, object: panel)
            .sink { [weak panel] _ in
                guard let panel, panel.isVisible else { return }
                UserDefaults.standard.set(Double(panel.scale), forKey: "scale")
            }
            .store(in: &cancellables)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
