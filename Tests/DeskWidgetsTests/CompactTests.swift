import Foundation
import SwiftUI
import Testing
@testable import DeskWidgets

@MainActor
struct CompactTests {
    func freshDefaults() -> UserDefaults {
        let name = "CompactTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func widgetsStartFull() {
        let deck = DeckState(defaults: freshDefaults())
        #expect(deck.compact.isEmpty)
    }

    @Test func compactModeIsRememberedPerWidget() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.setCompact(.clock, true)
        deck.setCompact(.ip, true)
        deck.setCompact(.ip, false)
        #expect(DeckState(defaults: defaults).compact == [.clock])
    }

    @Test func aCompactWidgetHasNoDropDown() {
        let deck = DeckState(defaults: freshDefaults())
        deck.toggleDropDown()
        deck.setCompact(.ip, true)
        #expect(deck.panelCount(for: .ip) == 0)
        #expect(deck.panelCount(for: .clock) == 1)
    }

    @Test func theBarDocksOnlyUnderAnOpenClock() {
        let deck = DeckState(defaults: freshDefaults())
        #expect(!deck.barIsDocked)
        deck.setCompact(.timer, true)
        #expect(deck.barIsDocked)
        deck.setEnabled(.clock, false)
        #expect(!deck.barIsDocked)
    }

    @Test func aDraggedBarStaysUndockedUntilMinimizedAgain() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.setCompact(.timer, true)
        deck.undockBar()
        #expect(!deck.barIsDocked)
        #expect(!DeckState(defaults: defaults).barIsDocked)
        deck.setCompact(.timer, false)
        deck.setCompact(.timer, true)
        #expect(deck.barIsDocked)
    }

    @Test(arguments: [
        (TimerState.Status.idle, 0.0, 0.0, 0.0),
        (.running, 300.0, 300.0, 0.0),
        (.running, 75.0, 300.0, 0.75),
        (.paused, 150.0, 300.0, 0.5),
        (.finished, 0.0, 300.0, 1.0),
    ])
    func theBarFillsAsTimePasses(status: TimerState.Status, remaining: Double, total: Double, fill: Double) {
        #expect(TimerBar.fill(status: status, remaining: remaining, total: total) == fill)
    }

    @Test func theBarDocksUnderTheClockWithItsRightEdge() {
        let origin = DockLayout.origin(
            clock: CGRect(x: 1000, y: 600, width: 338, height: 176),
            bar: CGSize(width: 338, height: 28), gap: 8,
            visible: CGRect(x: 0, y: 0, width: 1440, height: 900))
        #expect(origin == CGPoint(x: 1000, y: 564))
    }

    @Test func theBarGoesAboveAClockAtTheBottomOfTheScreen() {
        let origin = DockLayout.origin(
            clock: CGRect(x: 1000, y: 10, width: 176, height: 60),
            bar: CGSize(width: 338, height: 28), gap: 8,
            visible: CGRect(x: 0, y: 0, width: 1440, height: 900))
        #expect(origin == CGPoint(x: 838, y: 78))
    }

    /// Each button's circle must be inside the small widget's rounded outline, and the two apart,
    /// also when the buttons grow on a small widget.
    @Test(arguments: Module.allCases, [0.25, 0.4, 1.0, 3.0])
    func buttonsFitInsideTheSmallShape(module: Module, scale: Double) {
        let size = CompactLayout.size(for: module)
        let corner = CompactLayout.cornerRadius(for: module)
        let frames = CompactLayout.buttonFrames(for: module, scale: scale)
        #expect(frames.count == 2)
        for frame in frames {
            #expect(frame.width == HoverControlLayout.diameter(scale: scale))
            let dx = max(0, corner - frame.midX, frame.midX - (size.width - corner))
            let dy = max(0, corner - frame.midY, frame.midY - (size.height - corner))
            #expect(hypot(dx, dy) + frame.width / 2 <= corner)
            #expect(CGRect(origin: .zero, size: size).contains(frame))
        }
        #expect(!frames[0].intersects(frames[1]))
    }

    /// A window at a given size setting must never grow when its widget is minimized.
    @Test(arguments: Module.allCases)
    func aSmallWidgetIsSmallerThanTheFullOne(module: Module) {
        let size = CompactLayout.size(for: module)
        #expect(size.width <= WidgetLayout.size(for: module).width)
        #expect(size.height < WidgetLayout.size(for: module).height)
    }

    @MainActor
    @Test(arguments: Module.allCases)
    func minimizingASmallSettingNeverMakesTheWindowBigger(module: Module) {
        let panel = FloatingPanel(module: module, scale: 0.4, compact: false)
        let full = panel.frame
        panel.setCompact(true)
        #expect(panel.frame.width <= full.width)
        #expect(panel.frame.height < full.height)
        panel.setCompact(false)
        #expect(abs(panel.frame.width - full.width) < 1)
    }
}

