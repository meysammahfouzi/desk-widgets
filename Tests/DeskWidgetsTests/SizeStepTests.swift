import Foundation
import Testing
@testable import DeskWidgets

struct SizeStepTests {
    @Test func stepsMoveThroughTheSizeMenu() {
        #expect(SizeSteps.next(after: 1.0) == 1.25)
        #expect(SizeSteps.previous(before: 1.0) == 0.75)
    }

    @Test func endsHaveNoFurtherStep() {
        #expect(SizeSteps.next(after: 2.0) == nil)
        #expect(SizeSteps.previous(before: 0.3) == nil)
    }

    @Test func sizeBetweenStepsGoesToTheNeighbours() {
        #expect(SizeSteps.next(after: 0.9) == 1.0)
        #expect(SizeSteps.previous(before: 0.9) == 0.75)
        #expect(SizeSteps.next(after: 2.6) == nil)
        #expect(SizeSteps.previous(before: 0.27) == nil)
    }

    @Test func aSizeNearAStepCountsAsOnIt() {
        #expect(SizeSteps.next(after: 0.99) == 1.25)
        #expect(SizeSteps.previous(before: 1.01) == 0.75)
    }

    @Test func pinchIsFreeBetween25And300Percent() {
        #expect(PinchScale.apply(start: 1, magnification: 0.5) == 1.5)
        #expect(PinchScale.apply(start: 1, magnification: -0.5) == 0.5)
        #expect(PinchScale.apply(start: 2, magnification: 5) == 3)
        #expect(PinchScale.apply(start: 0.3, magnification: -0.9) == 0.25)
    }
}
