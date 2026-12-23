import SwiftUI
import Testing
@testable import Aresium

struct LookV4Tests {
    @Test func theValueAxisRunsFromZeroToARoundNumber() {
        let overview = ChartAxis.values([0, 1_590, 1_710, 1_040])
        #expect(overview.domain == 0...2_000 && overview.ticks == [0, 1_000, 2_000])
        let groceries = ChartAxis.values([0, 384, 422, 147])
        #expect(groceries.domain == 0...600 && groceries.ticks == [0, 200, 400, 600])
        let accounts = ChartAxis.values([-4, 0, 1_200, 9_775])
        #expect(accounts.domain == 0...10_000 && accounts.ticks == [0, 5_000, 10_000])
        // Clearly below zero: as far as the values go, with a little room, and no gridline below the lowest round step.
        let losses = ChartAxis.values([-800, 300, 1_200])
        #expect(abs(losses.domain.lowerBound + 880) < 0.001 && losses.domain.upperBound == 2_000 && losses.ticks == [0, 1_000, 2_000])
        #expect(ChartAxis.values([]).ticks == [0] && ChartAxis.values([0, 0]).domain == 0...100)
        #expect(ChartAxis.niceStep(570) == 1_000 && ChartAxis.niceStep(141) == 200 && ChartAxis.niceStep(2_400) == 2_500)
    }
}
