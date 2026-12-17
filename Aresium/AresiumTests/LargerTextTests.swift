import SwiftUI
import Testing
@testable import Aresium

struct LargerTextTests {
    @Test func aWordIsWhatALineCannotBreak() {
        #expect(WholeWords.words(of: "Internet & phone") == ["Internet", "&", "phone"])
        #expect(WholeWords.words(of: "Cash Cash") == ["Cash"])
        #expect(WholeWords.words(of: "") == [])
        // An amount is one word in both languages: its currency is joined with a space no line breaks at.
        for language in [AppLanguage.english, .german] {
            #expect(WholeWords.words(of: Money.total(13_405, language: language)).count == 1)
            #expect(WholeWords.words(of: Money.precise(1_234.5, language: language)).count == 1)
        }
    }

    @Test func textGetsSmallerOnlyDownToTheStandardSize() {
        #expect(WholeWords.sizes(from: .large) == [.large])
        #expect(WholeWords.sizes(from: .xxxLarge) == [.xxxLarge, .xxLarge, .xLarge, .large])
        #expect(WholeWords.sizes(from: .accessibility5).first == .accessibility5)
        #expect(WholeWords.sizes(from: .accessibility5).last == .large)
        #expect(DynamicTypeSize.large.lines(1) == 1 && DynamicTypeSize.xSmall.lines(1) == 1)
        #expect(DynamicTypeSize.xxxLarge.lines(1) == 2 && DynamicTypeSize.accessibility1.lines(1) == nil)
    }

    @Test func tilesStandTwoARowWhileTheirWordsFit() {
        #expect(TileGrid.columns(width: 362, spacing: 8, minimum: nil) == 2)
        #expect(TileGrid.columns(width: 362, spacing: 8, minimum: 177) == 2)
        #expect(TileGrid.columns(width: 362, spacing: 8, minimum: 178) == 1)
        AppFont.register()
        let words = ["Versicherungen", "Bus & Bahn"]
        let standard = LongestWord.width(in: words, face: .spaceGrotesk, size: 13, at: .large)
        #expect(standard > 60 && standard == LongestWord.width(in: ["Versicherungen"], face: .spaceGrotesk, size: 13, at: .large))
        #expect(LongestWord.width(in: words, face: .spaceGrotesk, size: 13, at: .accessibility3) > 2 * standard)
        #expect(LongestWord.width(in: [], face: .spaceGrotesk, size: 13, at: .large) == 0)
    }

    /// Labels are measured where they lie on screen (by their index): a gap between two months takes its room, so two
    /// labels close on screen never both show; the chosen month's label always shows, its neighbours giving way.
    @Test func labelsAreMeasuredWhereTheyLieAndTheChosenOneStays() {
        let gapped = [0, 1, 2, 9, 10, 11].map { ChartPoint(index: $0, label: "Mmm", value: 0) }
        // 10 pt a month; two labels 18 pt wide need 23 pt between their middles.
        #expect(ChartAxis.ticks(gapped, width: 110, label: { _ in 18 }) == [0, 11])
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].enumerated()
            .map { ChartPoint(index: $0.offset, label: $0.element, value: 0) }
        let wide: (String) -> CGFloat = { CGFloat($0.count) * 20 }
        #expect(ChartAxis.ticks(months, width: 280, label: wide) == [0, 3, 6, 11])
        #expect(ChartAxis.ticks(months, width: 280, label: wide, keeping: 4) == [0, 4, 11], "3 and 6 make room for 4")
        #expect(ChartAxis.ticks(months, width: 280, label: wide, keeping: 6) == [0, 3, 6, 11], "shown already")
        #expect(ChartAxis.ticks(months, width: 280, label: wide, keeping: nil) == [0, 3, 6, 11])
    }

    /// The graph's labels: as before while they fit, then every second one and so on, the last always there.
    @Test func fewerLabelsWhereTheyWouldTouch() {
        func points(_ labels: [String]) -> [ChartPoint] {
            labels.enumerated().map { ChartPoint(index: $0.offset, label: $0.element, value: 0) }
        }
        let months = points(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"])
        let days = points((1...30).map(String.init))
        func width(_ letter: CGFloat) -> (String) -> CGFloat { { CGFloat($0.count) * letter } }
        #expect(ChartAxis.ticks(months, width: 280, label: width(6)) == Array(0...11), "an iPhone at the standard size")
        #expect(ChartAxis.ticks(months, width: 280, label: width(10)) == [0, 2, 4, 6, 8, 11])
        #expect(ChartAxis.ticks(months, width: 280, label: width(20)) == [0, 3, 6, 11])
        #expect(ChartAxis.ticks(days, width: 280, label: width(6)) == [0, 5, 10, 15, 20, 25, 29])
        #expect(ChartAxis.ticks(days, width: 280, label: width(19)) == [0, 5, 10, 15, 20, 29])
        #expect(ChartAxis.ticks(Array(days.prefix(22)), width: 280, label: width(6)) == [0, 5, 10, 15, 21], "21 made room for 22")
        #expect(ChartAxis.ticks(months, width: 10, label: width(20)) == [11])
        #expect(ChartAxis.ticks(Array(months.prefix(1)), width: 280, label: width(6)) == [0])
        // Nothing drawn ever touches its neighbour.
        for letter in stride(from: CGFloat(5), through: 30, by: 1) {
            for shown in [months, days, Array(days.prefix(17))] {
                let ticks = ChartAxis.ticks(shown, width: 280, label: width(letter))
                let step = 280 / CGFloat(shown.count - 1)
                #expect(ticks.last == shown.count - 1)
                #expect(zip(ticks, ticks.dropFirst()).allSatisfy { a, b in
                    CGFloat(b - a) * step >= (width(letter)(shown[a].label) + width(letter)(shown[b].label)) / 2 + 5
                })
            }
        }
    }
}