/// Draws each widget for real, so a view that is missing something it needs fails here.
@MainActor
struct CompactRenderTests {
    @Test(arguments: Module.allCases, [false, true])
    func everyWidgetRenders(module: Module, compact: Bool) {
        let name = "CompactRenderTests.\(UUID().uuidString)"
        let deck = DeckState(defaults: UserDefaults(suiteName: name)!)
        deck.setCompact(module, compact)
        let hover = HoverState()
        hover.isHovering = true
        let host = NSHostingView(rootView: ScaledMeter(module: module)
            .environmentObject(AppSettings.shared)
            .environmentObject(deck)
            .environmentObject(TimerState())
            .environmentObject(IPState())
            .environmentObject(hover))
        let panel = FloatingPanel(module: module, scale: 1, compact: compact)
        panel.install(content: host)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        #expect(image.pixelsWide > 0)
    }
}

@MainActor
struct DockedBarTests {
    @Test(arguments: [false, true], [0.4, 1.0, 1.5])
    func theDockedBarIsAsWideAsTheClock(clockCompact: Bool, scale: Double) {
        let clock = FloatingPanel(module: .clock, scale: scale, compact: clockCompact)
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.fitBar(under: clock)
        #expect(bar.frame.width == clock.frame.width)
        #expect(abs(bar.scale - clock.scale) < 0.02)
    }

    @Test func anUndockedBarGoesBackToItsOwnSize() {
        let clock = FloatingPanel(module: .clock, scale: 0.4, compact: true)
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.fitBar(under: clock)
        bar.fitBar(under: nil)
        #expect(bar.frame.width == 338)
        #expect(bar.frame.height == 32)
    }

    @Test(arguments: [0.25, 0.4, 1.0, 3.0])
    func buttonsFitInANarrowBar(scale: Double) {
        let width = CompactLayout.size(for: .clock).width
        let size = CompactLayout.size(for: .timer, barWidth: width)
        #expect(size.width == width)
        let frames = CompactLayout.buttonFrames(for: .timer, scale: scale, barWidth: width)
        #expect(frames.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
        #expect(!frames[0].intersects(frames[1]))
    }
}

struct DigitalDigitTests {
    @Test func eachDigitLightsItsOwnSegments() {
        #expect(SevenSegment.segments(for: 8) == Set(SevenSegment.Segment.allCases))
        #expect(SevenSegment.segments(for: 1) == [.upperRight, .lowerRight])
        #expect(SevenSegment.segments(for: 0).count == 6)
        #expect(!SevenSegment.segments(for: 0).contains(.middle))
        #expect(Set((0...9).map { SevenSegment.segments(for: $0) }).count == 10)
    }

    @Test func theColonIsOnForTheFirstHalfOfEachSecond() {
        #expect(SevenSegment.colonLit(at: Date(timeIntervalSinceReferenceDate: 100.0)))
        #expect(!SevenSegment.colonLit(at: Date(timeIntervalSinceReferenceDate: 100.5)))
        #expect(SevenSegment.colonLit(at: Date(timeIntervalSinceReferenceDate: 101.1)))
    }
}

/// Japan's flag is white apart from the middle, so white at the rim means the flag reaches it.
@MainActor
struct FlagFillTests {
    @Test(arguments: [84.0, 96.0, 148.0])
    func theFlagFillsTheWholeCircle(size: Double) {
        setenv("DESKWIDGETS_DEMO_IP", "203.0.113.42,JP,Japan", 1)
        defer { unsetenv("DESKWIDGETS_DEMO_IP") }
        let ip = IPState()
        ip.start()
        let host = NSHostingView(rootView: IPFlagWell(size: size)
            .environmentObject(ip).environmentObject(AppSettings.shared))
        host.frame = NSRect(x: 0, y: 0, width: size, height: size)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        let w = Double(image.pixelsWide), h = Double(image.pixelsHigh)
        for (x, y) in [(0.5, 0.15), (0.5, 0.85), (0.15, 0.5), (0.85, 0.5)] {
            let color = image.colorAt(x: Int(w * x), y: Int(h * y))!.usingColorSpace(.sRGB)!
            #expect(min(color.redComponent, color.greenComponent, color.blueComponent) > 0.6,
                    "at \(x), \(y)")
        }
    }
}

@MainActor
struct DialClockTests {
    func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "DialClockTests.\(UUID().uuidString)")!
    }

    @Test func theChosenClockStyleIsRemembered() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.minimizeClock(dial: true)
        #expect(DeckState(defaults: defaults).compact.contains(.clock))
        #expect(DeckState(defaults: defaults).clockDial)
        deck.setCompact(.clock, false)
        deck.minimizeClock(dial: false)
        #expect(!DeckState(defaults: defaults).clockDial)
    }

    @Test(arguments: [0.25, 0.4, 1.0, 3.0])
    func buttonsFitInsideTheDial(scale: Double) {
        let size = CompactLayout.size(for: .clock, round: true)
        #expect(size.width == size.height)
        let radius = CompactLayout.cornerRadius(for: .clock, round: true)
        #expect(radius == size.width / 2)
        let frames = CompactLayout.buttonFrames(for: .clock, scale: scale, round: true)
        #expect(frames.allSatisfy { hypot($0.midX - radius, $0.midY - radius) + $0.width / 2 <= radius })
        #expect(!frames[0].intersects(frames[1]))
    }

    @Test func theDialIsARoundWindowAndTheBarMatchesIt() {
        let clock = FloatingPanel(module: .clock, scale: 0.4, compact: false)
        let full = clock.frame
        clock.setCompact(true, round: true)
        #expect(clock.frame.width == clock.frame.height)
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.fitBar(under: clock)
        #expect(bar.frame.width == clock.frame.width)
        clock.setCompact(false)
        #expect(abs(clock.frame.width - full.width) < 1)
    }
}

