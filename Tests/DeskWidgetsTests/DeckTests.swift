import Foundation
import Testing
@testable import DeskWidgets

@MainActor
struct DeckTests {
    /// Settings that start empty and never touch the app's real ones.
    func freshDefaults() -> UserDefaults {
        let name = "DeckTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func nothingIsClosedOnFirstLaunch() {
        let deck = DeckState(defaults: freshDefaults())
        #expect(deck.closedModules.isEmpty)
        #expect(deck.canClose)
    }

    @Test func closedModulesAreListedInFixedOrder() {
        let deck = DeckState(defaults: freshDefaults())
        deck.setEnabled(.ip, false)
        deck.setEnabled(.clock, false)
        #expect(deck.closedModules == [.clock, .ip])
    }

    @Test func theLastWidgetCannotBeClosed() {
        let deck = DeckState(defaults: freshDefaults())
        deck.setEnabled(.clock, false)
        deck.setEnabled(.ip, false)
        #expect(!deck.canClose)
        deck.setEnabled(.timer, false)
        #expect(deck.modules == [.timer])
    }

    @Test func openAndClosedWidgetsAreRemembered() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.setEnabled(.clock, false)
        deck.setEnabled(.ip, false)
        deck.setEnabled(.ip, true)
        #expect(DeckState(defaults: defaults).modules == [.timer, .ip])
    }

    @Test(arguments: [false, true])
    func closingTheTimerStopsIt(paused: Bool) {
        let timer = TimerState()
        let ip = IPState()
        timer.start(minutes: 5)
        if paused { timer.pause() }
        syncActivity(enabled: [.clock], timer: timer, ip: ip)
        #expect(timer.status == .idle)
        #expect(timer.remaining() == 0)
    }

    @Test func anOpenTimerKeepsRunningWhenAnotherWidgetCloses() {
        let timer = TimerState()
        let ip = IPState()
        timer.start(minutes: 5)
        syncActivity(enabled: [.timer], timer: timer, ip: ip)
        #expect(timer.status == .running)
        timer.cancel()
    }

    @Test func ipLookupsRunOnlyWhileTheIPWidgetIsOpen() {
        let timer = TimerState()
        let ip = IPState()
        #expect(!ip.isRunning)
        syncActivity(enabled: [.ip], timer: timer, ip: ip)
        #expect(ip.isRunning)
        syncActivity(enabled: [.clock], timer: timer, ip: ip)
        #expect(!ip.isRunning)
        #expect(ip.lookup == .loading)
        // Reopening starts it again.
        syncActivity(enabled: [.ip], timer: timer, ip: ip)
        #expect(ip.isRunning)
        ip.stop()
    }
}
