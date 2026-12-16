import SwiftUI

/// The Pomodoro widget: the Timer's ring with the phase and round, and its buttons.
/// The `TimerState` in its environment is the Pomodoro's own.
struct PomodoroFace: View {
    @EnvironmentObject private var pomodoro: PomodoroState
    @EnvironmentObject private var timer: TimerState

    var body: some View {
        TimelineView(.periodic(from: .now, by: timer.status == .running ? 0.5 : 60)) { context in
            HStack(spacing: 14) {
                TimerRing(
                    status: timer.status,
                    remaining: pomodoro.shownRemaining(at: context.date),
                    total: timer.total,
                    blinkOn: true,
                    title: pomodoro.phase.label,
                    caption: timer.status == .paused ? "PAUSED" : "\(pomodoro.shownRound)/\(pomodoro.rounds)"
                )
                PomodoroControls(today: pomodoro.todayCount)
            }
        }
    }
}

/// Start while idle; pause or resume, skip and stop during a cycle. Today's count is under them.
struct PomodoroControls: View {
    let today: Int

    @EnvironmentObject private var pomodoro: PomodoroState
    @EnvironmentObject private var timer: TimerState
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        VStack(spacing: TimerControlsLayout.spacing) {
            switch timer.status {
            case .idle, .finished:
                TimerButton(title: "Start", prominent: true) { pomodoro.start() }
            case .running:
                TimerButton(title: "Pause", prominent: true) { pomodoro.pause() }
                TimerButton(title: "Skip") { pomodoro.skip() }
                TimerButton(title: "Stop") { pomodoro.stop() }
            case .paused:
                TimerButton(title: "Resume", prominent: true) { pomodoro.resume() }
                TimerButton(title: "Skip") { pomodoro.skip() }
                TimerButton(title: "Stop") { pomodoro.stop() }
            }
        }
        .frame(width: 148, height: TimerControlsLayout.height)
        .overlay(alignment: .bottom) {
            Text("Today \(today)")
                .font(.system(size: legibleSize(12, scale: widgetScale, cap: 17), weight: .semibold))
                .foregroundColor(ink.faint)
                .accessibilityLabel("\(today) focus sessions today")
        }
    }
}

/// The minimized Pomodoro: the Timer's dial with the phase under the time.
struct PomodoroDial: View {
    @EnvironmentObject private var pomodoro: PomodoroState
    @EnvironmentObject private var timer: TimerState

    var body: some View {
        TimerDial(caption: pomodoro.phase.label,
                  idleSeconds: timer.status == .idle ? pomodoro.shownRemaining() : 0)
    }
}