@MainActor
struct BarActionTests {
    @Test func eachStateOffersItsOwnButtons() {
        #expect(TimerBarAction.actions(for: .idle) == [.start(5), .start(10), .start(15)])
        #expect(TimerBarAction.actions(for: .running) == [.cancel, .pause, .addMinute])
        #expect(TimerBarAction.actions(for: .paused) == [.cancel, .resume])
        #expect(TimerBarAction.actions(for: .finished) == [.dismiss, .restart])
    }

    @Test(arguments: [5, 10, 15])
    func eachStartButtonRunsItsOwnLength(minutes: Int) {
        let timer = quietTimer()
        #expect(TimerBarAction.start(minutes).title(for: timer) == "Start \(minutes) Min")
        TimerBarAction.start(minutes).perform(on: timer)
        #expect(timer.status == .running)
        #expect(timer.total == Double(minutes * 60))
        timer.cancel()
    }

    func quietTimer() -> TimerState {
        TimerState(ring: {})
    }

    @Test(arguments: [CGFloat(0.4), 1.0])
    func pointingAtTheBarShowsTimeAndButtonsWithoutMovingIt(scale: CGFloat) {
        let timer = quietTimer()
        timer.start(minutes: 5)
        let bar = FloatingPanel(module: .timer, scale: scale, compact: true)
        bar.follow(timer)
        bar.isMouseDown = { false }
        bar.setFrameOrigin(NSPoint(x: 600, y: 500))
        let before = bar.frame
        bar.hover.isHovering = true
        #expect(bar.frame.height > before.height)
        #expect(bar.frame.width > before.width)   // the time, on the left
        #expect(bar.frame.maxX == before.maxX)
        #expect(bar.frame.maxY == before.maxY)
        #expect(bar.restFrame == before)
        #expect(abs(bar.scale - scale) < 0.01)
        bar.hover.isHovering = false
        #expect(bar.frame == before)
        timer.cancel()
    }

    @Test func aBarDraggedOverWithTheButtonHeldDoesNotGrow() {
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.isMouseDown = { true }
        let before = bar.frame
        bar.hover.isHovering = true
        #expect(bar.frame == before)
    }

    @Test func theRoomFollowsTheTimerWhileThePointerStays() {
        let timer = quietTimer()
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.follow(timer)
        bar.isMouseDown = { false }
        bar.setFrameOrigin(NSPoint(x: 600, y: 500))
        let before = bar.frame
        bar.hover.isHovering = true
        let idle = bar.frame
        #expect(idle.width == before.width)   // nothing to count down
        timer.start(minutes: 5)
        #expect(bar.hover.actions?.status == .running)
        #expect(bar.frame.height == idle.height)   // three buttons either way
        #expect(bar.frame.width > idle.width)      // room for the time left
        timer.pause()
        #expect(bar.frame.height < idle.height)    // two buttons
        timer.cancel()
        #expect(bar.hover.actions?.status == .idle)
        #expect(bar.restFrame == before)
    }

    @Test(arguments: [CGFloat(0.25), 0.4, 1.0, 3.0], [CGFloat(120), 338])
    func theHoverLayoutStaysReadableAndDoesNotOverlap(scale: CGFloat, width: CGFloat) {
        for status in [TimerState.Status.idle, .running, .paused, .finished] {
            for (above, right) in [(false, false), (true, true)] {
                let layout = BarHoverLayout(status: status, scale: scale, barWidth: width,
                                            above: above, timeOnRight: right)
                #expect(layout.buttons.count == TimerBarAction.actions(for: status).count)
                #expect(layout.fontSize * scale >= min(11, 44 * scale))
                let parts = layout.parts
                let whole = CGRect(origin: .zero, size: layout.size)
                #expect(parts.allSatisfy { whole.contains($0) })
                for (i, part) in parts.enumerated() {
                    #expect(parts.dropFirst(i + 1).allSatisfy { !$0.intersects(part) })
                }
            }
        }
    }

    @Test(arguments: [Module.ip])
    func otherSmallWidgetsDoNotGrow(module: Module) {
        let panel = FloatingPanel(module: module, scale: 1, compact: true)
        let before = panel.frame
        panel.hover.isHovering = true
        #expect(panel.frame == before)
    }
}

