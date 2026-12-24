import Foundation
import Testing
@testable import Aresium

/// One function says what a file would do, for its window and in its save, so what a window showed is what is stored, or
/// nothing is. Where nothing may be written the whole export is compared. Every file is made up and read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportAdmissionTests {
    private typealias T = HomeTest
    private typealias Q = ImportQuestionTests

    private struct Setup {
        let phone: PhoneBackend
        let imports: ImportStore

        func give(_ files: [ImportFile]) async {
            imports.debugImport(files)
            await imports.importAndWait()
        }
    }

    /// `home`: what the store adds up in already; nil: nothing has decided it.
    private func setup(home: HomeCurrency? = .euro, layouts: [CsvLayout] = [Q.german]) async throws -> Setup {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let home { _ = try await phone.setHomeCurrency(home) }
        for layout in layouts { try await phone.saveLayout(layout) }
        return Setup(phone: phone, imports: ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false),
                                                        background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule))
    }

    // MARK: orders of events

    enum Event: CaseIterable { case home, columns, restore, samePayments, deletion }

    /// Something changes the store while a file's window shows what a Yes would save.
    @Test(arguments: Event.allCases) func aYesToWhatIsNoLongerSoWritesNothing(_ event: Event) async throws {
        // A backup is restored only where no layout is saved: a statement has none.
        let s = try await setup(layouts: event == .restore ? [] : [Q.german])
        let earlier = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00"], name: "earlier.csv")
        if event == .deletion { try await s.phone.importConfirmed([earlier], in: "SEK") }
        await s.give([event == .restore ? Q.camt([("A", nil), ("B", nil)]) : Q.open])
        let window = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        window.changeRows(to: "SEK")
        await window.settled()
        #expect(window.question?.content?.alreadyCount == (event == .deletion ? 1 : 0))

        let line: String
        switch event {
        case .home:
            _ = try await s.phone.setHomeCurrency(T.dollars)
            line = "Aresium now adds up in USD. Please check this file again."
        case .columns:
            var other = Q.german
            (other.columns.counterparty, other.columns.text) = ([2], [1])
            try await s.phone.saveLayout(other)
            line = "The saved columns of this bank have changed. Please check this file again."
        case .restore:
            try await s.phone.restore(try await PhoneTest.backend().export().encoded())
            _ = try await s.phone.setHomeCurrency(.euro)
            line = "A backup was restored in the meantime. Please check this file again."
        case .samePayments:
            try await s.phone.importConfirmed([earlier], in: "SEK")
            line = "Your stored payments have changed. Please check this file again."
        case .deletion:
            let id = try #require(try await s.phone.ledger.importRecords().first).id
            try await s.phone.deleteImport(id, plan: try await s.phone.deletionPlan(id))
            // The columns go with it. With them back only the payments are different.
            try await s.phone.saveLayout(Q.german)
            line = "Your stored payments have changed. Please check this file again."
        }
        let before = try await s.phone.export()
        #expect(await window.yes())
        await s.imports.importAndWait()
        #expect(try await s.phone.export() == before)
        #expect(!s.imports.canRetry)

        let again = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        #expect(again !== window && again.whatChanged == line && again.currency.rows == "SEK", "the answer is still picked")
        let content = try #require(again.question?.content)
        #expect(await again.confirms())
        await s.imports.importAndWait()
        #expect(s.imports.question == nil && !s.imports.canRetry)
        let result = try #require(s.imports.banner?.results.first)
        #expect(result.added == content.newCount && result.already == content.alreadyCount)
        #expect(content.newCount == (event == .samePayments ? 1 : 2))
    }

    /// The store changes each time between a file's reading and its saving: it is set aside, and the next one goes on.
    @Test func aStoreThatKeepsChangingSetsTheFileAside() async throws {
        let s = try await setup(), phone = s.phone
        var changes = 2
        phone.beforeStore = { [unowned phone] in
            guard changes > 0 else { return }
            changes -= 1
            var layout = Q.labelled
            layout.columns.reference = changes
            try await phone.saveLayout(layout)
        }
        let first = Q.table(["01.10.2025;Fiktiv Laden;Eins;-12,00;EUR"], header: Q.labelled.header.joined(separator: ";"), name: "a.csv")
        try await phone.saveLayout(Q.labelled)
        await s.give([first, Q.bank([("2,00", "EUR")], name: "b.csv")])
        #expect(s.imports.banner?.files == ["a.csv: Aresium’s data changed while this file was read. Please try again.",
                                            "b.csv: 1 new, 0 already there"])
        #expect(s.imports.canRetry && s.imports.question == nil)
        await s.imports.importAndWait()
        #expect(!s.imports.canRetry)
        #expect(try await phone.ledger.importRecords().compactMap(\.fileName).sorted() == ["a.csv", "b.csv"])
    }

    // MARK: one judge

    enum Kind: CaseIterable { case table, bank, camt, mt940, archive, twice }

    /// What the window shows is what is stored: each payment's fields, which are new, their account, the layout and the home.
    @Test(arguments: Kind.allCases) func theWindowShowsWhatIsSaved(_ kind: Kind) async throws {
        let s = try await setup(home: nil)
        let file = switch kind {
        case .table: Q.open
        case .bank: Q.bank([("12,00", ""), ("13,00", "EUR")])
        case .camt: Q.camt([("A", nil), ("B", "SEK")])
        case .mt940: Q.mt940
        case .archive: ImportFile.zip([("a.xml", Q.camt([("A", nil), ("B", nil)]).data), ("b.xml", Q.camt([("A", nil), ("C", "SEK")]).data)])
        case .twice: Q.camt([("A", nil), ("A", nil), ("B", "SEK")])
        }
        await s.give([file])
        let window = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        await window.settled()
        let before = try await s.phone.export(), content = try #require(window.question?.content)
        #expect(before.payments.isEmpty)
        #expect(await window.yes())
        await s.imports.importAndWait()
        let result = try #require(s.imports.banner?.results.first)
        #expect(result.added == content.newCount && result.already == content.alreadyCount && result.accountID == content.account)
        #expect(result.added > 0)
        let shown = zip(content.payments, content.outcomes).filter { $0.1 == .new }.map(\.0)
        let stored = try await s.phone.ledger.payments().sorted { $0.sequence < $1.sequence }
        #expect(stored.map { [$0.externalId, $0.bookingDate, $0.amount, $0.currency, $0.text, $0.counterparty ?? ""] }
            == shown.map { [$0.externalId, $0.day, $0.amount, $0.currency, $0.description, $0.counterparty ?? ""] })
        #expect(try await s.phone.ledger.homeCurrency() == content.home)
        #expect(stored.allSatisfy { $0.account == content.account && $0.homeAtImport == content.home.code })

        // The same file once more: its window says that it is all there.
        await s.give([file])
        let again = s.imports.window(for: try #require(s.imports.question), phone: s.phone)
        await again.settled()
        let known = try #require(again.question?.content)
        #expect(known.newCount == 0 && known.outcomes.allSatisfy { $0 != .new })
        let ids = Set(stored.map(\.id))
        #expect(known.outcomes.allSatisfy { if case let .known(id) = $0 { ids.contains(id) } else { true } })
    }

    @Test func judgingChangesNothing() async throws {
        let s = try await setup()
        let attempt = ImportAttempt(file: Q.open), before = try await s.phone.export()
        guard case let .question(question) = try await s.phone.answer(for: attempt, with: ImportChoice(rows: "SEK"))
        else { throw EngineError.invalidAnswer("no question") }
        #expect(question.content?.openCurrency == "SEK" && question.content?.newCount == 2)
        #expect(try await s.phone.export() == before)
        #expect(try await s.phone.ledger.accounts().isEmpty)
    }

    /// An answer that was never confirmed doesn't save, and a file with nothing open needs none.
    @Test func onlyAYesSavesAFileThatAsks() async throws {
        let s = try await setup()
        let answered = ImportAttempt(file: Q.open, choice: ImportChoice(rows: "SEK"))
        let asked = try #require(try await s.phone.importFiles(attempts: [answered]).first)
        #expect(asked.question?.openCode == "SEK" && asked.change == nil)
        #expect(try await s.phone.ledger.payments().isEmpty)
        let plain = try #require(try await s.phone.importFiles([Q.bank([("2,00", "EUR")])]).first)
        #expect(!plain.asks && plain.added == 1)
    }

    @Test func everyChangeHasItsLine() {
        for (change, english, german) in [
            (ImportChange.home(T.dollars), "Aresium now adds up in USD. Please check this file again.",
             "Aresium rechnet jetzt in USD. Bitte prüfe diese Datei noch einmal."),
            (.restored, "A backup was restored in the meantime. Please check this file again.",
             "Inzwischen wurde ein Backup wiederhergestellt. Bitte prüfe diese Datei noch einmal."),
            (.columns, "The saved columns of this bank have changed. Please check this file again.",
             "Die gespeicherten Spalten dieser Bank haben sich geändert. Bitte prüfe diese Datei noch einmal."),
            (.payments, "Your stored payments have changed. Please check this file again.",
             "Deine gespeicherten Buchungen haben sich geändert. Bitte prüfe diese Datei noch einmal."),
            (.reading, "This file reads differently now. Please check it again.",
             "Diese Datei liest sich jetzt anders. Bitte prüfe sie noch einmal."),
        ] {
            #expect(ImportWording.changed(change, language: .english) == english)
            #expect(ImportWording.changed(change, language: .german) == german)
        }
    }
}
