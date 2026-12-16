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
    }

    @Test func closedModulesAreListedInFixedOrder() {
        let deck = DeckState(defaults: freshDefaults())
        deck.setEnabled(.ip, false)
        deck.setEnabled(.clock, false)
        #expect(deck.closedModules == [.clock, .ip])
    }

    @Test func closingOneOfSeveralWidgetsDoesNotQuit() {
        let deck = DeckState(defaults: freshDefaults())
        var quit = false
        deck.close(.clock) { quit = true }
        #expect(!quit)
        #expect(deck.modules == [.timer, .ip, .pomodoro])
    }

    @Test func closingTheLastWidgetQuitsAndItReturnsNextLaunch() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.setEnabled(.clock, false)
        deck.setEnabled(.ip, false)
        deck.setEnabled(.pomodoro, false)
        var quit = false
        deck.close(.timer) { quit = true }
        #expect(quit)
        #expect(DeckState(defaults: defaults).modules == [.timer])
    }

    @Test func openAndClosedWidgetsAreRemembered() {
        let defaults = freshDefaults()
        let deck = DeckState(defaults: defaults)
        deck.setEnabled(.clock, false)
        deck.setEnabled(.ip, false)
        deck.setEnabled(.ip, true)
        #expect(DeckState(defaults: defaults).modules == [.timer, .ip, .pomodoro])
    }

    @Test(arguments: [false, true])
    func closingTheTimerStopsIt(paused: Bool) {
        let timer = TimerState()
        let ip = IPState()
        timer.start(minutes: 5)
        if paused { timer.pause() }
        syncActivity(enabled: [.clock], timer: timer, ip: ip, pomodoro: PomodoroState(defaults: freshDefaults()))
        #expect(timer.status == .idle)
        #expect(timer.remaining() == 0)
    }

    @Test func anOpenTimerKeepsRunningWhenAnotherWidgetCloses() {
        let timer = TimerState()
        let ip = IPState()
        timer.start(minutes: 5)
        syncActivity(enabled: [.timer], timer: timer, ip: ip, pomodoro: PomodoroState(defaults: freshDefaults()))
        #expect(timer.status == .running)
        timer.cancel()
    }

    @Test func ipLookupsRunOnlyWhileTheIPWidgetIsOpen() {
        let timer = TimerState()
        let ip = IPState()
        #expect(!ip.isRunning)
        syncActivity(enabled: [.ip], timer: timer, ip: ip, pomodoro: PomodoroState(defaults: freshDefaults()))
        #expect(ip.isRunning)
        syncActivity(enabled: [.clock], timer: timer, ip: ip, pomodoro: PomodoroState(defaults: freshDefaults()))
        #expect(!ip.isRunning)
        #expect(ip.lookup == .loading)
        // Reopening starts it again.
        syncActivity(enabled: [.ip], timer: timer, ip: ip, pomodoro: PomodoroState(defaults: freshDefaults()))
        #expect(ip.isRunning)
        ip.stop()
    }
}