struct SegmentBarTests {
    @Test func theBarHasAsManyPillsAsFit() {
        #expect(TimerBar.segmentCount(width: 338) == 26)
        #expect(TimerBar.segmentCount(width: 188) < 26)
        #expect(TimerBar.segmentCount(width: 120) >= 8)
    }

    @Test func aRunningTimerAlwaysHasAPillToBlink() {
        #expect(TimerBar.litCount(status: .running, fill: 0, count: 26) == 1)
        #expect(TimerBar.litCount(status: .running, fill: 0.5, count: 26) == 13)
        #expect(TimerBar.litCount(status: .paused, fill: 0.5, count: 26) == 13)
        #expect(TimerBar.litCount(status: .idle, fill: 0, count: 26) == 0)
        #expect(TimerBar.litCount(status: .finished, fill: 1, count: 26) == 26)
    }

    @Test func onlyTheNewestPillBlinksWhileRunningAndAllOfThemWhenDone() {
        let off = false
        #expect(TimerBar.isLit(3, of: 4, status: .running, blinkOn: off) == false)
        #expect(TimerBar.isLit(2, of: 4, status: .running, blinkOn: off))
        #expect(TimerBar.isLit(3, of: 4, status: .paused, blinkOn: off))
        #expect(TimerBar.isLit(0, of: 26, status: .finished, blinkOn: off) == false)
        #expect(TimerBar.isLit(4, of: 4, status: .running, blinkOn: true) == false)
    }
}

/// Germany's flag is black at the top, so white at the very rim there is the frame.
/// The frame is raised: lit from above, so its lower edge is greyer than its upper one.
@MainActor
struct FlagFrameTests {
    @Test(arguments: [96.0, 148.0])
    func theFlagHasANarrowRaisedFrame(size: Double) {
        setenv("DESKWIDGETS_DEMO_IP", "203.0.113.42,DE,Germany", 1)
        defer { unsetenv("DESKWIDGETS_DEMO_IP") }
        let ip = IPState()
        ip.start()
        let host = NSHostingView(rootView: IPFlagWell(size: size)
            .environmentObject(ip).environmentObject(AppSettings.shared))
        host.frame = NSRect(x: 0, y: 0, width: size, height: size)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        func brightness(_ points: Double) -> Double {
            let y = Int(Double(image.pixelsHigh) * points / size)
            let c = image.colorAt(x: image.pixelsWide / 2, y: y)!.usingColorSpace(.sRGB)!
            return min(c.redComponent, c.greenComponent, c.blueComponent)
        }
        #expect(brightness(1.5) > 0.8)   // the frame
        #expect(brightness(8) < 0.5)     // narrow: the flag starts just inside it
        let lower = brightness(size - 1.5)
        #expect(lower > 0.45 && lower < brightness(1.5) - 0.1)
    }
}

/// The small flag circle must stay clear of its window's edge, with nothing dark around the rim:
/// either shows up as a ragged outline on a light desktop.
@MainActor
struct FlagBadgeEdgeTests {
    @Test func nothingDarkOrClippedSurroundsTheSmallFlag() {
        setenv("DESKWIDGETS_DEMO_IP", "203.0.113.42,NL,Netherlands", 1)
        defer { unsetenv("DESKWIDGETS_DEMO_IP") }
        let ip = IPState()
        ip.start()
        let host = NSHostingView(rootView: CompactView(module: .ip)
            .environmentObject(ip).environmentObject(AppSettings.shared).environmentObject(HoverState()))
        host.frame = NSRect(x: 0, y: 0, width: 120, height: 120)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        let pixelsPerPoint = Double(image.pixelsWide) / 120
        // Walk round the circle, just outside the rim.
        for degrees in stride(from: 0.0, to: 360, by: 5) {
            for radius in [57.5, 59.5] {
                let x = (60 + radius * cos(degrees * .pi / 180)) * pixelsPerPoint
                let y = (60 + radius * sin(degrees * .pi / 180)) * pixelsPerPoint
                let color = image.colorAt(x: Int(x), y: Int(y))!.usingColorSpace(.sRGB)!
                let darkness = color.alphaComponent * (1 - color.brightnessComponent)
                #expect(darkness < 0.25, "at \(degrees)°, radius \(radius)")
            }
        }
    }

    @Test func theSmallFlagHasNoSystemShadow() {
        #expect(!FloatingPanel(module: .ip, scale: 1, compact: true).hasShadow)
        #expect(FloatingPanel(module: .clock, scale: 1, compact: true).hasShadow)
        let panel = FloatingPanel(module: .ip, scale: 1, compact: false)
        panel.setCompact(true)
        #expect(!panel.hasShadow)
        panel.setCompact(false)
        #expect(panel.hasShadow)
    }
}

/// Every widget keeps one size for its full form and another for its small one.
@MainActor
struct SizePerFormTests {
    private func width(_ module: Module, compact: Bool, round: Bool = false, scale: CGFloat) -> CGFloat {
        let size = compact ? CompactLayout.size(for: module, round: round) : WidgetLayout.size(for: module)
        return (size.width * scale).rounded()
    }

