import Foundation
import Testing
@testable import Aresium

struct MerchantNameRuleTests {
    /// Made-up bank texts and the names the lists show for them.
    nonisolated static let examples: [(raw: String, name: String)] = [
        ("PAYPAL *KORNBLICKSHOP 4029357733", "Kornblickshop"),
        ("SUMUP *CAFE LUMBRA", "Cafe Lumbra"),
        ("SQ *FELDMARK BAECKEREI", "Feldmark Baeckerei"),
        ("Quarzo, UAB", "Quarzo"),
        ("VELARO MOBILITY GMBH", "Velaro Mobility"),
        ("KORNBLICK SAGT DANKE 0412", "Kornblick"),
        ("Lumbra Media S.a.r.l.", "Lumbra Media"),
        ("PayPal (Europe) S.a.r.l. et Cie, S.C.A.", "PayPal"),
        ("OSTWERK MARKT FIL.0815//MUSTERSTADT/DE", "Ostwerk Markt"),
        ("TANKPUNKT 2231 MUSTERSTADT DE", "Tankpunkt"),
        ("ORBIS DIGITAL SERVICES LTD #A1B2C3", "Orbis Digital Services"),
        ("Stadtwerke Beispielhausen GmbH & Co. KG", "Stadtwerke Beispielhausen"),
        ("NORDLICHT BUCHHANDLUNG E.K.", "Nordlicht Buchhandlung"),
        ("ZTL*BISTRO SALBEI", "Bistro Salbei"),
        ("VISA MARENA HOTELS B.V.", "Marena Hotels"),
    ]

    @Test(arguments: examples) func theBankTextBecomesTheShopName(_ example: (raw: String, name: String)) {
        #expect(MerchantNameRule.clean(example.raw) == example.name, "\(example.raw)")
    }

    @Test func aKnownChainShowsItsBrandWithoutSloganBranchOrTown() {
        let chains = [
            ("LIDL SAGT DANKE 1234", "Lidl"),
            ("REWE MARKT GMBH//MUSTERSTADT/DE", "REWE"),
            ("DM-DROGERIE MARKT SAGT DANKE", "dm"),
            ("MEDIA MARKT 123 MUSTERSTADT", "MediaMarkt"),
            ("SHELL 1234 STATION", "Shell"),
            ("TESCO STORES 3123", "Tesco"),
            ("SAINSBURYS S/MKTS", "Sainsbury's"),
            ("NETFLIX.COM", "Netflix"),
            ("AMZN Mktp DE*AB12CD34E", "Amazon"),
            ("UBER *TRIP", "Uber"),
            ("APPLE.COM/BILL", "Apple"),
        ]
        for (raw, brand) in chains { #expect(MerchantNameRule.clean(raw) == brand, "\(raw)") }
    }

    @Test func textInCapitalsBecomesTitleCaseInGermanAndEnglish() {
        #expect(MerchantNameRule.clean("BAECKEREI AM MARKT") == "Baeckerei am Markt")
        #expect(MerchantNameRule.clean("MÜHLE ÜBERALL UND SOHN") == "Mühle Überall und Sohn")
        #expect(MerchantNameRule.clean("THE CORNER BOOKSHOP LTD") == "The Corner Bookshop")
        #expect(MerchantNameRule.clean("COFFEE OF THE DAY") == "Coffee of the Day")
        // Short words and three letters without a vowel stay capitals.
        #expect(MerchantNameRule.clean("DHL PAKET") == "DHL Paket")
        #expect(MerchantNameRule.clean("EU SHOP") == "EU Shop")
        // Text that has small letters keeps its own case.
        #expect(MerchantNameRule.clean("Bistro Salbei am See") == "Bistro Salbei am See")
    }

    @Test func spaIsALegalFormOnlyWithItsDots() {
        #expect(MerchantNameRule.clean("WELLNESS SPA HOTEL") == "Wellness Spa Hotel")
        #expect(MerchantNameRule.clean("LUMBRA S.P.A.") == "Lumbra")
    }

    @Test func nothingLeftShowsTheBankTextAsItIs() {
        #expect(MerchantNameRule.clean("  12345678  ") == "12345678")
        #expect(MerchantNameRule.clean("#A1B2C3") == "#A1B2C3")
        #expect(MerchantNameRule.clean("VISA 4711 0000") == "VISA 4711 0000")
        #expect(MerchantNameRule.clean("") == "")
    }

    @Test func aNameOfOnesOwnIsNeverChanged() {
        let raw = "PAYPAL *KORNBLICKSHOP 4029357733"
        #expect(MerchantNameRule.shown(raw, ownName: true) == raw)
        #expect(MerchantNameRule.shown(raw, ownName: false) == "Kornblickshop")
        var payment = Transaction(id: "p", date: "2026-11-02", day: 2, month: "2026-11", amount: -12,
                                  categoryName: "Fictional groceries", tags: [], place: raw, city: "",
                                  categoriesIn: ["Fictional groceries"], incomeBuckets: [])
        #expect(MerchantNameRule.shown(raw, of: payment) == "Kornblickshop")
        payment.isOwnName = true
        #expect(MerchantNameRule.shown(raw, of: payment) == raw)
    }
}
