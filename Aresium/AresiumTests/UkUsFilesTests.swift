import Foundation
import Testing
@testable import Aresium

/// The UK and US bank files and PayPal's own, through the real engine. What each reads as is the engine's own recorded
/// answer (`<file>.read.json`); the sums are counted from the files' rows, never taken from the app.
@MainActor
@Suite(.ownHomeCurrency)
struct UkUsFilesTests {
    private typealias F = UkUsFiles
    private typealias T = HomeTest

    // MARK: the engine's answers

    private static func answer(_ name: String) throws -> Data { try F.file(name + ".read.json").data }

    /// JSON without its nulls: Swift leaves an empty value out.
    private static func withoutNulls(_ value: Any) -> Any {
        switch value {
        case let object as [String: Any]: object.filter { !($0.value is NSNull) }.mapValues(withoutNulls)
        case let list as [Any]: list.map(withoutNulls)
        default: value
        }
    }

    /// Whether what the app has of the file is all of the answer: written out again, nothing is missing or other.
    private func expect(_ read: BankFile, is name: String) throws {
        let kept = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(read)) as? [String: Any])
        let answer = try #require(JSONSerialization.jsonObject(with: Self.answer(name)) as? [String: Any])
        let whole = try #require(Self.withoutNulls(answer) as? [String: Any])
        for key in Set(kept.keys).union(whole.keys).sorted() {
            #expect(kept[key] as? NSObject == whole[key] as? NSObject, "\(name): \(key)")
        }
    }

    private struct Refused: Decodable {
        struct Problem: Decodable {
            let code: String, message: String
            var details: RefusalDetails?
        }
        let error: Problem
    }

    private func expect(_ refusal: EngineError, is name: String) throws {
        let problem = try JSONDecoder().decode(Refused.self, from: Self.answer(name)).error
        #expect(problem.details?.reason != .unknown)
        #expect(refusal == .bankFile(code: problem.code, message: problem.message, details: problem.details), "\(name)")
    }

    @Test(arguments: F.banks + F.paypal) func everyFileReadsAsTheEngineRecorded(name: String) async throws {
        try expect(try await F.read(F.file(name), with: PhoneTest.engine()), is: name)
    }

    @Test(arguments: F.shortPaypal) func everyShortPaypalFileIsRefused(name: String) async throws {
        try expect(try await F.refusal(of: F.file(name), by: PhoneTest.engine()), is: name)
    }

    @Test func zipAndExcelFilesReadAsTheEngineRecorded() async throws {
        let engine = try PhoneTest.engine()
        func zip(_ members: [String], _ name: String) throws -> ImportFile {
            .zip(try members.map { (name: $0, data: try F.file($0).data) }, name: name)
        }
        try expect(try await F.read(zip(["paypal-gb.csv", "paypal-gb.2.csv"], "paypal-both.zip"), with: engine), is: "paypal-both.zip")
        for file in [
            try zip(["monzo.csv", "paypal-gb.csv"], "paypal-and-bank.zip"),
            try zip(["paypal-gb.csv", "paypal-gb-short.csv"], "paypal-short.zip"),
            .zip([(name: "paypal-activity-en.csv", data: try F.paypalReadingBothWays().data)], name: "paypal-open-dates.zip"),
            .workbook([try F.cells("paypal-gb-short.csv")], name: "paypal-short.xlsx"),
            .workbook([try F.cells("chase.csv"), try F.cells("chase-card.csv")], name: "two-tables.xlsx"),
        ] { try expect(try await F.refusal(of: file, by: engine), is: file.name) }

        // A bank's table reads the same out of a ZIP, which gives its payments by day, and out of an Excel file.
        func rows(of read: BankFile) -> [String] {
            read.transactions.map { "\($0.day) \($0.amount) \($0.currency) \($0.description)" }.sorted()
        }
        let table = try await F.read(F.file("lloyds.csv"), with: engine)
        for file in [try zip(["lloyds.csv"], "lloyds.zip"), .workbook([try F.cells("lloyds.csv")], name: "lloyds.xlsx")] {
            let read = try await F.read(file, with: engine)
            #expect(rows(of: read) == rows(of: table), "\(file.name)")
            #expect(read.transactions.count == 25 && read.tables?.count == 1, "\(file.name)")
        }
    }

    // MARK: sums

    /// Money in, money out and the number of payments, added up from the rows of each file.
    private nonisolated static let sums: [String: [String: (String, String, Int)]] = [
        "monzo.csv": ["2026-09 GBP": ("1250.49", "2213.63", 11), "2026-10 GBP": ("1309.70", "826.49", 14)],
        "monzo.2.csv": ["2026-10 GBP": ("1294.70", "256.45", 8), "2026-11 GBP": ("0", "595.63", 6)],
        "lloyds.csv": ["2026-09 GBP": ("2395.00", "1154.98", 12), "2026-10 GBP": ("2365.00", "1623.24", 13)],
        "lloyds.2.csv": ["2026-10 GBP": ("2350.00", "61.95", 7), "2026-11 GBP": ("0.42", "1068.89", 6)],
        "barclays-uk.csv": ["2026-09 GBP": ("1380.00", "744.15", 8), "2026-10 GBP": ("1400.00", "734.84", 9)],
        "barclays-uk.whole.csv": ["2026-09 GBP": ("1380.00", "744.15", 8), "2026-10 GBP": ("1400.00", "734.84", 9)],
        "uk-month-names.csv": ["2026-09 GBP": ("1580.00", "844.26", 6), "2026-10 GBP": ("1604.99", "796.29", 7),
                               "2026-11 GBP": ("0", "752.15", 2)],
        "paypal-gb.csv": ["2026-09 GBP": ("1399.47", "1372.62", 14), "2026-10 GBP": ("56.57", "48.97", 11),
                          "2026-09 USD": ("25.00", "25.00", 2), "2026-10 USD": ("25.00", "25.00", 2)],
        "paypal-gb.2.csv": ["2026-10 GBP": ("19.60", "12.00", 3), "2026-11 GBP": ("20.47", "20.47", 6),
                            "2026-10 USD": ("25.00", "25.00", 2)],
        "chase.csv": ["2026-09 USD": ("2570.00", "2365.84", 11), "2026-10 USD": ("7369.50", "2493.43", 14)],
        "chase.2.csv": ["2026-10 USD": ("2450.00", "396.35", 6), "2026-11 USD": ("2450.00", "1803.73", 5)],
        "chase-card.csv": ["2026-09 USD": ("420.00", "1453.24", 6), "2026-10 USD": ("330.25", "269.29", 8)],
        "bofa.csv": ["2026-09 USD": ("1875.00", "1562.92", 8), "2026-10 USD": ("4062.30", "1445.94", 10)],
        "bofa.2.csv": ["2026-10 USD": ("1875.00", "84.80", 4), "2026-11 USD": ("1875.00", "1296.94", 4)],
        "paypal-us.csv": ["2026-09 USD": ("1302.97", "1302.97", 12), "2026-10 USD": ("22.97", "22.97", 6)],
    ]

    @Test(arguments: F.banks + F.paypal) func everyFileAddsUpToItsRows(name: String) async throws {
        let read = try await F.read(F.file(name), with: PhoneTest.engine())
        let expected = try #require(Self.sums[name])
        let months = Dictionary(grouping: read.transactions) { "\($0.day.prefix(7)) \($0.currency)" }
        #expect(Set(months.keys) == Set(expected.keys))
        for (month, rows) in months {
            let amounts = try rows.map { try #require(Decimal(string: $0.amount)) }
            let income = amounts.filter { $0 > 0 }.reduce(0, +), spending = -amounts.filter { $0 < 0 }.reduce(0, +)
            let sum = try #require(expected[month])
            #expect(income == Decimal(string: sum.0) && spending == Decimal(string: sum.1) && rows.count == sum.2, "\(name) \(month)")
        }
    }

    /// The two stores of the README, each bank in an account of its own: income, spending and the payments counted in them.
    @Test(arguments: [
        ("GB", ["monzo.csv", "monzo.2.csv", "lloyds.csv", "paypal-gb.csv"],
         ["2026-09": [3692.49, 3293.25, 25], "2026-10": [3660.80, 2482.72, 32], "2026-11": [0, 595.63, 6]]),
        ("US", ["chase.csv", "chase.2.csv", "bofa.csv", "paypal-us.csv"],
         ["2026-09": [4445.00, 5112.75, 21], "2026-10": [11431.80, 3943.36, 25], "2026-11": [2450.00, 1803.73, 5]]),
    ])
    func theFilesOfOneStoreCountEveryPaymentOnce(region: String, files: [String], expected: [String: [Double]]) async throws {
        try await T.open(region) {
            let phone = try await PhoneCountingTests.backend()
            phone.today = { "2026-12-31" }
            for name in files {
                let read = try await F.read(F.file(name), with: phone.engine)
                let bank = String(name.prefix { $0 != "." })
                let account = read.format == "paypal" ? AccountKey.account(for: read) : LedgerAccount(id: "bank:" + bank, name: bank)
                _ = try await phone.ledger.add(read, account: account, fileName: name)
            }
            #expect(try await phone.ledger.homeCurrency() == HomeCurrency(region == "GB" ? "GBP" : "USD"))
            _ = try await phone.sort()
            let dashboard = try await phone.dashboard(language: .english)
            let own = try #require(try await phone.engine.catalog().category(CategoryCatalog.ownTransfers)?.name(in: .english))
            let counted = dashboard.transactions.filter { !$0.isForeignCurrency && $0.categoryName != own && $0.paypalTopUp != true }
            var months: [String: [Double]] = [:]
            for (index, month) in dashboard.months.enumerated() {
                let count = counted.count { $0.month == month.key }
                let numbers = [dashboard.overview.income[index], dashboard.overview.expense[index]].map { ($0 * 100).rounded() / 100 }
                if count > 0 || numbers != [0, 0] { months[month.key] = numbers + [Double(count)] }
            }
            #expect(months == expected)
        }
    }

    // MARK: what PayPal's file says about itself

    @Test func paypalsFileNamesTheRowsItCantPlace() async throws {
        let engine = try PhoneTest.engine()
        #expect(try await F.read(F.file("paypal-gb.csv"), with: engine).paypalRows == nil)
        let file = try F.changed("paypal-gb.csv", [
            ("\"Payment Refund\"", "\"Quarz Bonus\""),
            ("\"Fiktiv Kiosk\",\"Express Checkout Payment\",\"Completed\"", "\"Fiktiv Kiosk\",\"Express Checkout Payment\",\"Pending\""),
            ("QZGBALEX00000001P", ""),
        ])
        let read = try await F.read(file, with: engine)
        // Three refunds: 12.00 and 16.50 in pounds, 25.00 in dollars.
        #expect(read.paypalRows == PaypalRowReport(
            withoutId: 1, notCompleted: [.init(status: "Pending", count: 2)],
            unknownTypes: [.init(type: "Quarz Bonus", currency: "GBP", count: 2, total: "28.50"),
                           .init(type: "Quarz Bonus", currency: "USD", count: 1, total: "25.00")]))
        #expect(read.transactions.count == 28, "they count as payments, but for the one without a code")
    }

    @Test func datesThatReadBothWaysTakeTheAnswer() async throws {
        let engine = try PhoneTest.engine(), file = try F.paypalReadingBothWays()
        for (answer, order, from, days) in [
            (nil, .mdy, .default, ["2026-08-09", "2026-08-10"]), (.dmy, .dmy, .answer, ["2026-09-08", "2026-10-08"]),
            (.mdy, .mdy, .answer, ["2026-08-09", "2026-08-10"]),
        ] as [(DateOrder?, DateOrder, BankFile.DateOrderSource, [String])] {
            let read = try await F.read(file, with: engine, dateOrder: answer)
            #expect(read.dateOrder == order && read.dateOrderFrom == from)
            #expect(Set(read.transactions.map(\.day)) == Set(days))
        }
        // The file's own dates win over an answer.
        let clear = try await F.read(F.file("paypal-gb.csv"), with: engine, dateOrder: .mdy)
        #expect(clear.dateOrder == .dmy && clear.dateOrderFrom == .file)
    }

    @Test func aShortLayoutIsToldByItsHeadings() async throws {
        let engine = try PhoneTest.engine()
        for name in F.shortPaypal { #expect(try await engine.isPaypalShortLayout(#require(F.cells(name).first)), "\(name)") }
        for name in F.paypal + ["monzo.csv", "chase.csv"] {
            #expect(try await !engine.isPaypalShortLayout(#require(F.cells(name).first)), "\(name)")
        }
    }

    // MARK: rows left out

    @Test func aBookingThatCantBeReadIsCounted() async throws {
        try await T.open("GB") {
            let phone = try await PhoneTest.backend()
            _ = try await phone.setHomeCurrency(.euro)
            let file = try F.changed("monzo.csv", [(",-18.20,GBP,", ",?,GBP,")])
            let layout = try #require(try await phone.importFiles([file]).first?.readings.first?.layout)
            let saved = try #require(try await phone.importFiles(attempts: [
                try await phone.confirming(ImportAttempt(file: file, choice: ImportChoice(layout: layout)))]).first)
            #expect(saved.added == 24 && saved.skippedBookedCount == 1 && !saved.failed)
        }
    }

    // MARK: refusals

    /// As a person sees them, from the files themselves. `row` counts as a spreadsheet does.
    @Test func aRefusedFileSaysWhatToDo() async throws {
        let engine = try PhoneTest.engine()
        let short = "This is PayPal’s short file, without transaction IDs or net amounts. Get the full one as CSV: “How do I get my file?” → PayPal."
        let date = "The date in row 12 (“Date”) can’t be read or doesn’t fit the others. Nothing was imported. Download the file from PayPal again."
        for (file, english, german) in [
            (try F.file("paypal-us-short.csv"), short,
             "Das ist PayPals kurze Datei, ohne Transaktionscodes oder Nettobeträge. Hol dir die vollständige als CSV: „Wie komme ich an meine Datei?“ → PayPal."),
            (try F.changed("paypal-gb.csv", [("\"16/09/2026\"", "\"45/09/2026\"")]), date,
             "Das Datum in Zeile 12 („Date“) ist nicht lesbar oder passt nicht zu den anderen. Nichts wurde importiert. Lade die Datei bei PayPal neu herunter."),
            (try F.changed("paypal-gb.csv", [("\"16/09/2026\"", "\"09/16/2026\"")]), date,
             "Das Datum in Zeile 12 („Date“) ist nicht lesbar oder passt nicht zu den anderen. Nichts wurde importiert. Lade die Datei bei PayPal neu herunter."),
            (try F.changed("paypal-gb.csv", [("\"-16.50\",\"0.00\",\"-16.50\"", "\"x\",\"0.00\",\"x\"")]),
             "The amount in row 18 (“Net”) can’t be read. Nothing was imported. Download the file from PayPal again.",
             "Der Betrag in Zeile 18 („Net“) ist nicht lesbar. Nichts wurde importiert. Lade die Datei bei PayPal neu herunter."),
        ] {
            let refusal = try await F.refusal(of: file, by: engine)
            #expect(refusal.description(language: .english) == english)
            #expect(refusal.description(language: .german) == german)
        }
        // The row is the one the file has it in.
        #expect(try F.cells("paypal-gb.csv")[11].first == "16/09/2026" && F.cells("paypal-gb.csv")[17].contains("-16.50"))
    }

    /// Through the import, a ZIP's refusal names its file.
    @Test func aRefusedArchiveIsAFailedImport() async throws {
        let phone = try await PhoneTest.backend()
        let archive = ImportFile.zip([(name: "one.csv", data: try F.file("paypal-gb.csv").data),
                                      (name: "two.csv", data: try F.file("paypal-gb-short.csv").data)])
        let result = try #require(try await phone.importFiles([archive]).first)
        #expect(result.failed && result.added == 0)
        #expect(result.displayMessage(language: .english).contains("two.csv: This is PayPal’s short file"))
        #expect(try await phone.ledger.payments().isEmpty)
    }

    // MARK: "31 Dec 2026"

    @Test func aMonthsNameIsOneOfTheDateFormats() async throws {
        try await T.open("GB") {
            let phone = try await PhoneTest.backend(), file = try F.file("uk-month-names.csv")
            let asked = try #require(try await phone.importFiles([file]).first)
            var draft = LayoutDraft(guess: try #require(asked.layoutGuess))
            #expect(draft.dateFormat == "DD MMM YYYY" && LayoutDraft.dateFormats.contains(draft.dateFormat))
            draft.dateFormat = "DD/MM/YYYY"
            draft.set(.date, for: try #require(draft.columns(of: .date).first))
            #expect(draft.dateFormat == "DD MMM YYYY", "the date column brings its format")
            let layout = try #require(draft.layout)
            let saved = try #require(try await phone.importFiles(attempts: [
                try await phone.confirming(ImportAttempt(file: file, choice: ImportChoice(layout: layout)))]).first)
            #expect(saved.added == 15 && !saved.failed)
            #expect(try await phone.ledger.payments().contains { $0.bookingDate == "2026-11-13" })
        }
    }
}
