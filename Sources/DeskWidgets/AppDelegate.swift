import AppKit
import SwiftUI
import Combine

/// What a widget's view needs to know about its window: whether the mouse is over it,
/// and how wide the Timer's bar is while docked.
@MainActor
final class HoverState: ObservableObject {
    @Published var isHovering = false
    @Published var barWidth: CGFloat?
    /// The minimized Clock shows its analog face.
    @Published var dial = false
    /// The Timer's bar shows its action buttons, under it or, at the bottom of the screen, above.
    @Published var actionsShown = false
    @Published var actionsAbove = false
}

/// Reports when the mouse enters or leaves. SwiftUI's `onHover` is not enough here:
/// the app is never active and its windows never become key, so tracking must be "always".
private final class HoverTrackingView: NSView {
    let hover = HoverState()
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // Added once: with .inVisibleRect it follows the view's size by itself, and replacing
        // it while the pointer is inside would lose the "mouse exited".
        guard area == nil else { return }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        self.area = area
    }

    override func mouseEntered(with event: NSEvent) { hover.isHovering = true }
    override func mouseExited(with event: NSEvent) { hover.isHovering = false }
}

/// Borderless, always-on-top panel that can be dragged by its background
/// and never steals focus from the app you are working in.
final class FloatingPanel: NSPanel, NSWindowDelegate {
    /// The module this window shows. Every widget is its own window, so each one moves and resizes on its own.
    let module: Module

    /// How many drop-down panels are open under the widget (0 = closed; the window is taller when open).
    private(set) var trayPanels = 0

    /// Whether the widget is in its small form.
    private(set) var isCompact = false

    /// The size the user picked (1 = 100%), shared by both forms. Kept apart from the frame,
    /// which is rounded to whole points and would drift with every switch.
    private(set) var chosenScale: CGFloat = 1

    private var hoverSink: AnyCancellable?
    /// True while the window moves itself, which must not count as a drag.
    private var isAdjusting = false

    /// Called when the user drags this window.
    var onUserDrag: (() -> Void)?

    /// Size at 100% in the current state, including any open drop-down panels.
    private var currentBase: NSSize {
        if isCompact {
            var size = CompactLayout.size(for: module, barWidth: hover.barWidth, dial: hover.dial)
            if hover.actionsShown { size.height += TimerBarAction.gap + TimerBarAction.rowHeight }
            return size
        }
        return NSSize(width: WidgetLayout.widget.width,
                      height: WidgetLayout.widget.height + WidgetLayout.trayExtra(panels: trayPanels))
    }

    /// Blurs whatever is behind the widget. Only visible in glass mode.
    private let glassView = NSVisualEffectView()

    /// Holds the blur layer at the back and the SwiftUI widget in front.
    /// (The blur layer is hidden when glass is off, so it must not be the parent of the widget.)
    private let container = HoverTrackingView()

    /// Follows the mouse entering and leaving this window.
    var hover: HoverState { container.hover }

    init(module: Module, scale: CGFloat, compact: Bool, dial: Bool = false) {
        self.module = module
        let base = compact ? CompactLayout.size(for: module, dial: dial) : WidgetLayout.widget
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
        isCompact = compact
        hover.dial = dial
        chosenScale = scale
        allowsToolTipsWhenApplicationIsInactive = true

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

        if module == .timer {
            hoverSink = hover.$isHovering.sink { [weak self] hovering in self?.showActions(hovering) }
        }
    }

    /// Grows the small Timer by a row of buttons while the mouse is over it; the bar stays put.
    private func showActions(_ show: Bool) {
        guard isCompact, show != hover.actionsShown else { return }
        // Not while something is being dragged across it.
        if show && NSEvent.pressedMouseButtons & 1 != 0 { return }
        let scale = self.scale
        let extra = ((TimerBarAction.gap + TimerBarAction.rowHeight) * scale).rounded()
        var newFrame = frame
        if show {
            let bottom = (screen ?? NSScreen.main)?.visibleFrame.minY ?? -.greatestFiniteMagnitude
            hover.actionsAbove = frame.minY - extra < bottom
            newFrame.size.height += extra
            if !hover.actionsAbove { newFrame.origin.y -= extra }
        } else {
            newFrame.size.height -= extra
            if !hover.actionsAbove { newFrame.origin.y += extra }
        }
        hover.actionsShown = show
        isAdjusting = true
        setFrame(newFrame, display: true)
        isAdjusting = false
        updateGlassMask()
        invalidateShadow()
    }

