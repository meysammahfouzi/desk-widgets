import AppKit
import SwiftUI
import Combine

/// Borderless, always-on-top panel that can be dragged by its background
/// and never steals focus from the app you are working in.
final class FloatingPanel: NSPanel, NSWindowDelegate {
    /// Size of the widget at 100%.
    static let baseSize = WidgetLayout.widget

    /// The module this window shows. Every widget is its own window, so each one moves and resizes on its own.
    let module: Module

    /// How many drop-down panels are open under the widget (0 = closed; the window is taller when open).
    private(set) var trayPanels = 0

    /// Size at 100% in the current state, including any open drop-down panels.
    private var currentBase: NSSize {
        NSSize(width: WidgetLayout.widget.width,
               height: WidgetLayout.widget.height + WidgetLayout.trayExtra(panels: trayPanels))
    }

    /// Blurs whatever is behind the widget. Only visible in glass mode.
    private let glassView = NSVisualEffectView()

    /// Holds the blur layer at the back and the SwiftUI widget in front.
    /// (The blur layer is hidden when glass is off, so it must not be the parent of the widget.)
    private let container = NSView()

    init(module: Module, scale: CGFloat) {
        self.module = module
        let base = FloatingPanel.baseSize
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
        isReleasedWhenClosed = false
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
        let widgetHeight = WidgetLayout.widget.height * s
        let trayHeight = WidgetLayout.trayHeight * s
        let panels = trayPanels
        glassView.maskImage = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            // The widget sits at the top; the drop-down panel, when open, is two more rounded shapes below it.
            let top = NSRect(x: 0, y: rect.height - widgetHeight, width: rect.width, height: widgetHeight)
            NSBezierPath(roundedRect: top, xRadius: radius, yRadius: radius).fill()
            if panels > 0 {
                // The drop-down panels stack under the widget, the first one at the very bottom.
                let gap = WidgetLayout.trayGap * s
                for index in 0..<panels {
                    let y = CGFloat(index) * (trayHeight + gap)
                    let tray = NSRect(x: 0, y: y, width: rect.width, height: trayHeight)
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
    var scale: CGFloat { frame.width / FloatingPanel.baseSize.width }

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
        guard panels != trayPanels else { return }
        let s = scale
        trayPanels = panels
        let newSize = NSSize(width: frame.width, height: currentBase.height * s)
        var newFrame = frame
        newFrame.origin.y += frame.height - newSize.height   // keep the widget where it is
        newFrame.size = newSize
        if panels > 0, let visible = (screen ?? NSScreen.main)?.visibleFrame, newFrame.minY < visible.minY {
            newFrame.origin.y = visible.minY                 // near the bottom of the screen: slide up to fit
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
    /// One floating window per switched-on module.
    private var panels: [Module: FloatingPanel] = [:]
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        syncPanels()

        // Apply the saved glass choice now, and again whenever it changes.
        settings.$glass
            .sink { [weak self] glass in self?.panels.values.forEach { $0.setGlass(glass) } }
            .store(in: &cancellables)

        // Open or close a window as modules are switched on or off.
        // (@Published fires before the value is set, so read the deck on the next turn.)
        deck.$enabled
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncPanels() }
            .store(in: &cancellables)

        // Grow or shrink each window under its widget as the drop-down opens or closes.
        deck.$isOpen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                for (module, panel) in self.panels { panel.setTray(panels: self.deck.panelCount(for: module)) }
            }
            .store(in: &cancellables)
    }

    /// Makes the set of open windows match the switched-on modules.
    private func syncPanels() {
        for (module, panel) in panels where !deck.enabled.contains(module) {
            panel.close()
            panels[module] = nil
        }
        for (index, module) in deck.modules.enumerated() where panels[module] == nil {
            panels[module] = makePanel(for: module, index: index)
        }
    }

    private func scaleKey(_ module: Module) -> String { "scale.\(module.rawValue)" }

    private func makePanel(for module: Module, index: Int) -> FloatingPanel {
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: scaleKey(module)) as? Double
            ?? defaults.object(forKey: "scale") as? Double ?? 1
        let scale = CGFloat(min(3, max(0.25, stored)))

        let panel = FloatingPanel(module: module, scale: scale)
        let hosting = NSHostingView(
            rootView: ScaledMeter(module: module)
                .environmentObject(settings)
                .environmentObject(deck)
                .environmentObject(timerState)
                .environmentObject(ipState)
        )
        hosting.sizingOptions = []   // the window decides the size, not the SwiftUI content
        panel.install(content: hosting)

        // Restore the last position, or start stacked under the other widgets in the top-right corner.
        let name = "DeskWidgetsPanel.\(module.rawValue)"
        if panel.setFrameUsingName(name) {
            panel.setScale(scale, animate: false)
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let top = visible.maxY - 24 - CGFloat(index) * (panel.frame.height + WidgetLayout.trayGap)
            panel.setFrameOrigin(NSPoint(
                x: visible.maxX - panel.frame.width - 24,
                y: max(visible.minY, top - panel.frame.height)
            ))
        }
        panel.setFrameAutosaveName(name)
        panel.setGlass(settings.glass)
        panel.setTray(panels: deck.panelCount(for: module), animate: false)
        panel.orderFrontRegardless()

        // Remember the size the user picked for this widget (menu or edge drag).
        NotificationCenter.default
            .publisher(for: NSWindow.didResizeNotification, object: panel)
            .sink { [weak panel, key = scaleKey(module)] _ in
                guard let panel, panel.isVisible else { return }
                UserDefaults.standard.set(Double(panel.scale), forKey: key)
            }
            .store(in: &cancellables)
        return panel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
