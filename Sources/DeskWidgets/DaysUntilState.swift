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

/// The quick choices next to the calendar in the dialog.
enum QuickDate: Int, CaseIterable {
    case tomorrow, week, month, year

    var title: String {
        switch self {
        case .tomorrow: return "Tomorrow"
        case .week: return "1 week"
        case .month: return "1 month"
        case .year: return "1 year"
        }
    }

    /// The date this far from `now` (calendar months and years, so Jan 31 plus a month is the end of February).
    func date(from now: Date, calendar: Calendar = .current) -> Date {
        let component: Calendar.Component
        let value: Int
        switch self {
        case .tomorrow: (component, value) = (.day, 1)
        case .week: (component, value) = (.day, 7)
        case .month: (component, value) = (.month, 1)
        case .year: (component, value) = (.year, 1)
        }
        return calendar.date(byAdding: component, value: value, to: now) ?? now
    }
}

/// Sets the dialog's date from a quick button.
@MainActor
private final class QuickDateTarget: NSObject {
    let picker: NSDatePicker
    init(picker: NSDatePicker) { self.picker = picker }

    @objc func choose(_ sender: NSButton) {
        guard let quick = QuickDate(rawValue: sender.tag) else { return }
        picker.dateValue = quick.date(from: Date())
    }
}

/// The dialog behind "Add date…" and "Edit": a label, quick buttons and a calendar. A real alert, which
/// works from a window that never takes focus.
@MainActor
enum DaysUntilEditor {
    /// Returns the label and date the user confirmed, or nil on cancel.
    static func ask(title: String, label: String, date: Date) -> (label: String, date: Date)? {
        let form = makeForm(label: label, date: date)
        let alert = NSAlert()
        alert.messageText = title
        alert.accessoryView = form.box
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = form.field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return (form.field.stringValue.trimmingCharacters(in: .whitespaces), form.picker.dateValue)
    }

    /// The label field, the quick buttons and the calendar, in one view for the alert.
    static func makeForm(label: String, date: Date) -> (box: NSView, field: NSTextField, picker: NSDatePicker) {
        let picker = NSDatePicker(frame: .zero)
        picker.datePickerStyle = .clockAndCalendar
        picker.datePickerElements = .yearMonthDay
        // Only today or later: past days are greyed out (an old date is moved up to today).
        picker.minDate = Calendar.current.startOfDay(for: Date())
        picker.dateValue = max(date, picker.minDate!)
        picker.sizeToFit()

        let width: CGFloat = 260
        let target = QuickDateTarget(picker: picker)
        let buttons = QuickDate.allCases.map { quick -> NSButton in
            let button = NSButton(title: quick.title, target: target, action: #selector(QuickDateTarget.choose(_:)))
            button.tag = quick.rawValue
            button.controlSize = .small
            button.bezelStyle = .rounded
            return button
        }
        let row = NSStackView(views: buttons)
        row.distribution = .fillEqually
        row.spacing = 4
        row.frame = NSRect(x: 0, y: picker.frame.height + 8, width: width, height: 22)

        let field = NSTextField(frame: NSRect(x: 0, y: row.frame.maxY + 8, width: width, height: 24))
        field.stringValue = label
        field.placeholderString = "Label (for example: Trip)"

        picker.frame.origin = NSPoint(x: (width - picker.frame.width) / 2, y: 0)
        let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: field.frame.maxY))
        [picker, row, field].forEach { box.addSubview($0) }

        // The buttons keep their target alive through the view that holds them.
        objc_setAssociatedObject(box, Unmanaged.passUnretained(box).toOpaque(), target, .OBJC_ASSOCIATION_RETAIN)
        return (box, field, picker)
    }
}
