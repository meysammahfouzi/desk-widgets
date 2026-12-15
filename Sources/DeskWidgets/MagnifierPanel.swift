import SwiftUI
import AppKit
import Combine

/// What the pill shows: whether it is out, and the size of the widget it belongs to.
@MainActor
final class MagnifierModel: ObservableObject {
    @Published var visible = false
    @Published var scale: CGFloat = 1
    /// The pill sits under the widget, for a widget at the top of the screen.
    @Published var below = false
}

/// The two magnifier buttons in one pill, like Android's zoom controls: smaller on the left, larger on
/// the right. They step through the sizes of the Size menu.
struct MagnifierPill: View {
    @ObservedObject var model: MagnifierModel
    let resize: (Double) -> Void

    private let fill = Color(hex: 0xC3D2E0)
    private let symbol = Color(hex: 0x10202F)

    var body: some View {
        let height = MagnifierLayout.height
        let smaller = SizeSteps.previous(before: Double(model.scale))
        let larger = SizeSteps.next(after: Double(model.scale))
        HStack(spacing: 0) {
            half("minus.magnifyingglass", label: "Smaller", enabled: smaller != nil) { if let smaller { resize(smaller) } }
            Rectangle().fill(symbol.opacity(0.3)).frame(width: 1, height: height * 0.6)
            half("plus.magnifyingglass", label: "Larger", enabled: larger != nil) { if let larger { resize(larger) } }
        }
        .background(Capsule().fill(fill).shadow(color: .black.opacity(0.35), radius: 2))
        .reveal(model.visible, from: CGSize(width: 0, height: model.below ? -10 : 10))
        .frame(width: MagnifierLayout.panelSize.width, height: MagnifierLayout.panelSize.height)
    }

    private func half(_ name: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: MagnifierLayout.height * 0.55, weight: .bold))
                .foregroundColor(symbol)
                .frame(width: MagnifierLayout.halfWidth, height: MagnifierLayout.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Size and place of the pill, in screen points. It does not scale with the widget.
enum MagnifierLayout {
    static let height: CGFloat = 34
    static let halfWidth: CGFloat = 40
    /// Room around the pill for its shadow; also the gap to the widget, so the two windows never overlap.
    static let margin: CGFloat = 4
    static let panelSize = CGSize(width: halfWidth * 2 + 1 + margin * 2, height: height + margin * 2)
    /// How far the pill's left edge is from the widget's left edge.
    static let inset: CGFloat = 10

    /// Where the pill's window goes: over the widget with its left edge near the widget's, so that
    /// resizing (which keeps the top-left corner) leaves the pointer on the button. Under the widget
    /// when there is no room over it. `rest` is the widget without any hover extras.
    static func placement(widget: NSRect, rest: NSRect, visible: NSRect) -> (origin: NSPoint, below: Bool) {
        let x = min(max(rest.minX + inset - margin, visible.minX), visible.maxX - panelSize.width)
        if widget.maxY + panelSize.height <= visible.maxY {
            return (NSPoint(x: x, y: widget.maxY), false)
        }
        return (NSPoint(x: x, y: widget.minY - panelSize.height), true)
    }
}

/// A small window above a widget, with the magnifier pill. It is out only while the pointer is over the
/// widget or the pill; a short wait bridges the gap between the two.
@MainActor
final class MagnifierPanel: NSPanel {
    private weak var owner: FloatingPanel?
    private let model = MagnifierModel()
    private let tracking = HoverTrackingView()
    private var cancellables = Set<AnyCancellable>()
    private var pending: DispatchWorkItem?

    init(owner: FloatingPanel) {
        self.owner = owner
        super.init(contentRect: NSRect(origin: .zero, size: MagnifierLayout.panelSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        allowsToolTipsWhenApplicationIsInactive = true

        let hosting = NSHostingView(rootView: MagnifierPill(model: model) { [weak owner] size in
            owner?.setScale(CGFloat(size))
        })
        hosting.sizingOptions = []
        // The container gets its size first: made to fit a zero-sized parent, the autoresizing
        // would double the hosting view and push the pill out of the window.
        tracking.frame = NSRect(origin: .zero, size: MagnifierLayout.panelSize)
        hosting.frame = tracking.bounds
        hosting.autoresizingMask = [.width, .height]
        tracking.addSubview(hosting)
        contentView = tracking

        owner.hover.$isHovering.combineLatest(tracking.hover.$isHovering)
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] wanted in self?.setWanted(wanted) }
            .store(in: &cancellables)
        let center = NotificationCenter.default
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            center.publisher(for: name, object: owner)
                .sink { [weak self] _ in self?.follow() }
                .store(in: &cancellables)
        }
        center.publisher(for: NSWindow.willCloseNotification, object: owner)
            .sink { [weak self] _ in self?.dismiss() }
            .store(in: &cancellables)
    }

    /// A Timer bar docked to the Clock takes its size from the Clock, so it has no pill.
    private var allowed: Bool {
        guard let owner else { return false }
        return owner.isVisible && owner.parent == nil
    }

    private func setWanted(_ wanted: Bool) {
        pending?.cancel()
        if wanted {
            guard allowed else { return }
            place()
            // A child window moves in the same step as the widget, so the pill never trails behind a drag.
            if parent == nil { owner?.addChildWindow(self, ordered: .above) }
            orderFrontRegardless()
            model.visible = true
        } else {
            let wait = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.model.visible = false
                let close = DispatchWorkItem { [weak self] in self?.detach() }
                self.pending = close
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: close)
            }
            pending = wait
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: wait)
        }
    }

    private func follow() {
        guard isVisible, model.visible else { return }
        guard allowed else { return dismiss() }
        place()
    }

    private func place() {
        guard let owner else { return }
        let visible = (owner.screen ?? NSScreen.main)?.visibleFrame ?? owner.frame
        let spot = MagnifierLayout.placement(widget: owner.frame, rest: owner.restFrame, visible: visible)
        model.scale = owner.scale
        model.below = spot.below
        setFrameOrigin(spot.origin)
    }

    private func dismiss() {
        pending?.cancel()
        model.visible = false
        detach()
    }

    private func detach() {
        parent?.removeChildWindow(self)
        orderOut(nil)
    }
}
