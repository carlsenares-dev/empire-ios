import Testing
@testable import Aresium

struct MonthListDragTests {
    @Test func theReleaseChoosesTheMonthUnderTheCapsule() {
        let keys = ["2026-12", "2026-10", "2026-09"]
        #expect(MonthDrag.release(target: "2026-09", chosen: "2026-10", keysAtStart: keys, keysNow: keys) == "2026-09")
        #expect(MonthDrag.release(target: "2026-10", chosen: "2026-10", keysAtStart: keys, keysNow: keys) == nil)
        #expect(MonthDrag.release(target: nil, chosen: "2026-10", keysAtStart: keys, keysNow: keys) == nil)
        #expect(MonthDrag.release(target: "2026-09", chosen: "2026-10", keysAtStart: nil, keysNow: keys) == "2026-09")
    }

    @Test func aListChangedUnderTheFingerCancelsTheDrag() {
        let before = ["2026-12", "2026-10", "2026-09"], after = ["2026-12", "2026-11", "2026-10", "2026-09"]
        #expect(!MonthDrag.isCurrent(keysAtStart: before, keysNow: after))
        #expect(MonthDrag.release(target: "2026-09", chosen: "2026-10", keysAtStart: before, keysNow: after) == nil)
        #expect(MonthDrag.release(target: "2026-11", chosen: "2026-10", keysAtStart: before, keysNow: after) == nil)
    }
}
