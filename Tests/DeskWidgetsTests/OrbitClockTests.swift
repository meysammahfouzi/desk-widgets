import AppKit
import SwiftUI
import Testing
@testable import DeskWidgets

private func time(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16,
                                               hour: hour, minute: minute, second: second))!
}

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "OrbitClockTests.\(UUID().uuidString)")!
}

@MainActor
private func render<V: View>(_ view: V, side: CGFloat) -> NSBitmapImageRep {
    let host = NSHostingView(rootView: view)
    host.frame = NSRect(x: 0, y: 0, width: side, height: side)
    host.layoutSubtreeIfNeeded()
    let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: image)
    return image
}

/// The color `radius` points from the middle, `turn` of a full turn clockwise from 12.
private func color(_ image: NSBitmapImageRep, side: Double, radius: Double, turn: Double) -> NSColor {
    let perPoint = Double(image.pixelsWide) / side
    let x = side / 2 + radius * sin(turn * 2 * .pi)
    let y = side / 2 - radius * cos(turn * 2 * .pi)
    return image.colorAt(x: Int(x * perPoint), y: Int(y * perPoint))!.usingColorSpace(.sRGB)!
}

private func isBlue(_ c: NSColor) -> Bool { c.blueComponent > 0.8 && c.redComponent < 0.6 }

struct OrbitMathTests {
    @Test(arguments: [(0, "12"), (1, "1"), (5, "5"), (11, "11"), (12, "12"), (13, "1"), (23, "11")])
    func theHourIsAlwaysOnATwelveHourClock(hour: Int, label: String) {
        #expect(OrbitMath.hourLabel(time(hour, 30)) == label)
    }

    @Test func theTraceCoversTheMinutesAndSecondsGoneBy() {
        #expect(OrbitMath.fraction(time(5, 0)) == 0)
        #expect(OrbitMath.fraction(time(5, 40)) == 40.0 / 60)
        #expect(OrbitMath.fraction(time(5, 40, 30)) == 0.675)
    }

    @Test func aDemoTimeFreezesTheClock() {
        let now = time(9, 12, 33)
        #expect(DemoClock.date(now, demo: "05:40") == time(5, 40))
        #expect(DemoClock.date(now, demo: nil) == now)
        #expect(DemoClock.date(now, demo: "soon") == now)
        #expect(DemoClock.date(now, demo: "25:00") == now)
    }
}

@MainActor
struct ClockStyleTests {
    @Test func theClockStartsAnalogAndRemembersTheChoice() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        #expect(settings.clockStyle == .analog)
        settings.clockStyle = .orbit
        #expect(AppSettings(defaults: defaults).clockStyle == .orbit)
    }

    @Test func thePickerClosesWhenThePointerLeaves() {
        let window = HoverState()
        window.isHovering = true
        window.pickingFace = true
        window.isHovering = false
        #expect(!window.pickingFace)
    }

    @Test func theFaceButtonExistsAndLeavesTheDialClear() {
        #expect(NSImage(systemSymbolName: HoverControlLayout.faceSymbol, accessibilityDescription: nil) != nil)
        // "+", face, the two small forms and close, at their biggest.
        let size = HoverControlLayout.diameter(scale: 0.25)
        let row = 5 * size + 4 * HoverControlLayout.spacing + HoverControlLayout.trailingInset
        #expect(row <= WidgetLayout.widget.width - 14 - 148)
    }
}

/// The corner buttons grow on a small widget, down into the room the picker uses.
@MainActor
struct FacePickerLayoutTests {
    @Test(arguments: [0.25, 0.4, 0.5, 1.0, 3.0])
    func theFacesStayBelowTheCornerButtons(scale: Double) {
        let side = ClockFacePicker.side(scale: scale)
        let ringTop = WidgetLayout.widget.height - 14 - side - ClockFacePicker.ringReach
        #expect(ringTop >= HoverControlLayout.topInset + HoverControlLayout.diameter(scale: scale))
        #expect(side >= 120)
    }
}

@MainActor
struct OrbitRenderTests {
    private let radius = 78 * 148.0 / 200

    private func face(_ date: Date) -> NSBitmapImageRep {
        render(OrbitClock(date: date), side: 148)
    }

    @Test func theTraceRunsFromTwelveToTheMinute() {
        let image = face(time(5, 40))
        for turn in [0.01, 0.25, 0.5, 0.64] {
            #expect(isBlue(color(image, side: 148, radius: radius, turn: turn)), "at \(turn)")
        }
        for turn in [0.72, 0.8, 0.95] {
            #expect(!isBlue(color(image, side: 148, radius: radius, turn: turn)), "at \(turn)")
        }
    }

    @Test func nothingIsTracedOnTheHour() {
        let image = face(time(5, 0))
        for turn in [0.0, 0.01, 0.5, 0.99] {
            #expect(!isBlue(color(image, side: 148, radius: radius, turn: turn)), "at \(turn)")
        }
    }

    @Test func thereIsNoSilverBezelAtFullSize() {
        let image = face(time(5, 40))
        #expect(color(image, side: 148, radius: 71, turn: 0.5).brightnessComponent < 0.35)
    }

    @Test func theSmallDialWearsTheChosenFaceInTheRaisedRim() {
        let settings = AppSettings(defaults: freshDefaults())
        settings.clockStyle = .orbit
        let window = HoverState()
        window.round = true
        let image = render(CompactView(module: .clock)
            .environmentObject(settings).environmentObject(window), side: 120)
        #expect(color(image, side: 120, radius: 54.5, turn: 0).brightnessComponent > 0.8)   // the rim
        // The trace is there whatever the time, except in the first moments of an hour.
        let traced = (1...20).contains { step in
            isBlue(color(image, side: 120, radius: 78 * 109.0 / 200, turn: Double(step) / 400))
        }
        #expect(traced || Calendar.current.component(.minute, from: Date()) < 3)
    }
}
