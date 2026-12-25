import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Aresium

@MainActor
struct PhoneLookTests {
    // MARK: Uncategorised

    @Test func uncategorisedIsShownAsNotSorted() {
        #expect(CategoryName.shown("Uncategorised", language: .english) == "Not sorted")
        #expect(CategoryName.shown("Uncategorised", language: .german) == "Nicht sortiert")
        #expect(CategoryName.shown("Groceries", language: .german) == "Groceries")
        #expect(CategoryName.shown("uncategorised", language: .english) == "uncategorised")
    }

    @Test func theNeutralLooksFollowTheBundledCatalog() async throws {
        let catalog = try await PhoneTest.engine().catalog()
        let notSorted = catalog.look(CategoryCatalog.notSorted)
        let other = catalog.look("other")
        #expect(notSorted.color == "#767B80")
        #expect(other.color == "#9A9FA6")
        #expect(other == CategoryLook(icon: "Ellipsis", color: catalog.custom.color))
        #expect(CategoryHue.of(notSorted.color).light != CategoryHue.of(other.color).light)
        #expect(CategoryHue.of(notSorted.color).dark != CategoryHue.of(other.color).dark)
        #expect(CategoryCatalog.fallbackLook(named: CategoryName.uncategorised, in: nil) == notSorted)
        #expect(CategoryCatalog.fallbackLook(named: nil, in: nil) == catalog.custom)
        #expect(ForeignCurrencyRow.tile().color == catalog.look(CategoryCatalog.ownTransfers).color)
    }

    // MARK: the column check

    @Test func previewRowsReadTheDateAndWhoPaid() {
        let payment = BankTxn(externalId: "x", bookingDate: "2025-10-03T00:00:00.000Z", amount: "-12.30", currency: "EUR",
                              description: "Brötchen", counterparty: "Fiktiv Bäckerei")
        let english = PreviewPayment(payment, language: .english)
        #expect(english.day == 3 && english.date == "3\u{00A0}Oct\u{00A0}2025")
        #expect(english.title == "Fiktiv Bäckerei" && english.detail == "Brötchen" && english.amount == -12.3)
        #expect(PreviewPayment(payment, language: .german).date == "3.\u{00A0}Okt.\u{00A0}2025")

        let textOnly = BankTxn(externalId: "y", bookingDate: "2025-10-04", amount: "1200.00", currency: "EUR",
                               description: "Gehalt", counterparty: " ")
        let row = PreviewPayment(textOnly, language: .english)
        #expect(row.title == "Gehalt" && row.detail == nil && row.amount == 1200.0 && row.day == 4)

        let odd = BankTxn(externalId: "z", bookingDate: "unknown", amount: "x", currency: "EUR", description: "Text")
        let unread = PreviewPayment(odd, language: .english)
        #expect(unread.day == nil && unread.date == "unknown" && unread.amount == 0)
    }

    @Test func formatsAreShownAsExamples() {
        #expect(LayoutDraft.dateFormats.map(LayoutDraft.example(of:))
                == ["31.12.2026", "31.12.26", "2026-12-31", "31/12/2026", "12/31/2026", "31-12-2026", "20261231",
                    "31 Dec 2026"])
        #expect(LayoutDraft.numberFormats.map(LayoutDraft.example(ofNumberFormat:)) == ["1.234,56", "1,234.56"])
    }

    // MARK: words

    @Test func theImportLineInGerman() {
        let result = PhoneImportResult(name: "Umsaetze.csv", added: 42, already: 3, sorted: 38, waiting: 4)
        #expect(ImportWording.summary([result], language: .english) == "42 new, 3 already there, 38 sorted, 4 not sorted")
        #expect(ImportWording.summary([result], language: .german) == "42 neu, 3 schon da, 38 sortiert, 4 nicht sortiert")
    }

    @Test func theUntickQuestionCarriesTheLooks() async throws {
        let phone = try await PhoneTest.backend(chosen: ["groceries", "rent"])
        _ = try await phone.importFiles([PhoneTest.vrBank([("01.10.2025", "NIMBO Supermarkt GmbH", "NIMBO", -2000)])])
        let picker = CategoryPickerModel(phone: phone) {}
        await picker.load()
        await picker.toggle("groceries")
        let untick = try #require(picker.untick)
        let catalog = try await PhoneTest.engine().catalog()
        #expect(untick.look == catalog.look("groceries") && untick.notSortedLook == catalog.look(CategoryCatalog.notSorted))
        #expect(untick.targets.map(\.look) == [catalog.look("rent"), catalog.look(CategoryCatalog.savings)])
    }

    // MARK: About and the share sheet

    @Test func shipsTheShopListsLicenceNotice() throws {
        let licence = BundledLicence.shopList()
        #expect(licence.name == "name-suggestion-index" && licence.licenceName == "BSD-3-Clause")
        let text = try #require(licence.text())
        let paragraphs = LicenceParagraph.paragraphs(text)
        #expect(paragraphs.first?.text == "Copyright 2026, name-suggestion-index contributors")
        #expect(paragraphs.contains { $0.text.hasPrefix("Redistribution and use in source and binary forms") })
        #expect(paragraphs.last?.text.hasSuffix("EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.") == true)
        // The notice is the one the bundled shop list carries (scripts/aresium-engine.sh writes both): every line of
        // the licence is in the engine bundle.
        let engineURL = try #require(Bundle.main.url(forResource: "aresium-engine", withExtension: "js"))
        let engine = try String(contentsOf: engineURL, encoding: .utf8).replacingOccurrences(of: "\\\"", with: "\"")
        for paragraph in paragraphs where !paragraph.text.hasPrefix("Aresium sorts payments") {
            #expect(engine.contains(paragraph.text), "not in the engine's shop list: \(paragraph.text.prefix(40))")
        }
    }

    @Test func theShareSheetOffersAresiumForMT940() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let imported = try #require(info["UTImportedTypeDeclarations"] as? [[String: Any]])
        let mt940 = try #require(imported.first { $0["UTTypeIdentifier"] as? String == UTType.mt940.identifier })
        let tags = try #require(mt940["UTTypeTagSpecification"] as? [String: Any])
        #expect(tags["public.filename-extension"] as? [String] == ["sta", "mt940"])
        let documents = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
        let types = documents.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
        #expect(types.contains(UTType.mt940.identifier))
        #expect(!types.contains(UTType.plainText.identifier) && !types.contains(UTType.text.identifier))
        #expect(PhoneImportTypes.all.contains(.mt940) && UTType.mt940.conforms(to: .plainText))
    }
}
