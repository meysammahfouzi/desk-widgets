import Foundation
import Testing
@testable import DeskWidgets

struct HoverControlTests {
    @Test(arguments: [0.25, 0.3, 0.4, 0.5, 1.0, 2.0, 3.0])
    func cornerButtonsNeverCoverTheTimerButtons(scale: Double) {
        let size = HoverControlLayout.diameter(scale: scale)
        #expect(HoverControlLayout.topInset + size <= TimerControlsLayout.buttonsTop)
    }

    @Test func cornerButtonsGrowOnASmallWidget() {
        #expect(HoverControlLayout.diameter(scale: 1) == 20)
        #expect(HoverControlLayout.diameter(scale: 0.5) == 24)
        #expect(HoverControlLayout.diameter(scale: 0.3) == 26)
    }

    /// The button's circle has to fit inside the 24 pt rounded corner, or the window clips it.
    @Test(arguments: [20.0, 24.0, 26.0])
    func cornerButtonsStayInsideTheRoundedCorner(diameter: Double) {
        let radius = diameter / 2
        let x = HoverControlLayout.trailingInset + radius
        let y = HoverControlLayout.topInset + radius
        #expect(hypot(max(0, 24 - x), max(0, 24 - y)) + radius <= 24)
    }
}
