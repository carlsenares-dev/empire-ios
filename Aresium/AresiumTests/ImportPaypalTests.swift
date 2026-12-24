import Foundation
import Testing
@testable import Aresium

/// PayPal's file beside what is stored, and what a store in pounds or dollars refuses. Where nothing may be written the whole
/// export is compared. Every file is made up; the full ones are read by the real engine.
@MainActor
@Suite(.serialized, .ownHomeCurrency)
struct ImportPaypalTests {
    private typealias T = HomeTest
    private typealias F = UkUsFiles

    private struct Desk {
        let phone: PhoneBackend
        let imports: ImportStore

        func give(_ file: ImportFile) async {
            imports.debugImport([file])
            await imports.importAndWait()
        }

        func window() async throws -> FileCheckModel {
            let window = imports.window(for: try #require(imports.question), phone: phone)
            await window.settled()
            return window
        }

        var result: PhoneImportResult? { imports.banner?.results.last }
    }

    /// `home`: what the store adds up in already; nil: nothing has decided it.
    private func desk(home: HomeCurrency? = T.pounds) async throws -> Desk {
        let phone = try await PhoneTest.backend(chosen: ["groceries"])
        if let home { _ = try await phone.setHomeCurrency(home) }
        return Desk(phone: phone, imports: ImportStore(dashboard: DashboardStore(phone: phone, showsCurrency: false),
                                                       background: PhoneActivity(), bannerScheduler: ImportTestTimer().schedule))
    }

    // MARK: whole or not at all

    enum Flaw: CaseIterable {
        case withoutID, notCompleted, twice

        var changes: [(String, String)] {
            switch self {
            case .withoutID: [("QZGBALEX00000001P", "")]
            case .notCompleted: [("\"Fiktiv Kiosk\",\"Express Checkout Payment\",\"Completed\"", "\"Fiktiv Kiosk\",\"Express Checkout Payment\",\"Pending\"")]
            case .twice: [("QZGBRADI00000001P", "QZGBFILM00000001P")]
            }
        }

        var refusal: ImportRefusal {
            switch self {
            case .withoutID: .withoutTransactionID(1)
            case .notCompleted: .notCompleted([.init(status: "Pending", count: 2)])
            case .twice: .transactionIDTwice(1)
            }
        }
    }

    /// In pounds, chosen or decided by this very file, nothing of it is kept: no payment, account or home currency.
    @Test(arguments: Flaw.allCases, [true, false]) func aFlawedFileIsRefusedWhole(_ flaw: Flaw, isNewStore: Bool) async throws {
        try await T.open("GB") {
            let desk = try await desk(home: isNewStore ? nil : T.pounds), before = try await desk.phone.export()
            await desk.give(try F.changed("paypal-gb.csv", flaw.changes))
            #expect(desk.result?.refusal == flaw.refusal && desk.imports.question == nil && desk.imports.canRetry)
            #expect(try await desk.phone.export() == before)
        }
    }

    @Test(arguments: Flaw.allCases) func inEurosAFlawedFileIsSavedAsBefore(_ flaw: Flaw) async throws {
        let desk = try await desk(home: .euro)
        await desk.give(try F.changed("paypal-gb.csv", flaw.changes))
        #expect(desk.imports.question == nil && desk.result?.failed == false)
        #expect((desk.result?.added ?? 0) > 20)
    }

    /// A bank's file with a booking nobody can read: its window says so, and saves nothing.
    @Test func aBankFileWithAnUnreadBookingIsRefused() async throws {
        let desk = try await desk(), before = try await desk.phone.export()
        await desk.give(try F.changed("monzo.csv", [(",-18.20,GBP,", ",?,GBP,")]))
        let window = try await desk.window()
        #expect(window.question?.refusal == .unreadBookings(1) && !window.canConfirm)
        #expect(window.question?.unread == 0, "the refusal has the number")
        #expect(window.problem == "1 booking in this file can’t be read, so its sums would be wrong. Nothing was imported. Download the file again.")
        #expect(await window.yes() == false)
        #expect(try await desk.phone.export() == before)
    }