    /// How far the window reaches below the bar for its buttons.
    var actionsBelow: CGFloat {
        hover.actionsShown && !hover.actionsAbove
            ? ((TimerBarAction.gap + TimerBarAction.rowHeight) * scale).rounded() : 0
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
        let radius = (isCompact ? CompactLayout.cornerRadius(for: module, dial: hover.dial) : 24) * s
        let compact = isCompact
        let rowHeight = TimerBarAction.rowHeight * s
        let actions = hover.actionsShown ? (above: hover.actionsAbove, height: rowHeight) : nil
        let widgetHeight = WidgetLayout.widget.height * s
        let trayHeight = WidgetLayout.trayHeight * s
        let panels = trayPanels
        glassView.maskImage = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            // The widget sits at the top; the drop-down panel, when open, is two more rounded shapes below it.
            let top = compact ? rect
                : NSRect(x: 0, y: rect.height - widgetHeight, width: rect.width, height: widgetHeight)
            if let actions {
                // The bar and, apart from it, the row of buttons.
                let barHeight = CompactLayout.size(for: .timer).height * s
                let bar = NSRect(x: 0, y: actions.above ? 0 : rect.height - barHeight,
                                 width: rect.width, height: barHeight)
                let row = NSRect(x: 0, y: actions.above ? rect.height - actions.height : 0,
                                 width: rect.width, height: actions.height)
                NSBezierPath(roundedRect: bar, xRadius: radius, yRadius: radius).fill()
                NSBezierPath(roundedRect: row, xRadius: actions.height / 2, yRadius: actions.height / 2).fill()
                return true
            }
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
        if inLiveResize { chosenScale = scale }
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
        chosenScale = scale
        let newSize = NSSize(width: base.width * scale, height: base.height * scale)
        var newFrame = frame
        newFrame.origin.y += frame.height - newSize.height
        newFrame.size = newSize
        setFrame(newFrame, display: true, animate: animate)
    }

    /// Switches between the full and small form. The top-right corner stays put,
    /// so the button just clicked stays near the pointer.
    func setCompact(_ compact: Bool, dial: Bool = false) {
        guard compact != isCompact else { return }
        let scale = chosenScale
        isCompact = compact
        hover.dial = dial
        hover.barWidth = nil
        hover.actionsShown = false
        trayPanels = 0
        let size = NSSize(width: currentBase.width * scale, height: currentBase.height * scale)
        var newFrame = NSRect(x: frame.maxX - size.width, y: frame.maxY - size.height,
                              width: size.width, height: size.height)
        if let visible = (screen ?? NSScreen.main)?.visibleFrame {
            newFrame.origin.x = max(visible.minX, min(newFrame.minX, visible.maxX - size.width))
            newFrame.origin.y = max(visible.minY, newFrame.minY)
        }
        setFrame(newFrame, display: true)
        updateGlassMask()
        invalidateShadow()
        // A window that shrank away from the pointer gets no "mouse exited".
        hover.isHovering = newFrame.contains(NSEvent.mouseLocation)
    }

    /// Gives the Timer's bar the Clock's width and scale, or with no Clock its own size again.
    func fitBar(under clock: FloatingPanel?) {
        let size: NSSize
        if let clock {
            hover.barWidth = clock.frame.width / clock.scale
            size = NSSize(width: clock.frame.width, height: (currentBase.height * clock.scale).rounded())
        } else {
            guard hover.barWidth != nil else { return }
            hover.barWidth = nil
            size = NSSize(width: currentBase.width * chosenScale, height: currentBase.height * chosenScale)
        }
        guard size != frame.size else { return }
        isAdjusting = true
        setFrame(NSRect(x: frame.maxX - size.width, y: frame.maxY - size.height,
                        width: size.width, height: size.height), display: true)
        isAdjusting = false
        updateGlassMask()
        invalidateShadow()
    }

    /// A move with the button held and the pointer on this window is the user dragging it.
    /// (A docked window also moves when its parent is dragged, but then the pointer is on the parent.)
    func windowDidMove(_ notification: Notification) {
        if !isAdjusting, NSEvent.pressedMouseButtons & 1 != 0, frame.contains(NSEvent.mouseLocation) { onUserDrag?() }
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
        syncPanels(animate: false)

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
                self.updateDock()
            }
            .store(in: &cancellables)

