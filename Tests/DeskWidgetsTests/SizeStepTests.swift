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

struct MagnifierPlacementTests {
    private let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)

    @Test func pillSitsOverTheWidgetsLeftEdge() {
        let widget = NSRect(x: 300, y: 300, width: 338, height: 176)
        let spot = MagnifierLayout.placement(widget: widget, rest: widget, visible: screen)
        #expect(!spot.below)
        #expect(spot.origin.y == widget.maxY)   // touches, never overlaps
        #expect(spot.origin.x + MagnifierLayout.margin == widget.minX + MagnifierLayout.inset)
    }

    @Test func pillGoesUnderAWidgetAtTheTopOfTheScreen() {
        let widget = NSRect(x: 300, y: 800 - 176, width: 338, height: 176)
        let spot = MagnifierLayout.placement(widget: widget, rest: widget, visible: screen)
        #expect(spot.below)
        #expect(spot.origin.y + MagnifierLayout.panelSize.height == widget.minY)
    }

    @Test func pillStaysOnTheScreen() {
        let widget = NSRect(x: -20, y: 300, width: 338, height: 176)
        #expect(MagnifierLayout.placement(widget: widget, rest: widget, visible: screen).origin.x == 0)
    }
}

@MainActor
struct MagnifierPanelTests {
    @Test func theWindowIsAsBigAsThePillAndSitsOnTheWidget() {
        let owner = FloatingPanel(module: .clock, scale: 0.8, compact: false)
        owner.setFrameOrigin(NSPoint(x: 300, y: 200))
        let pill = MagnifierPanel(owner: owner)
        owner.isVisible ? () : owner.orderFrontRegardless()
        owner.hover.isHovering = true
        #expect(pill.frame.size == MagnifierLayout.panelSize)
        #expect(pill.frame.minY == owner.frame.maxY)
        #expect(pill.frame.minX == owner.frame.minX + MagnifierLayout.inset - MagnifierLayout.margin)
        let content = pill.contentView!
        #expect(content.bounds.size == MagnifierLayout.panelSize)
        #expect(content.subviews.first?.frame == content.bounds)   // the pill is not pushed out of the window
        owner.close()
    }
}

@MainActor
struct MagnifierFollowTests {
    @Test func thePillMovesWithTheWidgetInTheSameStep() {
        let owner = FloatingPanel(module: .clock, scale: 0.8, compact: false)
        owner.setFrameOrigin(NSPoint(x: 300, y: 200))
        owner.orderFrontRegardless()
        let pill = MagnifierPanel(owner: owner)
        owner.hover.isHovering = true
        #expect(pill.parent === owner)
        let before = pill.frame.origin
        owner.setFrameOrigin(NSPoint(x: 340, y: 230))   // no notification has been handled yet
        #expect(pill.frame.origin == NSPoint(x: before.x + 40, y: before.y + 30))
        owner.close()
    }
}