    /// Any other store may import it without that booking: the window says how many would be missing, before the Yes and in the
    /// column check too. A file that is read whole says nothing.
    @Test(arguments: ["EUR", "CHF"]) func theWindowSaysHowManyBookingsCantBeRead(home: String) async throws {
        try await T.open("GB") {
            for (cell, unread) in [("?", 1), ("-18.20", 0)] {
                let desk = try await desk(home: try #require(HomeCurrency(home)))
                await desk.give(try F.changed("monzo.csv", [(",-18.20,GBP,", ",\(cell),GBP,")]))
                let window = try await desk.window()
                #expect(window.question?.unread == unread && window.canConfirm)
                while window.step != .columns { window.no() }
                await window.settled()
                #expect(window.columns?.question?.unread == unread)
                window.back()
                await window.settled()
                #expect(await window.yes())
                await desk.imports.importAndWait()
                #expect(desk.result?.added == 25 - unread && desk.result?.skippedBookedCount == unread)
            }
        }
        #expect(FileCheckWording.unread(1, language: .english) == "1 booking in this file can’t be read and would be missing.")
        #expect(FileCheckWording.unread(6, language: .german) == "6 Buchungen in dieser Datei sind nicht lesbar und würden fehlen.")
    }

    // MARK: kinds of payment nobody knows

    private static func unknownTypes() throws -> ImportFile {
        try F.changed("paypal-gb.csv", [("\"Payment Refund\"", "\"Quarz Bonus\"")])
    }

    @Test func unknownKindsOfPaymentAreShownFirst() async throws {
        let desk = try await desk(), before = try await desk.phone.export()
        await desk.give(try Self.unknownTypes())
        let window = try await desk.window()
        #expect(try await desk.phone.export() == before)
        let types = try #require(window.question?.unknownTypes)
        #expect(types.map { FileCheckWording.unknownType($0, home: T.pounds, language: .english) }.first == "Quarz Bonus: 2 payments, +28.50")
        #expect(types.count == 2 && types.last?.currency == "USD")
        #expect(await window.confirms())
        await desk.imports.importAndWait()
        #expect((desk.result?.added ?? 0) > 20 && desk.imports.question == nil)
    }

    /// The file needs no answer in euros. While it is read the store changes to pounds, where it does.
    @Test func aChangeToPoundsAsksAboutThem() async throws {
        let desk = try await desk(home: .euro), phone = desk.phone
        var changes = 1
        phone.beforeStore = { [unowned phone] in
            guard changes > 0 else { return }
            changes -= 1
            _ = try await phone.setHomeCurrency(T.pounds)
        }
        await desk.give(try Self.unknownTypes())
        #expect(try await phone.ledger.payments().isEmpty)
        let window = try await desk.window()
        #expect(window.question?.unknownTypes.count == 2)
        #expect(await window.confirms())
        await desk.imports.importAndWait()
        #expect((desk.result?.added ?? 0) > 20)
    }

    // MARK: PayPal's short file, stored before

    /// How an earlier import shows that it came from PayPal's short file.
    enum Trace: CaseIterable { case tables, rows, leftOut, duplicates, swappedDays }

    private static let shortHeadings = ["Date", "Time", "Time zone", "Name", "Type", "Status", "Currency", "Amount", "Receipt ID", "Balance"]

    private static func short(_ days: [String], keepsTables: Bool = true, hasRows: Bool = true) -> BankFile {
        let raw = JSONValue.object(Dictionary(uniqueKeysWithValues: shortHeadings.map { ($0, .string("x")) }))
        let rows = days.enumerated().map { index, day in
            var row = T.row("short-\(day)-\(index)", day: day, amount: "-9.99")
            if hasRows { row.raw = raw }
            return row
        }
        return BankFile(format: "csv", transactions: rows, tables: keepsTables ? [FileTable(header: shortHeadings, separator: ",")] : nil)
    }

    /// Each import that holds such payments of the file's days is named, under every home, and nothing is written. Once they
    /// are deleted, Retry saves the file.
    @Test(arguments: Trace.allCases, ["EUR", "GBP"]) func aStoredShortFileStopsTheFullOne(_ trace: Trace, home: String) async throws {
        let desk = try await desk(home: HomeCurrency(home)), ledger = desk.phone.ledger
        let days = trace == .swappedDays ? ["2026-01-10"] : ["2026-09-20", "2026-09-25"]
        try await ledger.add(Self.short(days, keepsTables: trace != .rows), account: T.account, fileName: "short.csv")
        if trace == .duplicates { try await ledger.add(Self.short(days), account: T.account, fileName: "again.csv") }
        if trace == .leftOut {
            _ = try await ledger.setImportLeftOut(try #require(try await ledger.importRecords().first).id, to: true)
        }
        let before = try await desk.phone.export()
        await desk.give(try F.file("paypal-gb.csv"))
        guard case let .shortFileStored(conflict)? = desk.result?.refusal else { Issue.record("not refused"); return }
        #expect(conflict.imports.map(\.name) == (trace == .duplicates ? ["short.csv", "again.csv"] : ["short.csv"]))
        #expect(conflict.firstDay == days.first && conflict.lastDay == days.last && conflict.loss.payments == days.count)
        #expect(try await desk.phone.export() == before)

        for item in conflict.imports {
            try await desk.phone.deleteImport(item.id, plan: try await desk.phone.deletionPlan(item.id))
        }
        await desk.imports.importAndWait()
        #expect(!desk.imports.canRetry && (desk.result?.added ?? 0) > 20)
    }

    /// Short files before and after the file's days don't stand in its way.
    @Test func eachStoredPeriodCountsByItself() async throws {
        let desk = try await desk()
        try await desk.phone.ledger.add(Self.short(["2026-05-20", "2026-05-25"]), account: T.account, fileName: "before.csv")
        try await desk.phone.ledger.add(Self.short(["2026-12-20"]), account: T.account, fileName: "after.csv")
        await desk.give(try F.file("paypal-gb.csv"))
        #expect(desk.result?.failed == false && (desk.result?.added ?? 0) > 20 && desk.result?.untoldImports.isEmpty == true)
    }

    /// Nobody can tell which file an old import came from: the file is saved, and its result says so.
    @Test func anImportOfUnknownHeadingsGetsALine() async throws {
        let desk = try await desk()
        try await desk.phone.ledger.add(Self.short(["2026-09-20"], keepsTables: false, hasRows: false), account: T.account, fileName: "old.csv")
        await desk.give(try F.file("paypal-gb.csv"))
        #expect(desk.result?.failed == false && desk.result?.untoldImports.map(\.name) == ["old.csv"])
        #expect(desk.imports.banner?.untold(language: .english)
            == "If one of these earlier imports came from PayPal, its payments count twice: old.csv.")
    }

    /// A month that shows the order of its dates says nothing about the rest of the year: no line either where nobody can tell
    /// which file it came from.
    @Test(arguments: [true, false]) func aWholeMonthIsNoOtherMonth(isShort: Bool) async throws {
        let desk = try await desk(), may = (1...31).map { String(format: "2026-05-%02d", $0) }
        try await desk.phone.ledger.add(Self.short(may, keepsTables: isShort, hasRows: isShort), account: T.account, fileName: "may.csv")
        await desk.give(try F.file("paypal-gb.csv"))
        #expect(desk.result?.failed == false && (desk.result?.added ?? 0) > 20 && desk.result?.untoldImports.isEmpty == true)
    }

    /// Where day and month may have been swapped when the import was read, nobody can tell which days it is from: the refusal
    /// names both periods.
    @Test func bothPeriodsAreToBeDownloaded() async throws {
        for (days, other) in [(["2026-01-09", "2026-01-10"], "2026-09-01"..."2026-10-01"), (["2026-09-09", "2026-09-20"], nil)] {
            let desk = try await desk()
            try await desk.phone.ledger.add(Self.short(days), account: T.account, fileName: "short.csv")
            await desk.give(try F.file("paypal-gb.csv"))
            guard case let .shortFileStored(conflict)? = desk.result?.refusal else { Issue.record("not refused"); return }
            #expect(conflict.swappedDays == other)
            for (language, both, one) in [
                (AppLanguage.english, "Then import PayPal’s full file for %@ and, if day and month were swapped, for %@.", "Then import PayPal’s full file for %@."),
                (.german, "Importiere dann die vollständige Datei von PayPal für %@ und, falls Tag und Monat vertauscht waren, für %@.",
                 "Importiere dann die vollständige Datei von PayPal für %@."),
            ] {
                let words = ImportWording.refused(.shortFileStored(conflict), language: language)
                let period = ImportWording.period(days[0], days[1], language: language)
                let swapped = other.map { ImportWording.period($0.lowerBound, $0.upperBound, language: language) }
                #expect(words.hasSuffix(swapped.map { String(format: both, period, $0) } ?? String(format: one, period)), "\(words)")
            }
        }
    }

    // MARK: the same payment, stored otherwise

    /// The dates of the first file were read the wrong way round: the refusal of the whole one names the days it is really from, too.
    @Test func aWrongAnswerNamesTheRightDays() async throws {
        try await T.open("GB") {
            let desk = try await desk()
            await desk.give(try F.paypalReadingBothWays())
            let window = try await desk.window()
            window.no()
            #expect(await window.confirms())
            await desk.imports.importAndWait()
            await desk.give(try F.file("paypal-gb.csv"))
            guard case let .storedOtherwise(_, conflict)? = desk.result?.refusal else { Issue.record("not refused"); return }
            #expect(conflict.firstDay == "2026-08-09" && conflict.lastDay == "2026-08-10")
            #expect(conflict.swappedDays == "2026-09-08"..."2026-10-08")
        }
    }

    /// Every import that supplied the stored payments is named, with what deleting them loses.
    @Test(arguments: [("-9.99", "-8.99"), ("08/09/2026", "09/09/2026")])
    func aPaymentStoredOtherwiseStopsTheFile(old: String, new: String) async throws {
        let desk = try await desk()
        await desk.give(try F.file("paypal-gb.csv"))
        await desk.give(ImportFile(name: "again.csv", data: try F.file("paypal-gb.csv").data))
        #expect(desk.result?.added == 0)
        let film = try #require(try await desk.phone.ledger.payments().first { $0.externalId == "QZGBFILM00000001P" })
        _ = try await desk.phone.switchCategory(id: film.id, to: "Groceries")
        let before = try await desk.phone.export()

        await desk.give(try F.changed("paypal-gb.csv", [("\"\(old)\"", "\"\(new)\"")]))
        guard case let .storedOtherwise(count, conflict)? = desk.result?.refusal else { Issue.record("not refused"); return }
        #expect(count > 0 && conflict.imports.map(\.name) == ["paypal-gb.csv", "again.csv"] && conflict.loss.categories == 1)
        #expect(try await desk.phone.export() == before)
        // Euros keep the stored payment, as ever.
        _ = try await desk.phone.setHomeCurrency(.euro)
        await desk.imports.importAndWait()
        #expect(!desk.imports.canRetry && desk.result?.added == 0)
        #expect(try await desk.phone.ledger.payments().first { $0.externalId == "QZGBFILM00000001P" }?.amount == film.amount)
    }

    // MARK: dates that read both ways

    @Test(arguments: [("GB", DateOrder.dmy), ("US", .mdy), ("DE", .mdy)])
    func openDatesAreAskedAbout(region: String, first: DateOrder) async throws {
        let days = [DateOrder.dmy: ["2026-09-08", "2026-10-08"], .mdy: ["2026-08-09", "2026-08-10"]]
        let second: DateOrder = first == .dmy ? .mdy : .dmy
        try await T.open(region) {
            let desk = try await desk(home: nil), before = try await desk.phone.export()
            await desk.give(try F.paypalReadingBothWays())
            let window = try await desk.window()
            #expect(window.dateReading?.order == first && window.count == 2 && window.number == 1)
            #expect(window.dateReading?.firstDay == days[first]?.first && window.dateReading?.lastDay == days[first]?.last)
            #expect(window.canConfirm && window.canSayNo && !window.canGoBack)
            window.no()
            await window.settled()
            #expect(window.dateReading?.order == second && window.canConfirm && !window.canSayNo && window.canGoBack)
            window.no()
            #expect(window.columns == nil && window.dateReading?.order == second)
            #expect(try await desk.phone.export() == before)
            if region == "GB" { window.back() }
            #expect(await window.confirms())
            await desk.imports.importAndWait()
            #expect(desk.imports.question == nil && desk.result?.failed == false)
            #expect(Set(try await desk.phone.ledger.payments().map { String($0.bookingDate.prefix(10)) }) == Set(days[region == "GB" ? first : second] ?? []))
            #expect(try await desk.phone.ledger.layouts().isEmpty)
            #expect(try await desk.phone.ledger.homeCurrency() == T.pounds)
        }
    }

    @Test func theWindowShowsTheDatesAsWritten() async throws {
        try await T.open("GB") {
            let desk = try await desk()
            await desk.give(try F.paypalReadingBothWays())
            let window = try await desk.window()
            let payment = try #require(window.payments.first)
            #expect(payment.writtenDate == "08/09/2026")
            let row = PreviewPayment(payment, written: payment.writtenDate, language: .english)
            #expect(row.date.hasPrefix("08/09/2026 → 8") && row.date.contains("Sep"))
            #expect(FileCheckWording.days(try #require(window.dateReading), language: .english).contains("Oct"))
        }
    }

    /// Only one of the two readings runs into the stored short file: it can't be confirmed, the other one can.
    @Test func aReadingThatIsRefusedSaysWhy() async throws {
        try await T.open("GB") {
            let desk = try await desk()
            try await desk.phone.ledger.add(Self.short(["2026-09-20"]), account: T.account, fileName: "short.csv")
            await desk.give(try F.paypalReadingBothWays())
            let window = try await desk.window()
            guard case .shortFileStored? = window.question?.refusal else { Issue.record("not refused"); return }
            #expect(window.problem != nil && !window.canConfirm)
            window.no()
            #expect(await window.confirms())
            await desk.imports.importAndWait()
            #expect((desk.result?.added ?? 0) > 5)
        }
    }

    /// The store changes after the Yes: the window comes back with both ways, the answer first.
    @Test func anAnswerAboutTheDatesIsAskedAgainAfterAChange() async throws {
        try await T.open("GB") {
            let desk = try await desk()
            await desk.give(try F.paypalReadingBothWays())
            let window = try await desk.window()
            window.no()
            await window.settled()
            _ = try await desk.phone.setHomeCurrency(T.dollars)
            let before = try await desk.phone.export()
            #expect(await window.yes())
            await desk.imports.importAndWait()
            #expect(try await desk.phone.export() == before)
            let again = try await desk.window()
            #expect(again.whatChanged == "Aresium now adds up in USD. Please check this file again.")
            #expect(again.dateReading?.order == .mdy && again.count == 2)
            #expect(await again.confirms())
            await desk.imports.importAndWait()
            #expect(try await desk.phone.ledger.payments().contains { $0.bookingDate.hasPrefix("2026-08-09") })
        }
    }

    // MARK: words

    @Test func aRefusalSaysWhatToDo() {
        let conflict = StoredConflict(imports: [.init(id: UUID(), name: "short.csv", importedAt: .now, firstDay: "2026-09-01", lastDay: "2026-10-31"),
                                                .init(id: UUID(), name: nil, importedAt: .now, firstDay: "2026-11-02", lastDay: "2026-11-02")],
                                      loss: .init(payments: 9, categories: 1, names: 2))
        let english = ImportWording.refused(.shortFileStored(conflict), language: .english)
        #expect(english.hasPrefix("PayPal payments from these days are stored already, from PayPal’s short file. They would count twice, so nothing was imported. Delete these imports first: “short.csv” ("))
        #expect(english.hasSuffix("Deleting loses 1 category you chose and 2 names you gave."))
        let german = ImportWording.refused(.storedOtherwise(1, conflict), language: .german)
        #expect(german.hasPrefix("1 Buchung in dieser PayPal-Datei ist mit einem anderen Tag oder Betrag gespeichert. Es wurde nichts importiert. Lösche zuerst diese Importe: „short.csv“ ("))
        #expect(german.hasSuffix("Beim Löschen verloren gehen: 1 von dir gewählte Kategorie und 2 von dir vergebene Namen."))
        #expect(ImportWording.refused(.notCompleted([.init(status: "Pending", count: 2)]), language: .english)
            == "PayPal hasn’t completed every payment in this file (Pending: 2). Nothing was imported. Download it again once they are completed.")
    }
}
