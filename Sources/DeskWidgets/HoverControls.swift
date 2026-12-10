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
                circleButton("plus", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Add a widget") { AddMenu.show(deck: deck) }
            }
            circleButton("xmark", size: size, fill: Color(hex: LoadTone.hot.colors.bottom), symbol: .white,
                         label: deck.enabled.count > 1 ? "Close \(module.title)" : "Quit Desk Widgets") {
                deck.close(module) { NSApp.terminate(nil) }
            }
        }
        .padding(.top, HoverControlLayout.topInset)
        .padding(.trailing, HoverControlLayout.trailingInset)
        .opacity(hover.isHovering ? 1 : 0)
        .allowsHitTesting(hover.isHovering)
        .animation(.easeOut(duration: 0.15), value: hover.isHovering)
    }

    private func circleButton(_ name: String, size: CGFloat, fill: Color, symbol: Color,
                              label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: size * 0.55, weight: .heavy))
                .foregroundColor(symbol)
                .frame(width: size, height: size)
                .background(Circle().fill(fill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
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
