import Foundation
import SwiftUI
import Testing
@testable import DeskWidgets

@MainActor
struct PomodoroTests {
    final class Heard {
        var chimes = 0
        var alarms = 0
        var notices: [String] = []
        var date = Date(timeIntervalSince1970: 1_800_000_000)
    }

    func freshDefaults() -> UserDefaults {
        let name = "PomodoroTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func pomodoro(_ heard: Heard = Heard(), defaults: UserDefaults? = nil) -> PomodoroState {
        PomodoroState(defaults: defaults ?? freshDefaults(),
                      timer: TimerState(ringEvery: 0.02, ringFor: 0.1) { heard.alarms += 1 },
                      now: { heard.date },
                      chime: { heard.chimes += 1 },
                      notify: { title, _ in heard.notices.append(title) })
    }

    @Test func theDefaultsAreTheClassicCycle() {
        let state = pomodoro()
        #expect([state.focusMinutes, state.shortBreakMinutes, state.longBreakMinutes, state.rounds] == [25, 5, 15, 4] as [Int])
        #expect(state.timer.status == .idle)
        #expect(state.phase == .focus)
        #expect(state.round == 1)
        #expect(state.shownRemaining() == 25 * 60)
    }

    @Test func everyFourthFocusIsFollowedByALongBreak() {
        let state = pomodoro()
        state.start()
        var seen: [String] = []
        for _ in 0..<10 {
            seen.append("\(state.phase.label) \(state.shownRound) \(Int(state.timer.total / 60))")
            state.timer.finish()
            #expect(state.timer.status == .running)   // the next phase starts by itself
        }
        #expect(seen == ["FOCUS 1 25", "BREAK 1 5", "FOCUS 2 25", "BREAK 2 5", "FOCUS 3 25", "BREAK 3 5",
                         "FOCUS 4 25", "LONG 4 15", "FOCUS 1 25", "BREAK 1 5"])
        state.stop()
    }

    @Test func eachSwitchChimesOnceAndNotifies() async {
        let heard = Heard()
        let state = pomodoro(heard)
        state.start()
        #expect(heard.chimes == 0)
        state.timer.finish()
        state.timer.finish()
        try? await Task.sleep(nanoseconds: 100_000_000)   // the Timer's repeating alarm must not run
        #expect(heard.chimes == 2)
        #expect(heard.alarms == 0)
        #expect(heard.notices == ["Break time", "Back to focus"])
        state.stop()
    }

    @Test func onlyFinishedFocusPhasesCountForToday() {
        let state = pomodoro()
        state.start()
        state.skip()            // focus skipped
        #expect(state.todayCount == 0)
        state.timer.finish()    // a break
        #expect(state.todayCount == 0)
        state.timer.finish()    // a focus
        #expect(state.todayCount == 1)
        state.stop()
        #expect(state.todayCount == 1)
    }

    @Test func theCountIsRememberedAndStartsAgainTheNextDay() {
        let heard = Heard()
        let defaults = freshDefaults()
        let state = pomodoro(heard, defaults: defaults)
        state.start()
        state.timer.finish()
        state.stop()
        #expect(pomodoro(heard, defaults: defaults).todayCount == 1)
        heard.date.addTimeInterval(86_400)
        #expect(state.todayCount == 0)
        state.start()
        state.timer.finish()
        #expect(state.todayCount == 1)
        state.stop()
    }

    @Test func skipMovesOnAndStartsRunningEvenFromAPause() {
        let heard = Heard()
        let state = pomodoro(heard)
        state.start()
        state.pause()
        #expect(state.timer.status == .paused)
        state.skip()
        #expect(state.phase == .shortBreak)
        #expect(state.timer.status == .running)
        #expect(heard.chimes == 0)   // the user asked for it
        state.stop()
    }

    @Test func pauseAndResumeKeepThePhase() {
        let state = pomodoro()
        state.start()
        state.pause()
        state.resume()
        #expect(state.timer.status == .running)
        #expect(state.phase == .focus)
        state.stop()
    }

    @Test func stopGoesBackToTheFirstRound() {
        let state = pomodoro()
        state.skip()   // nothing to skip while idle
        #expect(state.phase == .focus && state.timer.status == .idle)
        state.start()
        for _ in 0..<3 { state.skip() }
        state.stop()
        #expect(state.phase == .focus)
        #expect(state.round == 1)
        #expect(state.timer.status == .idle)
    }

    @Test func chosenDurationsAreRememberedAndApplyFromTheNextPhase() {
        let defaults = freshDefaults()
        let state = pomodoro(defaults: defaults)
        state.start()
        state.focusMinutes = 50
        state.shortBreakMinutes = 10
        state.longBreakMinutes = 30
        state.rounds = 2
        #expect(state.timer.total == 25 * 60)
        state.skip()
        #expect(state.timer.total == 10 * 60)
        state.skip()
        #expect(state.timer.total == 50 * 60)
        state.skip()
        #expect(state.timer.total == 30 * 60)
        state.stop()
        let again = pomodoro(defaults: defaults)
        #expect([again.focusMinutes, again.shortBreakMinutes, again.longBreakMinutes, again.rounds] == [50, 10, 30, 2] as [Int])
    }

    @Test func closingTheWidgetStopsTheCycle() {
        let state = pomodoro()
        let timer = TimerState()
        state.start()
        state.skip()
        syncActivity(enabled: [.clock], timer: timer, ip: IPState(), pomodoro: state)
        #expect(state.timer.status == .idle)
        #expect(state.phase == .focus)
    }

    @Test func thePomodoroAndTheTimerRunSideBySide() {
        let state = pomodoro()
        let timer = TimerState()
        timer.start(minutes: 5)
        state.start()
        state.stop()
        #expect(timer.status == .running)
        timer.cancel()
    }

    @Test(arguments: ["idle", "running", "paused"], [false, true])
    func theWidgetDraws(status: String, compact: Bool) {
        let state = pomodoro()
        if status != "idle" { state.start() }
        if status == "paused" { state.pause() }
        let root: AnyView = compact ? AnyView(CompactView(module: .pomodoro)) : AnyView(MeterView(module: .pomodoro))
        let size = compact ? CompactLayout.size(for: .pomodoro) : WidgetLayout.widget
        let host = NSHostingView(rootView: root
            .environmentObject(state).environmentObject(state.timer)
            .environmentObject(AppSettings.shared).environmentObject(HoverState())
            .environment(\.widgetScale, Double(ProcessInfo.processInfo.environment["POMODORO_SCALE"] ?? "") ?? 1))
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        #expect(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)!.alphaComponent > 0.9)
        if let directory = ProcessInfo.processInfo.environment["POMODORO_SHOTS"] {
            try? image.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: "\(directory)/\(status)-\(compact ? "dial" : "full").png"))
        }
        state.stop()
    }
}