    @Test(arguments: Module.allCases)
    func resizingTheSmallFormLeavesTheFullOneAlone(module: Module) {
        let panel = FloatingPanel(module: module, scale: 0.5, compact: false)
        panel.setCompact(true)
        panel.setScale(1.5, animate: false)
        #expect(panel.frame.width == width(module, compact: true, scale: 1.5))
        panel.setCompact(false)
        #expect(panel.frame.width == width(module, compact: false, scale: 0.5))
        panel.setScale(1, animate: false)
        panel.setCompact(true)
        #expect(panel.frame.width == width(module, compact: true, scale: 1.5))   // it kept its own
    }

    /// Before the small form has ever been resized.
    @Test(arguments: Module.allCases)
    func resizingTheFullFormLeavesTheSmallOneAlone(module: Module) {
        let panel = FloatingPanel(module: module, scale: 0.5, compact: false)
        panel.setScale(1.5, animate: false)
        panel.setCompact(true)
        #expect(panel.frame.width == width(module, compact: true, scale: 0.5))
    }

    @Test(arguments: [Module.clock, .timer])
    func theTwoSmallFormsShareOneSize(module: Module) {
        let panel = FloatingPanel(module: module, scale: 0.5, compact: false)
        panel.setCompact(true, round: true)
        panel.setScale(1.5, animate: false)
        panel.setCompact(false)
        panel.setCompact(true)
        #expect(panel.frame.width == width(module, compact: true, scale: 1.5))
    }

    @Test(arguments: Module.allCases)
    func aSavedSmallSizeIsUsedAtLaunch(module: Module) {
        let panel = FloatingPanel(module: module, scale: 0.5, smallScale: 2, compact: true)
        #expect(panel.frame.width == width(module, compact: true, scale: 2))
        #expect(panel.sizeKey == "scale.\(module.rawValue).compact")
        panel.setCompact(false)
        #expect(panel.frame.width == width(module, compact: false, scale: 0.5))
        #expect(panel.sizeKey == "scale.\(module.rawValue)")
    }

    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "SizePerFormTests.\(UUID().uuidString)")!
    }

    /// Without this the small size would follow the full one again at the next launch.
    @Test(arguments: Module.allCases)
    func aSmallSizeNeverChosenIsFixedAtFirstLaunch(module: Module) {
        let defaults = freshDefaults()
        defaults.set(0.5, forKey: "scale.\(module.rawValue)")
        #expect(SavedSizes.load(module, from: defaults) == SavedSizes(full: 0.5, small: 0.5))
        defaults.set(1.5, forKey: "scale.\(module.rawValue)")
        #expect(SavedSizes.load(module, from: defaults) == SavedSizes(full: 1.5, small: 0.5))
    }

    @Test func savedSizesStayInRangeAndAnOldSharedOneIsStillRead() {
        let defaults = freshDefaults()
        defaults.set(0.4, forKey: "scale")
        #expect(SavedSizes.load(.clock, from: defaults) == SavedSizes(full: 0.4, small: 0.4))
        defaults.set(9.0, forKey: "scale.ip")
        defaults.set(0.01, forKey: "scale.ip.compact")
        #expect(SavedSizes.load(.ip, from: defaults) == SavedSizes(full: 3, small: 0.25))
    }
}

/// The idle bar draws once a minute, so whatever is drawn while the window resizes on hover stays.
@MainActor
struct IdleBarHoverTests {
    @Test(arguments: [0.4, 1.0])
    func theCornerButtonsShowOnlyWhileThePointerIsThere(scale: Double) {
        let defaults = UserDefaults(suiteName: "IdleBarHoverTests.\(UUID().uuidString)")!
        let timer = TimerState(ring: {})
        let deck = DeckState(defaults: defaults)
        deck.setCompact(.timer, true)
        let panel = FloatingPanel(module: .timer, scale: scale, compact: true)
        panel.follow(timer)
        panel.isMouseDown = { false }
        let host = NSHostingView(rootView: ScaledMeter(module: .timer)
            .environmentObject(AppSettings.shared).environmentObject(deck)
            .environmentObject(timer).environmentObject(IPState()).environmentObject(panel.hover))
        host.sizingOptions = []
        panel.install(content: host)
        panel.setFrameOrigin(NSPoint(x: 600, y: 500))
        panel.alphaValue = 0.01   // on screen, so it draws as it does for real
        panel.orderFrontRegardless()
        defer { panel.close() }

        /// How red the middle of the close button is.
        func closeButtonShows() -> Bool {
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: image)
            let layout = panel.hover.actions
            let frame = CompactLayout.buttonFrames(for: .timer, scale: scale)[1]
            let width = layout?.size.width ?? CompactLayout.size(for: .timer).width
            let perPoint = Double(image.pixelsWide) / width
            // Off centre, to miss the white cross.
            let x = (layout?.bar.minX ?? 0) + frame.midX - frame.width * 0.3
            let y = (layout?.bar.minY ?? 0) + frame.midY
            let color = image.colorAt(x: Int(x * perPoint), y: Int(y * perPoint))!.usingColorSpace(.sRGB)!
            return color.redComponent > 0.6 && color.greenComponent < 0.45
        }

