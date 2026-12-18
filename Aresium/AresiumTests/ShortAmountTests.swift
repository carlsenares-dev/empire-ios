import Testing
@testable import Aresium

/// The Month cards' short amounts at the edges of each form, in English and German.
struct ShortAmountTests {
    @Test(arguments: [
        (9_999.0, "€9,999", "9.999\u{a0}€"),
        (10_000.0, "€10.0K", "10,0\u{a0}Tsd.\u{a0}€"),
        (99_949.0, "€99.9K", "99,9\u{a0}Tsd.\u{a0}€"),
        (99_950.0, "€100.0K", "100,0\u{a0}Tsd.\u{a0}€"),
        (999_949.0, "€999.9K", "999,9\u{a0}Tsd.\u{a0}€"),
        (1_000_000.0, "€1.00M", "1,00\u{a0}Mio.\u{a0}€"),
    ])
    func edges(value: Double, english: String, german: String) {
        #expect(ShortAmount.parts(value, language: .english).text == english)
        #expect(ShortAmount.parts(value, language: .german).text == german)
    }

    @Test func belowTenThousandWholeEuros() {
        #expect(ShortAmount.parts(9_999.49, language: .english) == ShortAmount.Parts(number: "€9,999"))
        #expect(ShortAmount.parts(9_999.5, language: .english).text == "€10.0K")
        #expect(ShortAmount.parts(0.12, language: .german).text == "0,12\u{a0}€")
    }

    @Test func theUnitStandsApart() {
        #expect(ShortAmount.parts(126_600, language: .english) == ShortAmount.Parts(lead: "€", number: "126.6", unit: "K"))
        #expect(ShortAmount.parts(1_240_000, language: .german)
            == ShortAmount.Parts(number: "1,24", unit: "\u{a0}Mio.\u{a0}€"))
    }
}
