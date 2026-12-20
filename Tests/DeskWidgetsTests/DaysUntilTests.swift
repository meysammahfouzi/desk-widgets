import Foundation
import Testing
@testable import DeskWidgets

@MainActor
struct DaysUntilTests {
    /// A fixed calendar, so the tests do not depend on the machine's time zone.
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func freshDefaults() -> UserDefaults {
        let name = "DaysUntilTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func countsWholeCalendarDays() {
        #expect(DaysUntil.days(from: date(2026, 12, 20, 23), to: date(2026, 12, 20, 1), calendar: cal) == 0)
        #expect(DaysUntil.days(from: date(2026, 12, 20, 23), to: date(2026, 12, 21, 1), calendar: cal) == 1)
        #expect(DaysUntil.days(from: date(2026, 12, 20), to: date(2026, 12, 19), calendar: cal) == -1)
        #expect(DaysUntil.days(from: date(2026, 12, 31), to: date(2027, 1, 1), calendar: cal) == 1)
        #expect(DaysUntil.days(from: date(2026, 12, 20), to: date(2027, 12, 20), calendar: cal) == 365)
    }

    @Test func aClockChangeDoesNotShiftTheCount() {
        // Amsterdam moves its clocks on 2027-03-28: that day has 23 hours.
        #expect(DaysUntil.days(from: date(2027, 3, 27, 23), to: date(2027, 3, 29, 0), calendar: cal) == 2)
        #expect(DaysUntil.days(from: date(2027, 3, 28, 0), to: date(2027, 3, 29, 0), calendar: cal) == 1)
    }

    @Test func showsTheNearestUpcomingDateThenTheLatestPastOne() {
        let now = date(2026, 12, 20)
        let past = CountdownDate(label: "past", date: date(2026, 12, 1))
        let today = CountdownDate(label: "today", date: date(2026, 12, 20, 8))
        let soon = CountdownDate(label: "soon", date: date(2026, 12, 25))
        let later = CountdownDate(label: "later", date: date(2027, 2, 1))
        #expect(DaysUntil.shown([later, soon, past], now: now, calendar: cal) == soon)
        #expect(DaysUntil.shown([later, today, soon], now: now, calendar: cal) == today)
        #expect(DaysUntil.shown([past, CountdownDate(label: "older", date: date(2026, 6, 1))], now: now, calendar: cal) == past)
        #expect(DaysUntil.shown([], now: now, calendar: cal) == nil)
    }

    @Test func wordsForTheDayItselfAndAfterIt() {
        #expect(DaysUntil.headline(days: 0) == "Today")
        #expect(DaysUntil.headline(days: 12) == "12")
        #expect(DaysUntil.headline(days: -3) == "3")
        #expect(DaysUntil.caption(days: 5) == "days to go")
        #expect(DaysUntil.caption(days: 1) == "day to go")
        #expect(DaysUntil.caption(days: -1) == "day ago")
        #expect(DaysUntil.caption(days: -9) == "days ago")
        #expect(DaysUntil.unit(days: 0) == "now")
    }

    @Test func datesAreRememberedAndKeptInOrder() {
        let defaults = freshDefaults()
        let state = DaysUntilState(defaults: defaults)
        #expect(state.items.isEmpty)
        state.add(label: "Later", date: date(2027, 5, 1))
        state.add(label: "Sooner", date: date(2027, 1, 1))
        let again = DaysUntilState(defaults: defaults)
        #expect(again.items.map(\.label) == ["Sooner", "Later"])
        var edited = again.items[0]
        edited.label = "Renamed"
        again.update(edited)
        #expect(DaysUntilState(defaults: defaults).items.map(\.label) == ["Renamed", "Later"])
        again.remove(again.items[1])
        #expect(DaysUntilState(defaults: defaults).items.count == 1)
    }

    @Test func aSavedModuleListWithoutItStaysWithoutIt() {
        let defaults = freshDefaults()
        defaults.set(["clock", "timer", "ip"], forKey: "modules")
        let deck = DeckState(defaults: defaults)
        #expect(!deck.enabled.contains(.daysUntil))
        #expect(deck.closedModules == [.daysUntil])
    }

