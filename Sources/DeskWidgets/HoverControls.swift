import SwiftUI
import AppKit

/// The small buttons in a widget's top-right corner, shown while the mouse is over it:
/// "+" opens a closed widget, the red cross closes this one (or quits, if it is the only one).
struct HoverControls: View {
    let module: Module

    @EnvironmentObject private var deck: DeckState
    @EnvironmentObject private var hover: HoverState
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        let size = HoverControlLayout.diameter(scale: widgetScale)
        HStack(spacing: HoverControlLayout.spacing) {
            if !deck.closedModules.isEmpty {
                CircleButton(symbolName: "plus", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Add a widget") { AddMenu.show(deck: deck) }
                    .reveal(hover.isHovering, order: module == .ip ? 2 : 3)
            }
            if module == .ip {
                RefreshButton(size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong)
                    .reveal(hover.isHovering, order: 1)
            }
            if module == .clock {
                // The Clock has two small forms, so each gets its own button.
                CircleButton(symbolName: "clock", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Minimize to the dial") { deck.minimizeClock(dial: true) }
                    .reveal(hover.isHovering, order: 2)
                CircleButton(symbolName: "textformat.123", size: size, fill: ink.strong.opacity(0.18),
                             symbol: ink.strong, label: "Minimize to digits") { deck.minimizeClock(dial: false) }
                    .reveal(hover.isHovering, order: 1)
            } else if module == .timer {
                CircleButton(symbolName: "timer", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Minimize to a circle") { deck.minimizeTimer(round: true) }
                    .reveal(hover.isHovering, order: 2)
                CircleButton(symbolName: "capsule", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Minimize to a bar") { deck.minimizeTimer(round: false) }
                    .reveal(hover.isHovering, order: 1)
            } else {
                CircleButton(symbolName: "minus", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Minimize \(module.title)") { deck.setCompact(module, true) }
                    .reveal(hover.isHovering, order: 1)
            }
            CloseButton(module: module, size: size)
                .reveal(hover.isHovering)
        }
        .padding(.top, HoverControlLayout.topInset)
        .padding(.trailing, HoverControlLayout.trailingInset)
        .allowsHitTesting(hover.isHovering)
    }
}

/// The magnifier pill in the middle of a widget, full or small: the next smaller and the next larger
/// size of the Size menu. Resizing keeps the top-left corner fixed, so the pointer drifts only by the
/// size change; the pill is opaque so it reads on top of the dial, the digits, the bar or the flag.
struct MagnifierControls: View {
    /// Height of the widget form it sits on, at 100%.
    let formHeight: CGFloat
    let resize: (Double) -> Void

    @EnvironmentObject private var hover: HoverState
    @Environment(\.widgetScale) private var scale

    private let fill = Color(hex: 0xC3D2E0)
    private let symbol = Color(hex: 0x10202F)

    /// Big enough to click, growing on a small widget, but never taller than the form it sits on.
    static func height(scale: CGFloat, formHeight: CGFloat) -> CGFloat {
        // The 120 pt circles have a button row above and below the middle, which caps the pill at 36 pt.
        let cap: CGFloat = formHeight > 64 && formHeight <= 120 ? 36 : 44
        return min(formHeight * 0.8, min(cap, max(34, 16 / max(scale, 0.01))))
    }

    var body: some View {
        let size = Self.height(scale: scale, formHeight: formHeight)
        let smaller = SizeSteps.previous(before: Double(scale))
        let larger = SizeSteps.next(after: Double(scale))
        // One joined pill with a divider, like Android's zoom controls: smaller on the left, larger on the right.
        HStack(spacing: 0) {
            half("minus.magnifyingglass", label: "Smaller", size: size, enabled: smaller != nil) {
                if let smaller { resize(smaller) }
            }
            Rectangle().fill(symbol.opacity(0.3)).frame(width: 1, height: size * 0.6)
            half("plus.magnifyingglass", label: "Larger", size: size, enabled: larger != nil) {
                if let larger { resize(larger) }
            }
        }
        .background(Capsule().fill(fill).shadow(color: .black.opacity(0.35), radius: 2))
        .reveal(hover.isHovering)
        .allowsHitTesting(hover.isHovering)
    }

    private func half(_ name: String, label: String, size: CGFloat, enabled: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: size * 0.55, weight: .bold))
                .foregroundColor(symbol)
                .frame(width: size * 1.15, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A round button with a symbol on it.
struct CircleButton: View {
    let symbolName: String
    let size: CGFloat
    let fill: Color
    let symbol: Color
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: size * 0.55, weight: .heavy))
                .foregroundColor(symbol)
                .frame(width: size, height: size)
                .background(Circle().fill(fill).shadow(color: .black.opacity(0.35), radius: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Looks the IP address up again.
struct RefreshButton: View {
    let size: CGFloat
    let fill: Color
    let symbol: Color

    @EnvironmentObject private var ip: IPState

    var body: some View {
        CircleButton(symbolName: "arrow.clockwise", size: size, fill: fill, symbol: symbol,
                     label: "Refresh the IP address") { ip.refreshByUser() }
    }
}

/// The red cross: closes this widget, or quits if it is the only one.
struct CloseButton: View {
    let module: Module
    let size: CGFloat

    @EnvironmentObject private var deck: DeckState

    var body: some View {
        CircleButton(symbolName: "xmark", size: size, fill: Color(hex: LoadTone.hot.colors.bottom), symbol: .white,
                     label: deck.enabled.count > 1 ? "Close \(module.title)" : "Quit Desk Widgets") {
            deck.close(module) { NSApp.terminate(nil) }
        }
    }
}

/// The two buttons on a small widget: back to full size, and close.
struct CompactHoverControls: View {
    let module: Module

    @EnvironmentObject private var deck: DeckState
    @EnvironmentObject private var hover: HoverState
    @Environment(\.widgetScale) private var widgetScale

    var body: some View {
        let frames = CompactLayout.buttonFrames(for: module, scale: widgetScale, barWidth: hover.barWidth, round: hover.round)
        ZStack(alignment: .topLeading) {
            button(at: frames[0]) {
                // Opaque, so it reads on top of the digits, the bar or the flag.
                CircleButton(symbolName: "arrow.up.left.and.arrow.down.right", size: frames[0].width,
                             fill: Color(hex: 0xC3D2E0), symbol: Color(hex: 0x10202F),
                             label: "Expand \(module.title)") { deck.setCompact(module, false) }
                    .reveal(hover.isHovering)
            }
            if module == .ip {
                let refresh = CompactLayout.refreshButtonFrame(scale: widgetScale)
                button(at: refresh) {
                    RefreshButton(size: refresh.width, fill: Color(hex: 0xC3D2E0), symbol: Color(hex: 0x10202F))
                        .reveal(hover.isHovering, order: 2, from: CGSize(width: 0, height: -8))
                }
            }
            button(at: frames[1]) { CloseButton(module: module, size: frames[1].width).reveal(hover.isHovering, order: 1) }
        }
        .frame(width: CompactLayout.size(for: module, barWidth: hover.barWidth, round: hover.round).width,
               height: CompactLayout.size(for: module, barWidth: hover.barWidth, round: hover.round).height, alignment: .topLeading)
        .allowsHitTesting(hover.isHovering)
    }

    private func button<Content: View>(at frame: CGRect, @ViewBuilder _ content: () -> Content) -> some View {
        content().offset(x: frame.minX, y: frame.minY)
    }
}

/// Size and place of the corner buttons, in widget points at 100%.
enum HoverControlLayout {
    static let topInset: CGFloat = 8
    static let trailingInset: CGFloat = 10
    static let spacing: CGFloat = 6

    /// 20 pt, growing on a small widget so it stays clickable, but never so far that it
    /// reaches the Timer's buttons.
    static func diameter(scale: CGFloat) -> CGFloat {
        min(26, max(20, 12 / max(scale, 0.01)))
    }
}

/// The menu behind "+": one line per closed widget. A real `NSMenu`, which works from a
/// window that never takes focus.
@MainActor
private final class AddMenu: NSObject {
    private let deck: DeckState

    private init(deck: DeckState) { self.deck = deck }

    static func show(deck: DeckState) {
        let target = AddMenu(deck: deck)
        let menu = NSMenu()
        for module in deck.closedModules {
            let item = NSMenuItem(title: module.title, action: #selector(add(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = module.rawValue
            item.image = NSImage(systemSymbolName: module.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        // Blocks until the menu closes, which keeps `target` alive long enough.
        withExtendedLifetime(target) {
            _ = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    @objc private func add(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let module = Module(rawValue: raw) else { return }
        deck.setEnabled(module, true)
    }
}
