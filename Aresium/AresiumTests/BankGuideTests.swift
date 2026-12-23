import Foundation
import Testing
@testable import Aresium

@MainActor
struct BankGuideTests {
    private func guide() throws -> BankGuide { try BankGuide.bundled() }

    @Test func everyBankDecodesWithStepsOrAnExplicitNone() throws {
        let guide = try guide()
        #expect(guide.banks.count == 19)
        #expect(Set(guide.banks.map(\.id)).count == guide.banks.count, "bank ids are unique")
        for bank in guide.banks {
            // The website: German and English steps, or explicitly no export there.
            #expect(bank.website.hasSteps || bank.website.status == .none, "\(bank.id): website steps or none")
            for kind in BankGuide.PlaceKind.allCases {
                let place = bank.place(kind)
                // Steps come in both languages, one for one; a place without them has neither.
                #expect((place.de == nil) == (place.en == nil), "\(bank.id) \(kind): both languages or neither")
                #expect(place.de?.count == place.en?.count, "\(bank.id) \(kind): as many German as English steps")
                if place.status == .none { #expect(!place.hasSteps, "\(bank.id) \(kind): none has no steps") }
                for step in place.steps(.german) + place.steps(.english) { #expect(!step.isEmpty) }
            }
            #expect(!bank.placesWithSteps.isEmpty, "\(bank.id): somewhere to get the file")
            #expect(!bank.title(.german).isEmpty && !bank.title(.english).isEmpty)
            #expect(!bank.names.isEmpty)
            #expect(!bank.fileType.pick(.german).isEmpty && !bank.fileType.pick(.english).isEmpty)
            #expect(!bank.fileType.why(.german).isEmpty && !bank.fileType.why(.english).isEmpty)
            // "Good to know" may be empty (the page leaves the section out), but never in one language only.
            #expect(bank.limits(.german).isEmpty == bank.limits(.english).isEmpty, "\(bank.id): limits in both languages")
            for line in [bank.limits(.german), bank.limits(.english)] {
                #expect(line.range(of: #"unsure|unsicher|unklar|unclear"#, options: [.regularExpression, .caseInsensitive]) == nil,
                        "\(bank.id): no research notes on the screen")
            }
            #expect(!bank.toAresium.isEmpty)
            for key in bank.toAresium { #expect(guide.ways[key] != nil, "\(bank.id): way \(key.rawValue)") }
        }
        for key in BankGuide.Way.Key.allCases {
            let way = try #require(guide.ways[key], "way \(key.rawValue)")
            #expect(way.de.count == 3 && way.en.count == 3)
            #expect((way.alsoDe == nil) == (way.alsoEn == nil))
        }
        #expect(guide.bank(BankGuide.Bank.otherID) != nil)
    }

    /// The screen's own sentences (why a file, how it reaches Aresium) never say "CSV": only a bank's or Numbers'
    /// label in quotes may.
    @Test func screenSentencesSayNoFormatOutsideALabel() throws {
        let guide = try guide()
        var sentences: [String] = []
        for bank in guide.banks { sentences += [bank.fileType.why(.german), bank.fileType.why(.english)] }
        for way in guide.ways.values { sentences += way.de + way.en + [way.alsoDe, way.alsoEn].compactMap { $0 } }
        for sentence in sentences {
            let unquoted = sentence.replacingOccurrences(of: #"[„“][^“”]*[“”]"#, with: "", options: .regularExpression)
            #expect(!unquoted.localizedCaseInsensitiveContains("csv"), "\(sentence)")
        }
    }

    /// PayPal and Another bank are for every country: their English page names no label of a German website.
    @Test func englishStepsForEveryCountryNameNoGermanLabel() throws {
        let guide = try guide()
        let german = ["Umsätze", "Exportieren", "TAN", "Aktivitäten", "Benutzerdefiniert", "Herunterladen", "Transaktionscode",
                      "Netto", "Brutto"]
        for id in ["paypal", BankGuide.Bank.otherID] {
            let bank = try #require(guide.bank(id))
            var lines = bank.website.steps(.english) + bank.app.steps(.english) + bank.fileType.pick(.english)
            lines += [bank.fileType.why(.english), bank.limits(.english)]
            for line in lines {
                for label in german { #expect(!line.contains(label), "\(id): \(line)") }
            }
        }

        // The file to pick: CSV first in English, German banks' order in German. What can't be read is named.
        let other = try #require(guide.bank(BankGuide.Bank.otherID))
        #expect(other.fileType.pick(.english) == ["CSV", "CAMT", "MT940"])
        #expect(other.fileType.pick(.german) == ["CAMT", "CSV", "MT940"])
        for format in ["OFX", "QFX", "QIF", "PDF"] { #expect(other.fileType.why(.english).contains(format)) }
        let paypal = try #require(guide.bank("paypal"))
        for column in ["“Transaction ID”", "“Net”", "“Gross”"] { #expect(paypal.fileType.why(.english).contains(column)) }
    }

    /// Two names that banks in other countries share, with steps for the German website: the first English step says so.
    @Test func stepsForAGermanWebsiteSendOthersToAnotherBank() throws {
        let guide = try guide()
        for id in ["amex", "barclays"] {
            let first = try #require(guide.bank(id)?.website.steps(.english).first)
            #expect(first.contains("Germany") && first.contains("“Another bank”"), "\(id): \(first)")
        }
    }

    @Test func pagesShowThePlacesWithStepsAndALineForTheOther() throws {
        let guide = try guide()
        let sparkasse = try #require(guide.bank("sparkasse-camt"))
        #expect(sparkasse.placesWithSteps == [.website])
        #expect(sparkasse.firstPlace == .website)
        #expect(sparkasse.otherPlaceLine(.german) == "In der App der Bank geht das nicht, nur auf der Website.")
        #expect(sparkasse.ways(for: .website) == [.safari, .computer, .desktopSite])

        // No source describes the app: said so, not "it doesn't work".
        let comdirect = try #require(guide.bank("comdirect"))
        #expect(comdirect.otherPlaceLine(.english) == "Aresium knows no way in the bank’s app; the website works.")

        // App only: the page opens on the app, its way out is Share.
        let tradeRepublic = try #require(guide.bank("trade-republic"))
        #expect(tradeRepublic.placesWithSteps == [.app])
        #expect(tradeRepublic.firstPlace == .app)
        #expect(tradeRepublic.ways(for: .app) == [.share])
        #expect(tradeRepublic.otherPlaceLine(.english) == "This doesn’t work on the website, only in the bank’s app.")
        #expect(tradeRepublic.fileType.pick(.german) == ["Transaktionsexport"])
        #expect(tradeRepublic.fileType.pick(.english) == ["Transactions Export"])

        // Both: the usual way decides where the page opens (Revolut's file comes from its app).
        let revolut = try #require(guide.bank("revolut"))
        #expect(revolut.placesWithSteps == [.website, .app])
        #expect(revolut.firstPlace == .app)
        #expect(revolut.otherPlaceLine() == nil)
        let volksbank = try #require(guide.bank("volksbank"))
        #expect(volksbank.firstPlace == .website)
        #expect(volksbank.ways(for: .app) == [.share])
        #expect(volksbank.ways(for: .website) == [.safari, .computer])

        // A quiet line where a button may be called differently: not for the bank's own recent page.
        let commerzbank = try #require(guide.bank("commerzbank"))
        #expect(!commerzbank.mayDiffer(.website))
        #expect(volksbank.mayDiffer(.app))

        let sparda = try #require(guide.bank("sparda"))
        #expect(sparda.placesWithSteps == [.website])
        #expect(sparda.otherPlaceLine(.german) == "Einen Weg in der App der Bank kennt Aresium nicht; auf der Website geht es.")
        #expect(sparda.ways(for: .website) == [.safari, .computer])
        #expect(sparda.fileType.pick(.german) == ["CSV"])
        #expect(sparda.mayDiffer(.website))

        let other = try #require(guide.bank(BankGuide.Bank.otherID))
        #expect(other.title(.german) == "Andere Bank")
        #expect(other.title(.english) == "Another bank")
    }

    @Test func searchFindsBanksByTheirNamesWithAnotherBankLast() throws {
        let guide = try guide()
        func ids(_ query: String) -> [String] { guide.search(query).map(\.id) }

        #expect(ids("") == guide.banks.filter { !$0.isOther }.map(\.id) + ["other"])
        #expect(ids("").count == 19)
        #expect(ids("spark") == ["sparkasse-camt", "other"])
        #expect(ids("Kreissparkasse Quarzstadt") == ["sparkasse-camt", "other"])     // a name among the words
        #expect(ids("sparkasse köln") == ["sparkasse-camt", "other"])
        #expect(ids("SPARKASSE KOLN") == ["sparkasse-camt", "other"])              // case and accents don't count
        #expect(ids("ing") == ["ing", "other"])                                    // not "VR Banking"
        #expect(ids("raiffeisen") == ["volksbank", "other"])
        #expect(ids("VR-Bank") == ["volksbank", "other"])
        #expect(ids("dkb visa") == ["dkb", "other"])
        #expect(ids("amex") == ["amex", "other"])
        #expect(ids("barclaycard") == ["barclays", "other"])
        #expect(ids("easybank") == ["barclays", "other"])
        #expect(ids("deutsche") == ["dkb", "deutsche-bank", "postbank", "other"])    // Deutsche Kreditbank too
        #expect(ids("Sparda-Bank") == ["sparda", "other"])
        #expect(ids("Sparda-Bank Hamburg eG") == ["sparda", "other"])              // a regional Sparda-Bank's full name
        #expect(ids("spardabank") == ["sparda", "other"])
        #expect(ids("Musterbank Nord") == ["other"])                               // not in the list: Another bank
        #expect(ids("   ") == ids(""))
    }

    @Test func noMatchShowsAnotherBanksSteps() throws {
        let guide = try guide()
        func unknown(_ query: String) -> String? {
            if case let .unknown(bank) = guide.results(query) { bank.id } else { nil }
        }
        func listed(_ query: String) -> [String]? {
            if case let .banks(banks) = guide.results(query) { banks.map(\.id) } else { nil }
        }
        #expect(unknown("Musterbank Nord") == BankGuide.Bank.otherID)
        #expect(unknown("Fiktivbank Süd") == BankGuide.Bank.otherID)
        #expect(listed("") == guide.search("").map(\.id))
        #expect(listed("   ") == guide.search("").map(\.id), "only spaces: nothing typed")
        #expect(listed("spark") == ["sparkasse-camt", "other"])
        // Another bank's steps are there to show: a place with steps, which file, the ways.
        let other = try #require(guide.bank(BankGuide.Bank.otherID))
        #expect(!other.placesWithSteps.isEmpty && !other.ways(for: other.firstPlace).isEmpty)
    }

    @Test func everyWebAddressInTheGuideIsKeptWhole() throws {
        let guide = try guide()
        var lines = guide.ways.values.flatMap { $0.de + $0.en }
        for bank in guide.banks {
            for kind in BankGuide.PlaceKind.allCases { lines += bank.place(kind).steps(.german) + bank.place(kind).steps(.english) }
            lines += [bank.limits(.german), bank.limits(.english), bank.fileType.why(.german), bank.fileType.why(.english)]
        }
        var addresses = 0
        for line in lines {
            // Every word with a dot between a small letter or digit and two or more small letters is a web address
            // ("banking.dkb.de", "c24.de", "americanexpress.com/de-de"); "e.g." and a file's name ("activity.csv") are not.
            let dotted = line.split(separator: " ")
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "().,;:!?„“”\"")) }
                .filter { $0.range(of: #"[a-z0-9]\.[a-z]{2,}"#, options: .regularExpression) != nil && !$0.hasSuffix(".csv") }
            #expect(WebAddress.addresses(in: line) == dotted, "\(line)")
            addresses += dotted.count
        }
        #expect(addresses >= 20)
        #expect(WebAddress.addresses(in: "Im Web-Banking z. B. 1.234,56 € oder z.B. so.").isEmpty)
        // Its hyphens never end a line, nor its slashes.
        #expect(WebAddress.unbroken("dkb.de/a-b") == "d\u{2060}k\u{2060}b\u{2060}.\u{2060}d\u{2060}e\u{2060}/\u{2060}a\u{2060}\u{2011}\u{2060}b")
    }
}
