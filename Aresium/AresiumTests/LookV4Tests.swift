import SwiftUI
import Testing
@testable import Aresium

struct LookV4Tests {
    @MainActor @Test func splitBarStartsOnAndRemembersBothChoices() {
        let defaults = PhoneTest.defaults()
        func setting() -> AppStorage<Bool> {
            AppStorage(wrappedValue: SplitBarSetting.shownByDefault, SplitBarSetting.key, store: defaults)
        }
        let toggle = setting()
        #expect(toggle.wrappedValue)
        for choice in [false, true] {
            toggle.wrappedValue = choice
            #expect(defaults.bool(forKey: "aresium.splitBar") == choice)
            #expect(setting().wrappedValue == choice)
        }
    }

    private func row(_ name: String, _ total: Double, _ color: String = "#94A3B8") -> DisplayRow {
        DisplayRow(category: Category(name: name, icon: "tag", color: color, kind: .spend), total: total)
    }

    @Test func theSplitBarShowsEachCategorysShareAndTheSmallOnesTogether() {
        let rows = [
            row("Rent", 780, "#6366FF"), row("Groceries", 422, "#26E07A"), row("Clothes", 35, "#FF5CC8"),
            row("Fees", 10), row("Gifts", 8, "#FF5C8A"), row("Nothing", 0)
        ]
        let split = SplitShares(rows, language: .english)
        let segments = split.segments
        #expect(segments.map(\.id) == ["Rent", "Groceries", "Clothes", ""])
        #expect(abs(segments.reduce(0) { $0 + $1.fraction } - 1) < 0.000_001)
        #expect(abs(segments[0].fraction - 780.0 / 1255) < 0.000_001)
        #expect(segments.last?.color == nil && segments.map(\.order) == [0, 1, 2, 3])
        #expect(SplitShares([]).segments.isEmpty)
        #expect(SplitShares([row("Rent", 0)]).segments.isEmpty)
        #expect(split.labels == ["62%", "34%", "3%", "<1%", "<1%", "0%"])
        #expect(split.spoken() == "Rent 62%, Groceries 34%, Clothes 3%, Others 1%")
        let german = SplitShares(rows, language: .german).spoken()
        #expect(german.contains("62") && german.contains("Andere 1"), "\(german)")
    }

    @Test func labelsUseUnroundedSharesEvenWhenTheBarCombinesCategories() {
        let rows = [row("Rent", 9601), row("Food", 200), row("Fees", 100), row("Gifts", 99)]
        let split = SplitShares(rows, language: .english)
        #expect(split.labels == ["96%", "2%", "1%", "<1%"])
        #expect(split.segments.map(\.id) == ["Rent", "Food", ""])
        let german = SplitShares(rows, language: .german)
        #expect(german.labels.last == "<1\u{00a0}%")
    }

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
