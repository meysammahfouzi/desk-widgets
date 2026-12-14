import Foundation
import Testing
@testable import DeskWidgets

@MainActor
struct AlertTests {
    final class Count { var rings = 0 }

    func timer(_ count: Count) -> TimerState {
        TimerState(ringEvery: 0.02, ringFor: 0.1) { count.rings += 1 }
    }

    func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
    }

    /// Waits for a number of chimes, however slowly a busy machine delivers them.
    func waitForRings(_ rings: Int, _ count: Count) async {
        for _ in 0..<1000 where count.rings < rings { await wait(0.01) }
    }

    @Test func theDefaultIsAChimeEveryTwoSecondsForAMinute() {
        let timer = TimerState()
        #expect(timer.ringCount == 30)
    }

    @Test func aFinishedTimerKeepsChimingUntilTheLimit() async {
        let count = Count()
        let timer = timer(count)
        timer.start(minutes: 5)
        timer.finish()
        await waitForRings(5, count)
        await wait(0.3)   // no sixth one follows
        #expect(count.rings == 5)
        #expect(timer.status == .finished)
    }

    @Test(arguments: ["dismiss", "again"])
    func theChimingStopsWhenTheUserActs(action: String) async {
        let count = Count()
        let timer = TimerState(ringEvery: 0.05, ringFor: 5) { count.rings += 1 }
        timer.start(minutes: 5)
        timer.finish()
        await waitForRings(1, count)
        if action == "again" { timer.restart() } else { timer.cancel() }
        let heard = count.rings
        #expect(heard >= 1)
        await wait(0.2)
        #expect(count.rings == heard)
        timer.cancel()
    }
}