        #expect(!closeButtonShows(), "before the pointer arrives")
        panel.hover.isHovering = true
        #expect(closeButtonShows(), "with the pointer over it")
        panel.hover.isHovering = false
        #expect(!closeButtonShows(), "after the pointer leaves")
        panel.hover.isHovering = true
        #expect(closeButtonShows(), "coming back")
    }
}

struct TimerButtonTextTests {
    @Test(arguments: [0.4, 0.5, 1.0, 2.0])
    func theFullTimersButtonTextStaysReadable(scale: Double) {
        let size = TimerControlsLayout.fontSize(scale: scale)
        #expect(size * scale >= 9)
        #expect(size >= 14)                                          // as before at full size
        #expect(size * 1.25 <= TimerControlsLayout.buttonHeight)     // and it fits the button
    }
}

@MainActor
struct IPRefreshTests {
    @Test func refreshingDoesNothingWhileTheWidgetIsClosed() {
        let ip = IPState()
        ip.refreshByUser()
        #expect(!ip.isRefreshing)
        #expect(ip.lookup == .loading)
    }

    /// The demo address is for screenshots: a refresh must never replace it with the real one.
    @Test func refreshingTheDemoKeepsItsMadeUpAddress() {
        setenv("DESKWIDGETS_DEMO_IP", "203.0.113.42,JP,Japan", 1)
        defer { unsetenv("DESKWIDGETS_DEMO_IP") }
        let ip = IPState()
        ip.start()
        ip.refreshByUser()
        #expect(!ip.isRefreshing)
        #expect(ip.lookup == .ok(ip: "203.0.113.42", code: "JP", country: "Japan"))
        ip.stop()
    }

    @Test(arguments: [0.25, 0.4, 1.0, 3.0])
    func theRefreshButtonFitsInTheCircleBesideTheOthers(scale: Double) {
        let refresh = CompactLayout.refreshButtonFrame(scale: scale)
        let radius = CompactLayout.cornerRadius(for: .ip)
        #expect(hypot(refresh.midX - radius, refresh.midY - radius) + refresh.width / 2 <= radius)
        for other in CompactLayout.buttonFrames(for: .ip, scale: scale) {
            #expect(!other.intersects(refresh))
        }
    }
}

/// The minimized analog dial wears the same raised rim as the flag, and stands on its own like it.
@MainActor
struct DialFrameTests {
    private func render() -> NSBitmapImageRep {
        let window = HoverState()
        window.round = true
        let host = NSHostingView(rootView: CompactView(module: .clock)
            .environmentObject(AppSettings.shared).environmentObject(window))
        host.frame = NSRect(x: 0, y: 0, width: 120, height: 120)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }

    private func color(_ image: NSBitmapImageRep, _ x: Double, _ y: Double) -> NSColor {
        let pixelsPerPoint = Double(image.pixelsWide) / 120
        return image.colorAt(x: Int(x * pixelsPerPoint), y: Int(y * pixelsPerPoint))!.usingColorSpace(.sRGB)!
    }

    @Test func theDialHasARaisedFrame() {
        let image = render()
        let top = color(image, 60, 5.5).brightnessComponent
        let lower = color(image, 60, 114.5).brightnessComponent
        #expect(top > 0.8)
        #expect(lower > 0.45 && lower < top - 0.1)
    }

    @Test func nothingDarkOrClippedSurroundsTheDial() {
        let image = render()
        for degrees in stride(from: 0.0, to: 360, by: 5) {
            for radius in [57.5, 59.5] {
                let c = color(image, 60 + radius * cos(degrees * .pi / 180),
                              60 + radius * sin(degrees * .pi / 180))
                let darkness = c.alphaComponent * (1 - c.brightnessComponent)
                #expect(darkness < 0.25, "at \(degrees)°, radius \(radius)")
            }
        }
    }

    /// The face must end inside the rim, or it shows as a dark fringe along the rim's white half.
    @Test func theFaceDoesNotShowPastTheRim() {
        let image = render()
        for degrees in stride(from: 200.0, through: 340, by: 2) {
            let c = color(image, 60 + 55.75 * cos(degrees * .pi / 180), 60 + 55.75 * sin(degrees * .pi / 180))
            let darkness = c.alphaComponent * (1 - c.brightnessComponent)
            #expect(darkness < 0.2, "at \(degrees)°")
        }
    }

    @Test func theDialHasNoSystemShadow() {
        #expect(!FloatingPanel(module: .clock, scale: 1, compact: true, round: true).hasShadow)
        let panel = FloatingPanel(module: .clock, scale: 1, compact: false)
        panel.setCompact(true, round: true)
        #expect(!panel.hasShadow)
        panel.setCompact(false)
        #expect(panel.hasShadow)
    }
}

