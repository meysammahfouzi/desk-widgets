import SwiftUI
import AppKit

/// One date the user counts down to, with a label ("Trip to Rome").
struct CountdownDate: Codable, Equatable, Identifiable {
    var id = UUID()
    var label: String
    var date: Date
}

/// The pure rules of the Days until widget, so they can be tested without a window.
enum DaysUntil {
    /// Whole calendar days from `now`'s day to `target`'s day: 0 on the day itself, negative once it has passed.
    static func days(from now: Date, to target: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: target)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    /// The date the widget shows: the nearest one that is today or later, else the most recent one that has passed.
    static func shown(_ items: [CountdownDate], now: Date, calendar: Calendar = .current) -> CountdownDate? {
        let upcoming = items.filter { days(from: now, to: $0.date, calendar: calendar) >= 0 }
        if let next = upcoming.min(by: { $0.date < $1.date }) { return next }
        return items.max(by: { $0.date < $1.date })
    }

    /// The big text: the number of days, or "Today".
    static func headline(days: Int) -> String {
        days == 0 ? "Today" : "\(abs(days))"
    }

    /// The small text under the number.
    static func caption(days: Int) -> String {
        switch days {
        case 0: return ""   // "Today" says it already
        case 1: return "day to go"
        case -1: return "day ago"
        case ..<0: return "days ago"
        default: return "days to go"
        }
    }

    /// What the compact badge says under the number.
    static func unit(days: Int) -> String {
        switch days {
        case 0: return "now"
        case 1, -1: return "day"
        default: return "days"
        }
    }
}

/// The dates, remembered between launches.
@MainActor
final class DaysUntilState: ObservableObject {
    static let shared = DaysUntilState()

    @Published private(set) var items: [CountdownDate]

    private let defaults: UserDefaults
    private static let key = "daysUntilDates"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([CountdownDate].self, from: $0) } ?? []
    }

    func add(label: String, date: Date) {
        items.append(CountdownDate(label: label, date: date))
        save()
    }

    func update(_ item: CountdownDate) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        save()
    }

    func remove(_ item: CountdownDate) {
        items.removeAll { $0.id == item.id }
        save()
    }

    private func save() {
        items.sort { $0.date < $1.date }
        defaults.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }
}

/// The dialog behind "Add date…" and "Edit": a label and a date. A real alert, which works from a
/// window that never takes focus.
@MainActor
enum DaysUntilEditor {
    /// Returns the label and date the user confirmed, or nil on cancel.
    static func ask(title: String, label: String, date: Date) -> (label: String, date: Date)? {
        let field = NSTextField(frame: NSRect(x: 0, y: 34, width: 260, height: 24))
        field.stringValue = label
        field.placeholderString = "Label (for example: Trip)"
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 260, height: 28))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        // Only today or later: a date in the past cannot be entered (an old one is moved up to today).
        picker.minDate = Calendar.current.startOfDay(for: Date())
        picker.dateValue = max(date, picker.minDate!)
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 64))
        box.addSubview(field)
        box.addSubview(picker)

        let alert = NSAlert()
        alert.messageText = title
        alert.accessoryView = box
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return (field.stringValue.trimmingCharacters(in: .whitespaces), picker.dateValue)
    }
}
