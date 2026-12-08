import Testing
@testable import DeskWidgets

struct LayoutTests {
    @Test func oneWidgetIsTheBaseSize() {
        #expect(WidgetLayout.size(count: 1, panels: 0) == WidgetLayout.widget)
    }

    @Test func rowGrowsByWidgetPlusGap() {
        let w = WidgetLayout.widget.width, gap = WidgetLayout.trayGap
        #expect(WidgetLayout.size(count: 2, panels: 0).width == 2 * w + gap)
        #expect(WidgetLayout.size(count: 3, panels: 0).width == 3 * w + 2 * gap)
        #expect(WidgetLayout.size(count: 3, panels: 0).height == WidgetLayout.widget.height)
    }

    @Test func panelsAddHeightOnly() {
        let closed = WidgetLayout.size(count: 2, panels: 0)
        let open = WidgetLayout.size(count: 2, panels: 1)
        #expect(open.width == closed.width)
        #expect(open.height == closed.height + WidgetLayout.trayGap + WidgetLayout.trayHeight)
    }

    @Test func columnsFillTheRow() {
        #expect(WidgetLayout.columnX(0) == 0)
        #expect(WidgetLayout.columnX(2) + WidgetLayout.widget.width == WidgetLayout.size(count: 3, panels: 0).width)
    }

    @Test func countBelowOneIsTreatedAsOne() {
        #expect(WidgetLayout.size(count: 0, panels: 0) == WidgetLayout.widget)
    }
}
