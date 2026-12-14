import SwiftUI

/// The buttons under the Timer's bar while the mouse is over it.
enum TimerBarAction: CaseIterable {
    case start, addMinute, pause, resume, cancel, restart, dismiss

    /// Height of the row and the space above it, in widget points at 100%.
    static let rowHeight: CGFloat = 34
    static let gap: CGFloat = 4

    static func actions(for status: TimerState.Status) -> [TimerBarAction] {
        switch status {
        case .idle:     return [.start]
        case .running:  return [.addMinute, .pause, .cancel]
        case .paused:   return [.resume, .cancel]
        case .finished: return [.restart, .dismiss]
        }
    }

    @MainActor
    func perform(on timer: TimerState) {
        switch self {
        case .start:            timer.start(minutes: timer.lastMinutes)
        case .addMinute:        timer.addMinute()
        case .pause:            timer.pause()
        case .resume:           timer.resume()
        case .cancel, .dismiss: timer.cancel()
        case .restart:          timer.restart()
        }
    }

    var symbol: String {
        switch self {
        case .start, .resume: return "play.fill"
        case .addMinute:      return "plus"
        case .pause:          return "pause.fill"
        case .cancel:         return "stop.fill"
        case .restart:        return "arrow.clockwise"
        case .dismiss:        return "checkmark"
        }
    }

    @MainActor
    func label(for timer: TimerState) -> String {
        switch self {
        case .start:     return "Start \(timer.lastMinutes) min"
        case .addMinute: return "Add 1 min"
        case .pause:     return "Pause"
        case .resume:    return "Resume"
        case .cancel:    return "Cancel"
        case .restart:   return "Restart"
        case .dismiss:   return "Dismiss"
        }
    }
}

/// Round icon buttons, so they also fit under a bar as narrow as the Clock.
struct TimerBarActionRow: View {
    let width: CGFloat

    @EnvironmentObject private var timer: TimerState
    @Environment(\.widgetScale) private var widgetScale

    var body: some View {
        let size = HoverControlLayout.diameter(scale: widgetScale)
        HStack(spacing: HoverControlLayout.spacing) {
            ForEach(TimerBarAction.actions(for: timer.status), id: \.self) { action in
                CircleButton(symbolName: action.symbol, size: size,
                             fill: Color(hex: 0xC3D2E0), symbol: Color(hex: 0x10202F),
                             label: action.label(for: timer)) { action.perform(on: timer) }
            }
        }
        .frame(width: width, height: TimerBarAction.rowHeight)
        .background(PanelBackground(cornerRadius: TimerBarAction.rowHeight / 2))
    }
}