        // Shrink or grow widgets as they are minimized or expanded.
        deck.$compact
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] compact in
                guard let self else { return }
                for (module, panel) in self.panels { panel.setCompact(compact.contains(module), dial: module == .clock && self.deck.clockDial) }
                self.updateDock()
            }
            .store(in: &cancellables)
    }

    /// Makes the set of open windows match the switched-on modules, and stops what was closed.
    private func syncPanels(animate: Bool = true) {
        syncActivity(enabled: deck.enabled, timer: timerState, ip: ipState)
        for (module, panel) in panels where !deck.enabled.contains(module) {
            // A closing window must not take a docked one with it.
            undock(panel)
            panel.childWindows?.forEach { undock($0) }
            panels[module] = nil
            fadeOutAndClose(panel)
        }
        for (index, module) in deck.modules.enumerated() where panels[module] == nil {
            let panel = makePanel(for: module, index: index)
            panels[module] = panel
            if animate { fadeIn(panel) }
        }
        updateDock()
    }

    private func undock(_ window: NSWindow) {
        window.parent?.removeChildWindow(window)
    }

    /// Returns an undocked bar to its own size, once any drag of it has ended.
    private func releaseBar(_ bar: FloatingPanel) {
        guard NSEvent.pressedMouseButtons & 1 == 0 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak bar] in
                guard let self, let bar, !self.deck.barIsDocked else { return }
                self.releaseBar(bar)
            }
            return
        }
        bar.fitBar(under: nil)
    }

    /// Puts the Timer's bar under the Clock and attaches it, so they move together; or lets it go.
    private func updateDock() {
        guard let bar = panels[.timer] else { return }
        guard deck.barIsDocked, let clock = panels[.clock] else {
            undock(bar)
            releaseBar(bar)
            return
        }
        bar.fitBar(under: clock)
        let visible = (clock.screen ?? NSScreen.main)?.visibleFrame ?? clock.frame
        // Dock the bar itself; its row of buttons hangs below.
        let barOnly = NSSize(width: bar.frame.width,
                             height: (CompactLayout.size(for: .timer).height * bar.scale).rounded())
        var origin = DockLayout.origin(clock: clock.frame, bar: barOnly,
                                       gap: WidgetLayout.trayGap * clock.scale, visible: visible)
        origin.y -= bar.actionsBelow
        bar.setFrameOrigin(origin)
        if bar.parent !== clock { clock.addChildWindow(bar, ordered: .above) }
    }

    private static let fadeDuration: TimeInterval = 0.18

    private func fadeIn(_ panel: NSPanel) {
        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 1
        }
    }

    private func fadeOutAndClose(_ panel: NSPanel) {
        // Give up the saved-position name now, so a widget reopened during the fade can take it.
        panel.setFrameAutosaveName("")
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.close()
        })
    }

    private func scaleKey(_ module: Module) -> String { "scale.\(module.rawValue)" }

    private func makePanel(for module: Module, index: Int) -> FloatingPanel {
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: scaleKey(module)) as? Double
            ?? defaults.object(forKey: "scale") as? Double ?? 1
        let scale = CGFloat(min(3, max(0.25, stored)))

        let panel = FloatingPanel(module: module, scale: scale, compact: deck.compact.contains(module),
                                  dial: module == .clock && deck.clockDial)
        if module == .timer {
            panel.onUserDrag = { [weak self, weak panel] in
                guard let self, let panel, self.deck.barIsDocked else { return }
                self.undock(panel)
                self.deck.undockBar()
                self.releaseBar(panel)
            }
        }
        let hosting = NSHostingView(
            rootView: ScaledMeter(module: module)
                .environmentObject(settings)
                .environmentObject(deck)
                .environmentObject(timerState)
                .environmentObject(ipState)
                .environmentObject(panel.hover)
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
            .sink { [weak self, weak panel, key = scaleKey(module)] _ in
                guard let panel, panel.isVisible else { return }
                UserDefaults.standard.set(Double(panel.chosenScale), forKey: key)
                if panel.module != .ip { self?.updateDock() }
            }
            .store(in: &cancellables)
        return panel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