    @Test(arguments: [true, false], [0.25, 1.0, 3.0])
    func theWingSitsBesideTheBadgeAndStaysInsideTheWindow(onRight: Bool, scale: Double) {
        let badge = CompactLayout.size(for: .daysUntil)
        let layout = BarHoverLayout(wingFor: badge, label: "Trip to Rome", scale: scale, onRight: onRight)
        let wing = layout.time!
        #expect(layout.bar.size == badge)
        #expect(CGRect(origin: .zero, size: layout.size).contains(layout.bar))
        #expect(CGRect(origin: .zero, size: layout.size).contains(wing))
        // The wing runs in behind the badge, past where it is cut off (the middle) by the curve of its own end,
        // so only its straight edges reach the ring.
        let cut = onRight ? layout.bar.maxX - layout.wingCut : layout.bar.minX + layout.wingCut
        #expect(cut == layout.bar.midX)
        #expect(onRight ? wing.minX <= cut - wing.height / 2 : wing.maxX >= cut + wing.height / 2)
        #expect(onRight ? wing.maxX == layout.size.width : wing.minX == 0)
        #expect(layout.bar.minY == 0 && layout.size.height == badge.height)
    }

    @Test func aLongerNameGetsAWiderWing() {
        let badge = CompactLayout.size(for: .daysUntil)
        let short = BarHoverLayout(wingFor: badge, label: "Trip", scale: 1, onRight: true).time!.width
        let long = BarHoverLayout(wingFor: badge, label: "Wedding anniversary", scale: 1, onRight: true).time!.width
        #expect(long > short)
    }

    @Test func theWindowGrowsBesideTheBadgeOnHoverAndShrinksBack() {
        let state = DaysUntilState.shared
        state.add(label: "Trip to Rome", date: Date().addingTimeInterval(5 * 86400))
        defer { state.items.forEach { state.remove($0) } }
        let panel = FloatingPanel(module: .daysUntil, scale: 1, compact: true)
        let rest = panel.frame
        panel.hover.isHovering = true
        #expect(panel.hover.actions != nil)
        #expect(panel.frame.width > rest.width)
        #expect(panel.frame.height == rest.height)
        panel.hover.isHovering = false
        #expect(panel.hover.actions == nil)
        #expect(panel.frame.width == rest.width)
    }

    @Test func theWingOfTheFullWidgetShowsTheNextDate() {
        let now = date(2026, 12, 20)
        let a = CountdownDate(label: "Trip", date: date(2026, 12, 25))
        let b = CountdownDate(label: "Wedding", date: date(2027, 1, 3))
        let c = CountdownDate(label: "", date: date(2027, 2, 1))
        let past = CountdownDate(label: "Old", date: date(2026, 12, 1))
        #expect(DaysUntil.wingText([a], now: now, compact: false, calendar: cal) == nil)
        #expect(DaysUntil.wingText([past, a], now: now, compact: false, calendar: cal) == nil)
        #expect(DaysUntil.wingText([b, a], now: now, compact: false, calendar: cal) == "Wedding · 14 days")
        #expect(DaysUntil.wingText([a, c], now: now, compact: false, calendar: cal) == "43 days")
        #expect(DaysUntil.wingText([a, b], now: now, compact: true, calendar: cal) == "Trip")
        #expect(DaysUntil.wingText([CountdownDate(label: "", date: date(2026, 12, 25))], now: now, compact: true, calendar: cal) == nil)
    }

    @Test func theFullWidgetGrowsToTheLeftOnHoverOnlyWithSeveralDates() {
        let state = DaysUntilState.shared
        defer { state.items.forEach { state.remove($0) } }
        state.add(label: "Trip", date: Date().addingTimeInterval(5 * 86400))
        let panel = FloatingPanel(module: .daysUntil, scale: 1, compact: false)
        let rest = panel.frame
        panel.hover.isHovering = true
        #expect(panel.hover.actions == nil)
        #expect(panel.frame == rest)
        panel.hover.isHovering = false
        state.add(label: "Wedding", date: Date().addingTimeInterval(40 * 86400))
        panel.hover.isHovering = true
        #expect(panel.hover.actions != nil)
        #expect(panel.frame.width > rest.width)
        #expect(panel.frame.height == rest.height)
        #expect(panel.frame.maxX == rest.maxX || panel.frame.minX == rest.minX)
        panel.hover.isHovering = false
        #expect(panel.frame.width == rest.width)
    }
}
