import AppKit
import SwiftUI
import Combine

/// What a widget's view needs to know about its window: whether the mouse is over it,
/// and how wide the Timer's bar is while docked.
@MainActor
final class HoverState: ObservableObject {
    @Published var isHovering = false {
        didSet {
            if !isHovering { pickingFace = false }
            onHoverChange?(isHovering)
        }
    }
    /// Told once the new value is in place. (A `$isHovering` subscriber is told before, and resizing
    /// the window from there redraws the widget with the old value.)
    var onHoverChange: ((Bool) -> Void)?
    @Published var barWidth: CGFloat?
    /// The minimized Clock or Timer is a circle.
    @Published var round = false
    /// The Clock is showing its faces to pick from.
    @Published var pickingFace = false
    /// Set while the small Timer shows its time and buttons around the bar.
    @Published var actions: BarHoverLayout?
}

/// Reports when the mouse enters or leaves. SwiftUI's `onHover` is not enough here:
/// the app is never active and its windows never become key, so tracking must be "always".
final class HoverTrackingView: NSView {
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

    private var pinchStart: CGFloat = 1
    private var pinch: CGFloat = 0
    private var pinching = false

    /// Pinching on the trackpad resizes the widget, freely between 25% and 300%.
    override func magnify(with event: NSEvent) {
        guard let panel = window as? FloatingPanel, panel.canPinch else { return }
        if event.phase.contains(.began) || !pinching {
            pinching = true
            pinchStart = panel.scale
            pinch = 0
        }
        pinch += event.magnification
        panel.setScale(PinchScale.apply(start: pinchStart, magnification: pinch), animate: false)
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) { pinch = 0; pinching = false }
    }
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

    /// The sizes the user picked (1 = 100%). Kept apart from the frame, which is rounded
    /// to whole points and would drift with every switch.
    private var fullScale: CGFloat = 1
    private var smallScale: CGFloat = 1

    /// The picked size of the form now showing: the full widget and the small one each have their own.
    private(set) var chosenScale: CGFloat {
        get { isCompact ? smallScale : fullScale }
        set { if isCompact { smallScale = newValue } else { fullScale = newValue } }
    }

    /// Where the picked size of the form now showing is saved.
    var sizeKey: String { SavedSizes.key(module, compact: isCompact) }

    private var status = TimerState.Status.idle
    /// True while the window moves itself, which must not count as a drag.
    private var isAdjusting = false

    /// Whether the main mouse button is held. Tests replace it, so a click elsewhere can't sway them.
    var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }

    /// Called when the user drags this window.
    var onUserDrag: (() -> Void)?

    /// Size at 100% in the current state, including any open drop-down panels.
    private var currentBase: NSSize {
        if isCompact {
            return hover.actions?.size
                ?? CompactLayout.size(for: module, barWidth: hover.barWidth, round: hover.round)
        }
        if let actions = hover.actions { return actions.size }   // the full Days until, with its wing out
        return NSSize(width: WidgetLayout.size(for: module).width,
                      height: WidgetLayout.size(for: module).height + WidgetLayout.trayExtra(panels: trayPanels))
    }

    /// Blurs whatever is behind the widget. Only visible in glass mode.
    private let glassView = NSVisualEffectView()

    /// Holds the blur layer at the back and the SwiftUI widget in front.
    /// (The blur layer is hidden when glass is off, so it must not be the parent of the widget.)
    private let container = HoverTrackingView()

    /// The magnifier pill that appears above this widget while the pointer is over it.
    var magnifier: MagnifierPanel?

    /// Follows the mouse entering and leaving this window.
    var hover: HoverState { container.hover }

    init(module: Module, scale full: CGFloat, smallScale: CGFloat? = nil, compact: Bool, round: Bool = false) {
        self.module = module
        let scale = compact ? smallScale ?? full : full
        let base = compact ? CompactLayout.size(for: module, round: round) : WidgetLayout.size(for: module)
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
        hasShadow = !(compact && CompactLayout.isBadge(module, round: round))   // a badge draws its own
        hover.round = round
        fullScale = full
        self.smallScale = smallScale ?? full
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

        if module == .timer || module == .clock || module == .daysUntil {
            hover.onHoverChange = { [weak self] hovering in
                guard let self else { return }
                if hovering { self.expand(for: self.status) } else { self.collapse() }
            }
        }
    }

    /// The buttons depend on the Timer's state, so the window keeps up with it.
    func follow(_ timer: TimerState) {
        status = timer.status
        timer.onStatusChange = { [weak self] status in
            guard let self else { return }
            self.status = status
            guard self.hover.actions != nil else { return }
            self.collapse()
            self.expand(for: status)
            // Fewer buttons may leave the pointer outside, with no "mouse exited" to say so.
            if !self.frame.contains(NSEvent.mouseLocation) && NSEvent.pressedMouseButtons == 0 {
                DispatchQueue.main.async { self.hover.isHovering = self.frame.contains(NSEvent.mouseLocation) }
            }
        }
    }

    /// The window without the time and buttons shown around the bar: what gets docked and saved.
    var restFrame: NSRect {
        guard let layout = hover.actions else { return frame }
        let bar = barRect(of: layout)
        return NSRect(x: frame.minX + bar.minX, y: frame.minY + bar.minY, width: bar.width, height: bar.height)
    }

    /// The bar inside the expanded window, in screen points from its bottom-left corner.
    private func barRect(of layout: BarHoverLayout) -> NSRect {
        let s = layout.scale
        let height = (layout.bar.height * s).rounded()
        return NSRect(x: (layout.bar.minX * s).rounded(),
                      y: layout.above ? 0 : (layout.size.height * s).rounded() - height,
                      width: (layout.bar.width * s).rounded(), height: height)
    }

    /// Makes room around the small Timer for its time and buttons; the bar stays where it is.
    private func expand(for status: TimerState.Status) {
        guard isCompact || module == .daysUntil, module != .ip, hover.actions == nil else { return }
        // Not while something is being dragged across it.
        if isMouseDown() { return }
        let rest = frame
        let s = scale
        if module == .clock || module == .daysUntil {
            open(wingFor: rest, scale: s)
            return
        }
        let round = hover.round
        let barWidth = CompactLayout.size(for: .timer, barWidth: hover.barWidth, round: round).width
        func layout(above: Bool, timeOnRight: Bool) -> BarHoverLayout {
            BarHoverLayout(status: status, scale: s, barWidth: barWidth, above: above, timeOnRight: timeOnRight,
                           round: round, atRightEdge: atRightEdge)
        }
        var atRightEdge = false
        var next = layout(above: false, timeOnRight: false)
        if let visible = (screen ?? NSScreen.main)?.visibleFrame {
            // The buttons of the circle stick out on both sides of it.
            atRightEdge = round && rest.maxX + (next.size.width - next.bar.width) / 2 * s > visible.maxX
            next = layout(above: rest.minY - (next.size.height * s - rest.height) < visible.minY,
                          timeOnRight: rest.minX - (next.size.width * s - rest.width) / (round ? 2 : 1) < visible.minX)
        }
        show(next, around: rest, scale: s)
    }

    /// Makes room beside the widget for its wing: the small Clock's date, the small Days until event name,
    /// or the full Days until's next date. To the left, or the right at the screen edge.
    private func open(wingFor rest: NSRect, scale s: CGFloat) {
        let text: String
        let badge: CGSize
        let round: Bool
        if module == .clock {
            let now = Date()
            text = ClockFormat.fullWeekday(now) + "\n" + ClockFormat.fullDay(now)
            badge = CompactLayout.size(for: .clock, round: hover.round)
            round = hover.round
        } else {
            guard let wing = DaysUntil.wingText(DaysUntilState.shared.items, now: Date(), compact: isCompact) else { return }
            text = wing
            badge = isCompact ? CompactLayout.size(for: .daysUntil) : WidgetLayout.size(for: .daysUntil)
            round = isCompact
        }
        // As tall as the ring or the clock; the full Days until's wing stays a small tab.
        let tall = module == .clock || isCompact
        var next = BarHoverLayout(wingFor: badge, label: text, scale: s, onRight: false, round: round, fillHeight: tall)
        if let visible = (screen ?? NSScreen.main)?.visibleFrame,
           rest.minX - (next.size.width - badge.width) * s < visible.minX {
            next = BarHoverLayout(wingFor: badge, label: text, scale: s, onRight: true, round: round, fillHeight: tall)
        }
        show(next, around: rest, scale: s)
    }

    /// Grows the window to the layout, leaving the widget itself where it is.
    private func show(_ next: BarHoverLayout, around rest: NSRect, scale s: CGFloat) {
        let bar = barRect(of: next)
        let width = bar.width == 0 ? rest.width : rest.width + ((next.size.width - next.bar.width) * s).rounded()
        hover.actions = next
        move(to: NSRect(x: rest.minX - bar.minX, y: rest.minY - bar.minY,
                        width: width, height: (next.size.height * s).rounded()))
    }

    func collapse() {
        guard hover.actions != nil else { return }
        let rest = restFrame
        hover.actions = nil
        move(to: rest)
    }

    private func move(to newFrame: NSRect) {
        isAdjusting = true
        // A docked bar is moved along with its parent, and must stay where it is.
        // (The magnifier pill is a child too, but it is meant to move along.)
        let docked = (childWindows ?? []).filter { $0 is FloatingPanel }.map { ($0, $0.frame.origin) }
        setFrame(newFrame, display: true)
        docked.forEach { $0.0.setFrameOrigin($0.1) }
        isAdjusting = false
        updateGlassMask()
        invalidateShadow()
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
        let radius = (isCompact ? CompactLayout.cornerRadius(for: module, round: hover.round) : 24) * s
        let compact = isCompact
        let isBadge = CompactLayout.isBadge(module, round: hover.round)
        let actions = hover.actions
        let isRound = hover.round
        let widgetHeight = WidgetLayout.size(for: module).height * s
        let trayHeight = WidgetLayout.trayHeight * s
        let panels = trayPanels
        glassView.maskImage = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            // The widget sits at the top; the drop-down panel, when open, is two more rounded shapes below it.
            let top = compact ? rect
                : NSRect(x: 0, y: rect.height - widgetHeight, width: rect.width, height: widgetHeight)
            if let actions {
                for part in actions.parts {
                    let flipped = NSRect(x: part.minX * s, y: rect.height - part.maxY * s,
                                         width: part.width * s, height: part.height * s)
                    if part == actions.bar && compact && (isRound || isBadge) {
                        let inset = CompactLayout.badgeMargin * s
                        NSBezierPath(ovalIn: flipped.insetBy(dx: inset, dy: inset)).fill()
                        continue
                    }
                    if part == actions.time, actions.isWing {
                        // A wing: curved on its free end only. What goes under the widget is cut off at its edge.
                        let corner = part.height / 2 * s
                        let cutX = actions.timeOnRight ? (actions.bar.maxX - actions.wingCut) * s
                                                       : (actions.bar.minX + actions.wingCut) * s
                        NSGraphicsContext.saveGraphicsState()
                        NSBezierPath(rect: actions.timeOnRight
                            ? NSRect(x: cutX, y: 0, width: rect.width - cutX, height: rect.height)
                            : NSRect(x: 0, y: 0, width: cutX, height: rect.height)).addClip()
                        NSBezierPath(roundedRect: flipped, xRadius: corner, yRadius: corner).fill()
                        NSGraphicsContext.restoreGraphicsState()
                        continue
                    }
                    let corner = (part == actions.bar ? (compact ? 16 : 24) : min(12, part.height / 2)) * s
                    NSBezierPath(roundedRect: flipped, xRadius: corner, yRadius: corner).fill()
                }
                return true
            }
            if compact && isBadge {
                let inset = CompactLayout.badgeMargin * s
                NSBezierPath(ovalIn: rect.insetBy(dx: inset, dy: inset)).fill()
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

    /// Whether pinching may resize this window: not a Timer bar docked to the Clock, which takes the Clock's size.
    var canPinch: Bool { !(module == .timer && isCompact && hover.barWidth != nil) }

    /// Current size as a multiple of the base size (1 = 100%).
    var scale: CGFloat {
        if !inLiveResize, let layout = hover.actions { return layout.scale }
        return frame.width / currentBase.width
    }

    /// Resizes to a multiple of the base size, keeping the top-left corner in place.
    func setScale(_ requested: CGFloat, animate: Bool = true) {
        collapse()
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
    func setCompact(_ compact: Bool, round: Bool = false) {
        guard compact != isCompact else { return }
        collapse()
        isCompact = compact
        let scale = chosenScale   // the new form's size
        hasShadow = !(compact && CompactLayout.isBadge(module, round: round))
        hover.round = round
        hover.barWidth = nil
        hover.pickingFace = false
        trayPanels = 0
        let size = NSSize(width: currentBase.width * scale, height: currentBase.height * scale)
        var newFrame = NSRect(x: frame.maxX - size.width, y: frame.maxY - size.height,
                              width: size.width, height: size.height)
        if let visible = (screen ?? NSScreen.main)?.visibleFrame {
            newFrame.origin.x = max(visible.minX, min(newFrame.minX, visible.maxX - size.width))
            newFrame.origin.y = max(visible.minY, newFrame.minY)
        }
        let appears = isVisible && alphaValue == 1
        if appears { alphaValue = 0 }
        setFrame(newFrame, display: true)
        updateGlassMask()
        invalidateShadow()
        if appears {
            // The new form fades in rather than jumping into place.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                animator().alphaValue = 1
            }
        }
        // A window that shrank away from the pointer gets no "mouse exited".
        hover.isHovering = newFrame.contains(NSEvent.mouseLocation)
    }

    /// Gives the Timer's bar the Clock's width and scale, or with no Clock its own size again.
    func fitBar(under clock: FloatingPanel?) {
        let rest = restFrame
        let barWidth: CGFloat?
        let size: NSSize
        if let clock {
            let width = clock.restFrame.width   // without its date panel
            barWidth = width / clock.scale
            let height = CompactLayout.size(for: .timer).height * clock.scale
            size = NSSize(width: width, height: height.rounded())
        } else {
            guard hover.barWidth != nil else { return }
            barWidth = nil
            let base = CompactLayout.size(for: module)
            size = NSSize(width: base.width * chosenScale, height: base.height * chosenScale)
        }
        guard size != rest.size || barWidth != hover.barWidth else { return }
        let wasExpanded = hover.actions != nil
        collapse()
        hover.barWidth = barWidth
        move(to: NSRect(x: rest.maxX - size.width, y: rest.maxY - size.height,
                        width: size.width, height: size.height))
        if wasExpanded { expand(for: status) }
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

    func applicationWillTerminate(_ notification: Notification) {
        // What is shown around a widget on hover is not part of its saved place.
        panels.values.forEach { $0.collapse() }
    }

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
                for (module, panel) in self.panels { panel.setCompact(compact.contains(module), round: self.deck.isRound(module)) }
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
            panel.childWindows?.filter { $0 is FloatingPanel }.forEach { undock($0) }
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
        // Dock the bar itself; whatever is shown around it on hover hangs off it.
        let rest = bar.restFrame
        let origin = DockLayout.origin(clock: clock.restFrame, bar: rest.size,
                                       gap: WidgetLayout.trayGap * clock.scale, visible: visible)
        bar.setFrameOrigin(NSPoint(x: origin.x - (rest.minX - bar.frame.minX),
                                   y: origin.y - (rest.minY - bar.frame.minY)))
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

    private func makePanel(for module: Module, index: Int) -> FloatingPanel {
        let sizes = SavedSizes.load(module, from: .standard)
        let panel = FloatingPanel(module: module, scale: sizes.full, smallScale: sizes.small,
                                  compact: deck.compact.contains(module),
                                  round: deck.isRound(module))
        if module == .timer {
            panel.follow(timerState)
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
        panel.magnifier = MagnifierPanel(owner: panel)

        // Restore the last position, or start stacked under the other widgets in the top-right corner.
        let name = "DeskWidgetsPanel.\(module.rawValue)"
        if panel.setFrameUsingName(name) {
            panel.setScale(panel.chosenScale, animate: false)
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
            .sink { [weak self, weak panel] _ in
                guard let panel, panel.isVisible else { return }
                UserDefaults.standard.set(Double(panel.chosenScale), forKey: panel.sizeKey)
                if panel.module != .ip { self?.updateDock() }
            }
            .store(in: &cancellables)
        return panel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