/// The flag circle and the analog dial are the same circle, so they match at the same size setting.
@MainActor
struct MatchingCircleTests {
    @Test(arguments: [0.4, 1.0, 2.0])
    func theSmallFlagIsAsBigAsTheDial(scale: Double) {
        let flag = FloatingPanel(module: .ip, scale: scale, compact: true)
        let dial = FloatingPanel(module: .clock, scale: scale, compact: true, round: true)
        #expect(flag.frame.size == dial.frame.size)
        #expect(CompactLayout.cornerRadius(for: .ip) == CompactLayout.cornerRadius(for: .clock, round: true))
    }
}

/// The Timer's second small form: a circle like the dial, with the ring and the time left inside.
@MainActor
struct RoundTimerTests {
    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "RoundTimerTests.\(UUID().uuidString)")!
    }

    @Test func theChosenFormIsRememberedAndOnlyTheBarDocks() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.minimizeTimer(round: true)
        #expect(DeckState(defaults: defaults).compact.contains(.timer))
        #expect(DeckState(defaults: defaults).timerRound)
        #expect(!deck.barIsDocked)
        deck.setCompact(.timer, false)
        deck.minimizeTimer(round: false)
        #expect(!DeckState(defaults: defaults).timerRound)
        #expect(deck.barIsDocked)
    }

    @Test(arguments: [0.4, 1.0])
    func itIsTheSameCircleAsTheDial(scale: Double) {
        let timer = FloatingPanel(module: .timer, scale: scale, compact: true, round: true)
        let dial = FloatingPanel(module: .clock, scale: scale, compact: true, round: true)
        #expect(timer.frame.size == dial.frame.size)
        #expect(!timer.hasShadow)
        #expect(CompactLayout.cornerRadius(for: .timer, round: true) == 60)
        #expect(CompactLayout.buttonFrames(for: .timer, scale: scale, round: true)
                == CompactLayout.buttonFrames(for: .clock, scale: scale, round: true))
    }

    @Test(arguments: [TimerState.Status.idle, .running, .paused, .finished])
    func theTextButtonsStackUnderTheCircle(status: TimerState.Status) {
        let layout = BarHoverLayout(status: status, scale: 0.4, barWidth: 120, above: false,
                                    timeOnRight: false, round: true)
        #expect(layout.bar.size == CGSize(width: 120, height: 120))
        #expect(layout.time == nil)   // the time is already in the circle
        #expect(layout.buttons.count == TimerBarAction.actions(for: status).count)
        #expect(layout.buttons.allSatisfy { $0.minY >= layout.bar.maxY && $0.midX == layout.bar.midX })
        #expect(layout.buttons[0].width >= layout.fontSize * 6)   // room for "Start 5 Min"
        let whole = CGRect(origin: .zero, size: layout.size)
        #expect(layout.parts.allSatisfy { whole.contains($0) })
    }

    @Test func atAScreenEdgeTheButtonsOpenInwards() {
        func layout(left: Bool, right: Bool) -> BarHoverLayout {
            BarHoverLayout(status: .running, scale: 0.4, barWidth: 120, above: false,
                           timeOnRight: left, round: true, atRightEdge: right)
        }
        #expect(layout(left: true, right: false).bar.minX == 0)
        #expect(layout(left: false, right: true).bar.maxX == layout(left: false, right: true).size.width)
    }

    @Test func hoveringGrowsTheWindowAndTheCircleStaysPut() {
        let timer = TimerState(ring: {})
        let panel = FloatingPanel(module: .timer, scale: 0.5, compact: true, round: true)
        panel.follow(timer)
        panel.isMouseDown = { false }
        panel.setFrameOrigin(NSPoint(x: 600, y: 500))
        let rest = panel.frame
        panel.hover.isHovering = true
        #expect(panel.frame.height > rest.height)
        #expect(panel.restFrame == rest)
        panel.hover.isHovering = false
        #expect(panel.frame == rest)
    }

    private func render(_ timer: TimerState) -> NSBitmapImageRep {
        let window = HoverState()
        window.round = true
        let host = NSHostingView(rootView: CompactView(module: .timer)
            .environmentObject(timer).environmentObject(AppSettings.shared).environmentObject(window))
        host.frame = NSRect(x: 0, y: 0, width: 120, height: 120)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }

    @Test func itHasTheRimAndLightsTheRingOnceStarted() {
        let timer = TimerState(ring: {})
        func bluePixels(_ image: NSBitmapImageRep) -> Int {
            var count = 0
            for x in 0..<image.pixelsWide {
                for y in 0..<image.pixelsHigh {
                    let c = image.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                    if c.blueComponent > 0.8 && c.redComponent < 0.55 { count += 1 }
                }
            }
            return count
        }
        let idle = render(timer)
        let rim = idle.colorAt(x: idle.pixelsWide / 2, y: Int(5.5 * Double(idle.pixelsHigh) / 120))!
        #expect(rim.usingColorSpace(.sRGB)!.brightnessComponent > 0.8)
        timer.start(minutes: 5)
        #expect(bluePixels(render(timer)) > bluePixels(idle) + 100)
        timer.cancel()
    }
}

