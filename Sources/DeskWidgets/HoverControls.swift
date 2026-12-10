import SwiftUI
import AppKit

/// The small buttons in a widget's top-right corner, shown while the mouse is over it:
/// "+" opens a closed widget, the red cross closes this one.
struct HoverControls: View {
    let module: Module

    @EnvironmentObject private var deck: DeckState
    @EnvironmentObject private var hover: HoverState
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetScale) private var widgetScale

    private var ink: Ink { .current(glass: settings.glass, scheme: scheme) }

    var body: some View {
        let size = HoverControlLayout.diameter(for: module, scale: widgetScale)
        HStack(spacing: HoverControlLayout.spacing) {
            if !deck.closedModules.isEmpty {
                circleButton("plus", size: size, fill: ink.strong.opacity(0.18), symbol: ink.strong,
                             label: "Add a widget") { AddMenu.show(deck: deck) }
            }
            if deck.canClose {
                circleButton("xmark", size: size, fill: Color(hex: LoadTone.hot.colors.bottom), symbol: .white,
                             label: "Close \(module.title)") { deck.setEnabled(module, false) }
            }
        }
        .padding(.top, HoverControlLayout.topInset)
        .padding(.trailing, HoverControlLayout.trailingInset(diameter: size))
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
    static let topInset: CGFloat = 3
    static let spacing: CGFloat = 4
    /// The Timer's own buttons start this far below the top edge; ours must end above it.
    static let timerButtonsTop: CGFloat = 20

    /// 16 pt, growing on a small widget so it stays clickable. The Timer's stay small
    /// enough never to cover its buttons.
    static func diameter(for module: Module, scale: CGFloat) -> CGFloat {
        let cap: CGFloat = module == .timer ? timerButtonsTop - topInset : 28
        return min(cap, max(16, 12 / max(scale, 0.01)))
    }

    /// Keeps the outer button inside the widget's rounded corner.
    static func trailingInset(diameter: CGFloat) -> CGFloat {
        let corner: CGFloat = 24
        let radius = diameter / 2
        let dy = corner - (topInset + radius)
        let reach = corner - radius
        let dx = max(0, reach * reach - dy * dy).squareRoot()
        return max(0, corner - dx - radius).rounded(.up)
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
