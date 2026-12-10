import Foundation
import Testing
@testable import DeskWidgets

struct HoverControlTests {
    @Test(arguments: [0.25, 0.3, 0.5, 1.0, 2.0, 3.0])
    func cornerButtonsNeverCoverTheTimerButtons(scale: Double) {
        let size = HoverControlLayout.diameter(for: .timer, scale: scale)
        #expect(HoverControlLayout.topInset + size <= HoverControlLayout.timerButtonsTop)
    }

    @Test func cornerButtonsGrowOnASmallWidget() {
        #expect(HoverControlLayout.diameter(for: .clock, scale: 1) == 16)
        #expect(HoverControlLayout.diameter(for: .clock, scale: 0.5) == 24)
        #expect(HoverControlLayout.diameter(for: .clock, scale: 0.3) == 28)
    }

    /// The button's circle has to fit inside the 24 pt rounded corner, or the window clips it.
    @Test(arguments: [16.0, 19.0, 24.0, 28.0])
    func cornerButtonsStayInsideTheRoundedCorner(diameter: Double) {
        let radius = diameter / 2
        let x = HoverControlLayout.trailingInset(diameter: diameter) + radius
        let y = HoverControlLayout.topInset + radius
        if x < 24, y < 24 {
            #expect(hypot(24 - x, 24 - y) + radius <= 24.001)
        }
    }
}