/// The ring of the round Timer drains towards its bottom left, so the buttons there must sit low.
@MainActor
struct RoundTimerButtonTests {
    @Test(arguments: ["timer", "capsule"])
    func theMinimizeSymbolsExist(name: String) {
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }

    @Test func theCornerButtonsLeaveTheLastPillInSight() {
        // The last pill: 135° from the top, at the middle of the ring, as drawn in the 120 circle.
        let radius = 53.5 * (112.0 - 3) / 148
        let pill = CGPoint(x: 60 - radius * sin(.pi / 4), y: 60 + radius * cos(.pi / 4))
        let expand = CompactLayout.buttonFrames(for: .timer, scale: 0.4, round: true)[0]
        #expect(hypot(expand.midX - pill.x, expand.midY - pill.y) > expand.width / 2)
    }
}

@MainActor
struct RevealTests {
    @Test func itemsStartOneAfterAnotherAndLeaveTogether() {
        #expect(RevealTiming.delay(order: 0, showing: true) == 0)
        #expect(RevealTiming.delay(order: 1, showing: true) < RevealTiming.delay(order: 2, showing: true))
        #expect(RevealTiming.delay(order: 3, showing: true) < 0.2)   // still feels immediate
        #expect(RevealTiming.delay(order: 2, showing: false) == 0)
    }
}

/// Pointing at the small Clock opens a panel with today's date.
@MainActor
struct ClockDateTests {
    @Test(arguments: [CGFloat(0.25), 0.4, 1.0, 3.0], [false, true])
    func theWingIsBesideTheClockAndStaysInTheWindow(scale: CGFloat, round: Bool) {
        for onRight in [false, true] { check(scale: scale, round: round, onRight: onRight) }
    }

    private func check(scale: CGFloat, round: Bool, onRight: Bool) {
        let clock = CompactLayout.size(for: .clock, round: round)
        let layout = BarHoverLayout(wingFor: clock, label: "Wednesday\n14 September", scale: scale,
                                    onRight: onRight, round: round, fillHeight: true)
        let wing = layout.time!
        #expect(layout.buttons.isEmpty)
        #expect(layout.bar.size == clock)
        #expect(layout.size.height == clock.height)
        // As tall as the ring (a circle's own margin left out), or as the pill.
        #expect(wing.height == clock.height - (round ? 2 * CompactLayout.badgeMargin : 0))
        #expect(layout.wingLines == 2)
        #expect(layout.fontSize * 2 <= wing.height)
        #expect(wing.width - layout.wingTuck >= layout.fontSize * 6)   // room for "14 September"
        #expect(onRight ? wing.maxX == layout.size.width : wing.minX == 0)
        let whole = CGRect(origin: .zero, size: layout.size)
        #expect(layout.parts.allSatisfy { whole.contains($0) })
    }

    private func clockPanel(round: Bool) -> FloatingPanel {
        let panel = FloatingPanel(module: .clock, scale: 0.5, compact: true, round: round)
        panel.isMouseDown = { false }
        panel.setFrameOrigin(NSPoint(x: 600, y: 500))
        return panel
    }

    @Test(arguments: [false, true])
    func hoveringSlidesTheDateOutToTheLeftAndTheClockStaysPut(round: Bool) {
        let clock = clockPanel(round: round)
        let rest = clock.frame
        clock.hover.isHovering = true
        #expect(clock.hover.actions?.time != nil)
        #expect(clock.frame.width > rest.width)
        #expect(clock.frame.height == rest.height)
        #expect(clock.frame.maxX == rest.maxX)   // grew to the left
        #expect(clock.restFrame == rest)
        clock.hover.isHovering = false
        #expect(clock.frame == rest)
    }

    @Test func theFullClockDoesNotGrow() {
        let clock = FloatingPanel(module: .clock, scale: 0.5, compact: false)
        clock.isMouseDown = { false }
        let rest = clock.frame
        clock.hover.isHovering = true
        #expect(clock.frame == rest)
    }

    @Test func aDockedBarStaysPutWhileTheDateSlidesOut() {
        let clock = clockPanel(round: false)
        let rest = clock.frame
        let bar = FloatingPanel(module: .timer, scale: 1, compact: true)
        bar.fitBar(under: clock)
        bar.setFrameOrigin(NSPoint(x: rest.minX, y: rest.minY - bar.frame.height - 4))
        let docked = bar.frame
        clock.addChildWindow(bar, ordered: .above)
        defer { clock.removeChildWindow(bar) }
        clock.hover.isHovering = true
        #expect(bar.frame == docked)
        bar.fitBar(under: clock)
        #expect(bar.frame.size == docked.size)   // the wing does not widen the bar
        clock.hover.isHovering = false
        #expect(bar.frame == docked)
        #expect(clock.frame == rest)
    }
}
