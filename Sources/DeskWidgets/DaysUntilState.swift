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

    /// The date after the one shown: the second nearest that is today or later.
    static func following(_ items: [CountdownDate], now: Date, calendar: Calendar = .current) -> CountdownDate? {
        let upcoming = items.filter { days(from: now, to: $0.date, calendar: calendar) >= 0 }.sorted { $0.date < $1.date }
        return upcoming.count > 1 ? upcoming[1] : nil
    }

    /// What the wing says: the shown date's name beside the small badge, or the next date ("Name · 20 days")
    /// beside the full widget. nil when there is nothing to show.
    static func wingText(_ items: [CountdownDate], now: Date, compact: Bool, calendar: Calendar = .current) -> String? {
        if compact {
            guard let item = shown(items, now: now, calendar: calendar), !item.label.isEmpty else { return nil }
            return item.label
        }
        guard let next = following(items, now: now, calendar: calendar) else { return nil }
        let count = days(from: now, to: next.date, calendar: calendar)
        let when = count == 0 ? "today" : count == 1 ? "1 day" : "\(count) days"
        return next.label.isEmpty ? when : "\(next.label) · \(when)"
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

/// Ends the dialog's modal loop from its two buttons.
@MainActor
private final class DialogTarget: NSObject {
    @objc func save() { NSApp.stopModal(withCode: .OK) }
    @objc func cancel() { NSApp.stopModal(withCode: .cancel) }
}

/// The dialog behind "Add date…" and "Edit": a label and a calendar, all as wide as the label field,
/// with Cancel and Save sharing the width under them. (Its own small window: an alert lays its buttons out
/// by itself, and they would not line up.)
@MainActor
enum DaysUntilEditor {
    static let width: CGFloat = 220
    static let margin: CGFloat = 20

    /// Returns the label and date the user confirmed, or nil on cancel.
    static func ask(title: String, label: String, date: Date) -> (label: String, date: Date)? {
        let target = DialogTarget()
        let form = makeForm(label: label, date: date, target: target)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: form.box.frame.width + 2 * margin,
                                                height: form.box.frame.height + 2 * margin),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = title
        panel.level = .floating
        form.box.frame.origin = NSPoint(x: margin, y: margin)
        panel.contentView?.addSubview(form.box)
        panel.initialFirstResponder = form.field
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        let response = withExtendedLifetime(target) { NSApp.runModal(for: panel) }
        panel.orderOut(nil)
        guard response == .OK else { return nil }
        return (form.field.stringValue.trimmingCharacters(in: .whitespaces), form.picker.dateValue)
    }

    /// The label field, the calendar and the two buttons, top to bottom, all `width` wide.
    static func makeForm(label: String, date: Date, target: AnyObject? = nil)
        -> (box: NSView, field: NSTextField, picker: NSDatePicker) {
        let picker = NSDatePicker(frame: .zero)
        picker.datePickerStyle = .clockAndCalendar
        picker.datePickerElements = .yearMonthDay
        // Only today or later: past days are greyed out (an old date is moved up to today).
        picker.minDate = Calendar.current.startOfDay(for: Date())
        picker.dateValue = max(date, picker.minDate!)
        picker.sizeToFit()
        // The calendar has one fixed size, so it is enlarged evenly (bounds stay, frame grows) to the dialog's width.
        let natural = picker.frame.size
        let factor = width / natural.width
        picker.setFrameSize(NSSize(width: width, height: (natural.height * factor).rounded()))
        picker.setBoundsSize(natural)

        let gap: CGFloat = 10
        let buttonHeight: CGFloat = 28
        let half = (width - 8) / 2
        let cancel = NSButton(title: "Cancel", target: target, action: #selector(DialogTarget.cancel))
        cancel.keyEquivalent = "\u{1b}"
        cancel.frame = NSRect(x: 0, y: 0, width: half, height: buttonHeight)
        let save = NSButton(title: "Save", target: target, action: #selector(DialogTarget.save))
        save.keyEquivalent = "\r"
        save.frame = NSRect(x: half + 8, y: 0, width: half, height: buttonHeight)
        [cancel, save].forEach { $0.bezelStyle = .rounded }

        picker.frame.origin = NSPoint(x: 0, y: buttonHeight + gap)
        let field = NSTextField(frame: NSRect(x: 0, y: picker.frame.maxY + gap, width: width, height: 24))
        field.stringValue = label
        field.placeholderString = "Label (for example: Trip)"

        let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: field.frame.maxY))
        [cancel, save, picker, field].forEach { box.addSubview($0) }
        return (box, field, picker)
    }
}
