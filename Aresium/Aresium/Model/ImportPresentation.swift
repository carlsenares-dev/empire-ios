import Foundation
import Observation

nonisolated struct ImportNames: Sendable {
    let timeZone: TimeZone
    /// The days (their start) on which more than one import came in.
    private let sharedDays: Set<Date>
    /// The imports after the first in their minute: 2, 3, …
    private let numbers: [UUID: Int]
    /// The file names that more than one import has.
    private let sharedFiles: Set<String>

    init(_ records: [LedgerImport], timeZone: TimeZone = .current) {
        self.timeZone = timeZone
        let calendar = ImportPresentation.calendar(in: timeZone)
        // In the order they came in; two at the very same instant (not seen) in the order of their ids, so every screen
        // numbers them alike.
        let imports = records.filter { !$0.earlier }
            .sorted { ($0.importedAt, $0.id.uuidString) < ($1.importedAt, $1.id.uuidString) }
        var perDay: [Date: Int] = [:]
        var perMinute: [DateComponents: Int] = [:]
        var numbers: [UUID: Int] = [:]
        var perFile: [String: Int] = [:]
        for record in imports {
            if let file = record.fileName { perFile[file, default: 0] += 1 }
            perDay[calendar.startOfDay(for: record.importedAt), default: 0] += 1
            // A name shows the day and, where the day is shared, the minute: the same minute is the same name (also in
            // the hour that repeats when the clocks go back).
            let minute = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: record.importedAt)
            let count = perMinute[minute, default: 0] + 1
            perMinute[minute] = count
            if count > 1 { numbers[record.id] = count }
        }
        sharedDays = Set(perDay.filter { $0.value > 1 }.keys)
        self.numbers = numbers
        sharedFiles = Set(perFile.filter { $0.value > 1 }.keys)
    }

    /// The import by its file's name; its own name where another import's file is called the same.
    func file(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        record.fileName.flatMap { sharedFiles.contains($0) ? nil : $0 } ?? title(record, language: language)
    }

    func title(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        if record.earlier { return language.string("Earlier imports") }
        let (day, time, number) = parts(record, language: language)
        guard let time else { return language.string("Import \(day)") }
        let name = language.string("Import \(day), \(time)")
        return number.map { "\(name)\u{00A0}(\($0))" } ?? name    // the number stays with the time
    }

    /// Where a payment came from, as a sentence: "From the import of 14 Nov 2025", with the minute where more than one
    /// import came in that day ("…, 17:52"), and where more than one came in that minute, which of them it was ("From
    /// the 2nd import at 17:52 on 14 Nov 2025", the import its name numbers "(2)").
    func source(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        if record.earlier { return language.string("From earlier imports") }
        let (day, time, number) = parts(record, language: language)
        guard let time else { return language.string("From the import of \(day)") }
        guard let number else { return language.string("From the import of \(day), \(time)") }
        return language.string("From the \(Self.ordinal(number, language: language)) import at \(time) on \(day)")
    }

    /// An import's day; the minute where the day is shared; its number where the minute is too (2, 3, …).
    private func parts(_ record: LedgerImport, language: AppLanguage) -> (day: String, time: String?, number: Int?) {
        let style = ImportPresentation.dateStyle(language: language, timeZone: timeZone)
        let day = DayWording.unbroken(record.importedAt.formatted(style.day().month(.abbreviated).year()))
        let calendar = ImportPresentation.calendar(in: timeZone)
        guard sharedDays.contains(calendar.startOfDay(for: record.importedAt)) else { return (day, nil, nil) }
        return (day, record.importedAt.formatted(style.hour().minute()), numbers[record.id])
    }

    /// "2nd", "2.".
    private static func ordinal(_ number: Int, language: AppLanguage) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        formatter.locale = language.locale
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)."
    }
}

nonisolated enum ImportPresentation {
    fileprivate static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    fileprivate static func dateStyle(language: AppLanguage, timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: language.locale, calendar: calendar(in: timeZone), timeZone: timeZone)
    }

    static func date(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        let style = dateStyle(language: language, timeZone: .current)
        return DayWording.unbroken(record.importedAt.formatted(style.day().month(.abbreviated).year()),
                                   in: record.importedAt.formatted(style.day().month(.abbreviated).year().hour().minute()))
    }

    /// When the file came in, with its exact time (an import's page).
    static func imported(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        language.string("Imported \(date(record, language: language))")
    }

    static func range(_ entry: ImportListEntry, language: AppLanguage = .current) -> String? {
        guard let first = entry.firstDay.flatMap({ ReceiptDay.date($0) }) else { return nil }
        let calendar = ReceiptDay.calendar
        guard let last = entry.lastDay.flatMap({ ReceiptDay.date($0) }), !calendar.isDate(first, inSameDayAs: last),
              first < last
        else {
            let day = first.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: language.locale,
                                                       calendar: calendar, timeZone: calendar.timeZone)
                .day().month(.abbreviated).year())
            return DayWording.unbroken(day)
        }
        let days = (first..<last).formatted(Date.IntervalFormatStyle(locale: language.locale, calendar: calendar,
                                                                     timeZone: calendar.timeZone)
            .day().month(.abbreviated).year())
        return DayWording.unbroken(days)
    }

    static func place(_ entry: ImportListEntry, language: AppLanguage = .current) -> String {
        [entry.accountName, range(entry, language: language)].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    /// What the file brought when it was imported (never changes): "23 new, 12 already there, 1 marked at import".
    static func counts(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        let counts = language.string("\(record.newCount) new, \(record.alreadyCount) already there")
        guard record.markedCount > 0 else { return counts }
        return counts + ", " + language.string("\(record.markedCount) marked at import")
    }

    /// The same in the list of imports, with how many stayed out because another account has them. The import's page says
    /// that in a line for each such account.
    static func listCounts(_ record: LedgerImport, language: AppLanguage = .current) -> String {
        let counts = counts(record, language: language), leftOut = (record.leftOutPayments ?? []).reduce(0) { $0 + $1.count }
        return leftOut == 0 ? counts : counts + ", " + language.string("\(leftOut) left out")
    }

    static func transition(_ entry: ImportListEntry, language: AppLanguage = .current) -> String {
        let moving = entry.transitionCount, all = entry.memberCount
        if all == 0 { return language.string("It has no payments.") }
        if entry.record.isLeftOut {
            if moving == 0 { return language.string("Its payments count already: other imports have them too.") }
            if moving < all {
                return language.string("Taking it back in brings \(moving) of its \(all) payments back into the numbers. Other imports already count the rest.")
            }
            return all == 1 ? language.string("Taking it back in brings its payment back into the numbers.")
                : language.string("Taking it back in brings all \(all) of its payments back into the numbers.")
        }
        if moving == 0 { return language.string("Its payments stay in the numbers when it is left out: other imports have them too.") }
        if moving < all {
            return language.string("Leaving it out takes \(moving) of its \(all) payments out of the numbers. Other imports keep the rest in.")
        }
        return all == 1 ? language.string("Leaving it out takes its payment out of the numbers.")
            : language.string("Leaving it out takes all \(all) of its payments out of the numbers.")
    }

    static func damagedMemberships(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("1 payment is outside the numbers: which import it came from can’t be read.")
            : language.string("\(count) payments are outside the numbers: which imports they came from can’t be read.")
    }

    static func unreadableBalances(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("Export is blocked: a balance can’t be read on 1 entry.")
            : language.string("Export is blocked: balances can’t be read on \(count) entries.")
    }

    static func openChecks(_ count: Int, language: AppLanguage = .current) -> String {
        count == 1 ? language.string("1 payment to check") : language.string("\(count) payments to check")
    }

    /// The line under "N payments to check" where it leads to the check (the dashboard, an import's page).
    static func checkLine(language: AppLanguage = .current) -> String {
        language.string("Same day and amount as a payment you already have.")
    }

    struct BookingField: Identifiable {
        let id: ImportBookingEvidence.Field
        let label: String
        let value: String
    }

    static func source(_ record: LedgerImport?, names: ImportNames, language: AppLanguage) -> String? {
        record.map { names.source($0, language: language) }
    }

    static func differences(_ fields: Set<ImportBookingEvidence.Field>, language: AppLanguage) -> String {
        if fields.isEmpty { return language.string("The booking details shown are the same.") }
        return ImportBookingEvidence.Field.allCases.filter(fields.contains).map { field in
            switch field {
            case .day: language.string("Other day")
            case .amount: language.string("Other amount")
            case .counterparty: language.string("Other name")
            case .iban: language.string("Other IBAN")
            case .reference: language.string("Other reference")
            case .balance: language.string("Other balance")
            case .text: language.string("Other description")
            }
        }
        .enumerated().map { index, words in
            // One list: only its first word starts with a capital ("Other name, other description"; German nouns keep
            // theirs: "Anderer Name, anderer Buchungstext").
            index == 0 ? words : words.prefix(1).lowercased() + words.dropFirst()
        }
        .joined(separator: ", ")
    }

    /// Every detail that differs between the new payment and any of its candidates: the new payment's card shows these
    /// (a missing one as "—") and sets them apart.
    static func differences(of mark: ImportMark) -> Set<ImportBookingEvidence.Field> {
        mark.candidates.reduce(into: Set<ImportBookingEvidence.Field>()) { $0.formUnion($1.differences) }
    }

    /// An import's page in labelled lines: the account, the bookings' period and the payments the file brought when imported.
    static func facts(_ entry: ImportListEntry, language: AppLanguage = .current) -> [(label: String, value: String)] {
        var facts = [(label: language.string("Account"), value: bookingPart(entry.accountName))]
        if let range = range(entry, language: language) { facts.append((language.string("Period"), range)) }
        if !entry.record.earlier {
            let lines = [counts(entry.record, language: language)] + ImportWording.leftOut(entry.record.leftOutPayments ?? [], language: language)
            facts.append((language.string("Payments"), lines.joined(separator: "\n")))
        }
        return facts
    }

    static func conflict(_ fields: [ImportBookingEvidence.Field], language: AppLanguage = .current) -> String {
        let names = fields.map { label($0, language: language) }.joined(separator: ", ")
        return language.string("These details disagree: \(names). Keep both payments.")
    }

    static func fields(_ payment: LedgerPayment, comparing differences: Set<ImportBookingEvidence.Field>,
                       language: AppLanguage) -> [BookingField] {
        let evidence = ImportBookingEvidence(payment)
        let reference = evidence.references.isEmpty ? nil : evidence.references.sorted().joined(separator: ", ")
        let balances = evidence.shownBalances.map {
            balance(NSDecimalNumber(decimal: $0).doubleValue, currency: payment.currency, language: language)
        }
        let balance = balances.isEmpty ? nil : balances.joined(separator: ", ")
        let values: [(ImportBookingEvidence.Field, String?)] = [
            (.day, ReceiptDay.date(payment.bookingDate) == nil ? payment.bookingDate
                : ReceiptPageWording.shortDate(payment.bookingDate, language: language)),
            (.amount, amount(payment, language: language)), (.counterparty, payment.counterparty ?? "—"),
            (.iban, evidence.iban.isEmpty ? nil : evidence.iban), (.reference, reference), (.balance, balance),
            (.text, payment.text)
        ]
        return values.compactMap { field, value in
            guard value != nil || differences.contains(field) else { return nil }
            return BookingField(id: field, label: label(field, language: language), value: bookingPart(value))
        }
    }

    /// A booking's balance after it: in the home currency as `Money` writes it, else as printed.
    private static func balance(_ value: Double, currency: String, language: AppLanguage) -> String {
        let home = HomeCurrency.current
        guard home.counts(currency) else {
            return ReceiptAmount.foreignAsPrinted(value, currency: CountedCurrency.code(currency), language: language)
        }
        return Money.precise(value, currency: home, rounding: .halfEven, language: language)
    }

    /// A receipt's total with its sign, one in another currency as printed.
    private static func total(_ receipt: LedgerReceipt, language: AppLanguage) -> String {
        let sign = receipt.direction == .in ? 1.0 : -1.0, home = HomeCurrency.current
        if receipt.isIn(home) { return Money.transaction(sign * receipt.totalValue, currency: home, language: language) }
        return (sign < 0 ? "−" : "+")
            + ReceiptAmount.foreignAsPrinted(receipt.totalValue, currency: receipt.currency, language: language)
    }

    private static func label(_ field: ImportBookingEvidence.Field, language: AppLanguage) -> String {
        switch field {
        case .day: language.string("Booking date")
        case .amount: language.string("Amount")
        case .counterparty: language.string("Counterparty")
        case .iban: language.string("IBAN")
        case .reference: language.string("End-to-end reference")
        case .balance: language.string("Balance after booking")
        case .text: language.string("Description")
        }
    }

    static func bookingPart(_ value: String?) -> String {
        guard let value else { return "—" }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || ["(NO DESCRIPTION)", "NOTPROVIDED"].contains(text.uppercased()) { return "—" }
        return text
    }

    static func amount(_ payment: LedgerPayment, language: AppLanguage = .current) -> String {
        ForeignMoney.payment(payment.amountValue, currency: payment.countedCurrency, language: language)
    }

    /// The deletion's confirmation in words: the headline (what is deleted, or that only the entry goes), the plan's
    /// other lines as a short list, the warning for "Earlier imports" and the note about the files.
    struct Deletion: Equatable {
        let headline: String
        var items: [String] = []
        var warning: String? = nil
        var note: String? = nil
    }

    /// Removing a copy (the check after an import): what happens to the payments, as the deletion says it, then, when the
    /// payment kept was outside the numbers and the copy's import brings it in, that it comes back with what hangs on it.
    static func merge(_ plan: ImportMergePlan, list: PhoneCategoryList?, language: AppLanguage) -> [String] {
        var lines = deletion(plan.effects, earlier: false, language: language).items
        if let returning = plan.reactivation {
            let payment = returning.payment
            let category = payment.category.flatMap { list?.name(of: $0) } ?? language.string("Not sorted")
            let details = [payment.place, amount(payment, language: language), category].joined(separator: ", ")
            lines.append(language.string("The payment you keep comes back into the numbers: \(details)."))
            if let receipt = returning.joinedReceipt {
                let receiptDetails = [receipt.shop ?? "", total(receipt, language: language)]
                    .filter { !$0.isEmpty }.joined(separator: ", ")
                lines.append(language.string("Its receipt comes back with it: \(receiptDetails)."))
            }
            let paybacks = returning.paybacks.count
            if paybacks > 0 {
                if payment.amountValue < 0 {
                    lines.append(paybacks == 1 ? language.string("1 payment that paid it back counts against it again.")
                        : language.string("\(paybacks) payments that paid it back count against it again."))
                } else {
                    lines.append(paybacks == 1 ? language.string("It pays back 1 expense again.")
                        : language.string("It pays back \(paybacks) expenses again."))
                }
            }
            let paidFrom = returning.paidFromReceipts.count
            if paidFrom == 1 { lines.append(language.string("1 cash entry is paid from it again.")) }
            else if paidFrom > 1 { lines.append(language.string("\(paidFrom) cash entries are paid from it again.")) }
            let notFixed = returning.fixedCostMarks.count { $0.side == .expenses }
            let notRegular = returning.fixedCostMarks.count - notFixed
            if notFixed > 0 { lines.append(language.string("It is taken out of fixed costs again, as you chose.")) }
            if notRegular > 0 { lines.append(language.string("It is taken out of regular income again, as you chose.")) }
        }
        return lines
    }

    /// Payments that stay in the numbers, with the names of the imports that keep them there, where the plan has them.
    private static func staying(_ count: Int, in others: [String], language: AppLanguage) -> String {
        let quoted = others.prefix(2).map { language.string("“\($0)”") }
        guard let first = quoted.first else {
            return count == 1 ? language.string("1 payment will stay in the numbers: another import has it too.")
                : language.string("\(count) payments will stay in the numbers: another import has them too.")
        }
        guard quoted.count > 1 else {
            return count == 1 ? language.string("1 payment will stay in the numbers: \(first) has it too.")
                : language.string("\(count) payments will stay in the numbers: \(first) has them too.")
        }
        let names = switch others.count - 2 {
        case 0: language.string("\(first) and \(quoted[1])")
        case 1: language.string("\(first), \(quoted[1]) and 1 more")
        case let more: language.string("\(first), \(quoted[1]) and \(more) more")
        }
        return count == 1 ? language.string("1 payment will stay in the numbers: \(names) have it too.")
            : language.string("\(count) payments will stay in the numbers: \(names) have them too.")
    }

    /// Payments that other files left out, as this import's account has them: which files bring them back afterwards.
    private static func missed(_ count: Int, by imports: [LedgerImport], names: ImportNames, language: AppLanguage) -> String {
        let quoted = imports.prefix(2).map { language.string("“\(names.file($0, language: language))”") }
        guard quoted.count > 1 else {
            return language.string("\(count) payments were left out of \(quoted[0]) because they are here. Import that file again afterwards.")
        }
        let files = imports.count == 2 ? language.string("\(quoted[0]) and \(quoted[1])")
            : language.string("\(quoted[0]), \(quoted[1]) and \(imports.count - 2) more files")
        return language.string("\(count) payments were left out of \(files) because they are here. Import those files again afterwards.")
    }

    /// `names`: the whole history's, as its list shows them.
    static func deletion(_ plan: ImportDeletionPlan, earlier: Bool, names: ImportNames? = nil,
                         language: AppLanguage = .current) -> Deletion {
        // A left-out import keeps nothing in the numbers.
        let others = plan.retainedIn.filter { !$0.isLeftOut }
        let names = names ?? ImportNames(plan.missedBy + others)
        var lines: [String] = []
        if !plan.missedBy.isEmpty { lines.append(missed(plan.missedCount, by: plan.missedBy, names: names, language: language)) }
        let staying = plan.retainedCounted.count
        if staying > 0 {
            lines.append(Self.staying(staying, in: others.map { names.title($0, language: language) }, language: language))
        }
        // Every kept payment that only left-out imports have; those of them that count now are named below.
        let keptOut = plan.retainedLeftOut.count
        if keptOut == 1 {
            lines.append(language.string("1 payment will be kept outside the numbers: only left-out imports have it."))
        } else if keptOut > 1 {
            lines.append(language.string("\(keptOut) payments will be kept outside the numbers: only left-out imports have them."))
        }
        let leaving = plan.newlyLeftOut.count
        if leaving > 0 {
            lines.append(leaving == 1 ? language.string("1 payment will leave the numbers: only left-out imports still have it.")
                : language.string("\(leaving) payments will leave the numbers: only left-out imports still have them."))
            lines += plan.newlyLeftOutRows.map { payment in
                [ReceiptPageWording.shortDate(payment.bookingDate, language: language), payment.place,
                 amount(payment, language: language)].joined(separator: ", ")
            }
        }
        if plan.provisionalReceipts == 1 {
            lines.append(language.string("1 receipt will count as spending on its own while it waits."))
        } else if plan.provisionalReceipts > 1 {
            lines.append(language.string("\(plan.provisionalReceipts) receipts will count as spending on their own while they wait."))
        }
        if plan.losesTypedBalance { lines.append(language.string("The balance you typed for this account will be removed.")) }
        if plan.declinedPayments == 1 {
            lines.append(language.string("1 payment you turned down with “None of these” will be forgotten."))
        } else if plan.declinedPayments > 1 {
            lines.append(language.string("\(plan.declinedPayments) payments you turned down with “None of these” will be forgotten."))
        }
        if plan.categories == 1 { lines.append(language.string("The category you chose for 1 payment will be lost.")) }
        else if plan.categories > 1 {
            lines.append(language.string("The categories you chose for \(plan.categories) payments will be lost."))
        }
        if plan.names == 1 { lines.append(language.string("The name you gave 1 payment will be lost.")) }
        else if plan.names > 1 { lines.append(language.string("The names you gave \(plan.names) payments will be lost.")) }
        if plan.joinedReceipts == 1 { lines.append(language.string("1 receipt will wait for its payment again.")) }
        else if plan.joinedReceipts > 1 { lines.append(language.string("\(plan.joinedReceipts) receipts will wait for a payment again.")) }
        if plan.paidFromReferences == 1 {
            lines.append(language.string("1 cash entry will go back to Automatic for Paid from."))
        } else if plan.paidFromReferences > 1 {
            lines.append(language.string("\(plan.paidFromReferences) cash entries will go back to Automatic for Paid from."))
        }
        if plan.paybacks == 1 { lines.append(language.string("1 payback link will be removed.")) }
        else if plan.paybacks > 1 { lines.append(language.string("\(plan.paybacks) payback links will be removed.")) }
        if plan.fixedCostMarks == 1 {
            lines.append(language.string("1 choice you made on fixed costs or regular income will be removed."))
        } else if plan.fixedCostMarks > 1 {
            lines.append(language.string("\(plan.fixedCostMarks) choices you made on fixed costs or regular income will be removed."))
        }
        if plan.resortedPaybacks.count == 1 {
            lines.append(language.string("Sorting the remaining payments will remove 1 payback link."))
        } else if !plan.resortedPaybacks.isEmpty {
            lines.append(language.string("Sorting the remaining payments will remove \(plan.resortedPaybacks.count) payback links."))
        }
        if plan.resorted == 1 { lines.append(language.string("1 payment in another import will change category.")) }
        else if plan.resorted > 1 { lines.append(language.string("\(plan.resorted) payments in other imports will change category.")) }
        return Deletion(
            headline: plan.deleted.isEmpty ? language.string("Only the import will be removed: no payment will be deleted.")
                : plan.deleted.count == 1 ? language.string("1 payment will be deleted.")
                : language.string("\(plan.deleted.count) payments will be deleted."),
            items: lines,
            warning: earlier ? language.string("This can remove years of bookings for this account.") : nil,
            note: plan.deleted.isEmpty ? nil
                : language.string("Your files stay where they are. Importing them again brings back the payments. Your edits will be lost."))
    }
}

@MainActor @Observable
final class ImportDetailModel {
    let phone: PhoneBackend
    let id: UUID
    private(set) var entry: ImportListEntry?
    /// The names of the whole history, as the list gave them.
    private(set) var names: ImportNames
    private(set) var plan: ImportDeletionPlan?
    private(set) var changedPlan = false
    private(set) var working = false
    private(set) var problem: String?

    init(phone: PhoneBackend, entry: ImportListEntry, names: ImportNames) {
        self.phone = phone
        id = entry.id
        self.entry = entry
        self.names = names
    }

    func load() async {
        do {
            let entries = try await phone.ledger.importList()
            names = ImportNames(entries.map(\.record))
            entry = entries.first { $0.id == id }
        }
        catch { problem = error.ledgerFailureMessage }
    }

    func toggleInclusion() async -> Bool {
        guard let entry, !working else { return false }
        working = true
        defer { working = false }
        problem = nil
        do {
            try await phone.setImportLeftOut(id, to: !entry.record.isLeftOut, token: entry.token)
            await load()
            return true
        } catch {
            problem = error.ledgerFailureMessage
            await load()
            return false
        }
    }

    func prepare(changed: Bool = false) async {
        working = true
        defer { working = false }
        plan = nil
        problem = nil
        changedPlan = changed
        do {
            for _ in 0..<3 {
                do {
                    plan = try await phone.deletionPlan(id)
                    return
                } catch BatchChangeError.changed { try Task.checkCancellation() }
            }
            throw BatchChangeError.changed
        } catch { problem = error.ledgerFailureMessage }
    }

    func delete() async -> Bool {
        guard let plan, !working else { return false }
        working = true
        defer { working = false }
        problem = nil
        do {
            try await phone.deleteImport(id, plan: plan)
            return true
        } catch BatchChangeError.changed {
            await prepare(changed: true)
        } catch {
            problem = error.ledgerFailureMessage
        }
        return false
    }

    func cancel() { plan = nil }
}

@MainActor @Observable
final class ImportReviewModel {
    let phone: PhoneBackend
    let importID: UUID?
    private(set) var marks: [ImportMark]?
    private(set) var merge: ImportMergePlan?
    private(set) var names = ImportNames([])
    private(set) var answered = 0
    private(set) var working = false
    private(set) var problem: String?

    init(phone: PhoneBackend, importID: UUID? = nil) {
        self.phone = phone
        self.importID = importID
    }

    func load() async {
        do {
            let review = try await phone.ledger.importReview(in: importID)
            names = review.names
            marks = review.marks
        }
        catch { problem = error.ledgerFailureMessage }
    }

    func prepareMerge(_ markID: String, keeping candidate: String) async {
        working = true
        defer { working = false }
        do { merge = try await phone.mergePlan(markID, keeping: candidate) }
        catch { problem = error.ledgerFailureMessage }
    }

    func cancelMerge() { merge = nil }

    func answer(_ markID: String, keeping candidate: String?, plan: ImportMergePlan? = nil) async -> Bool {
        guard !working else { return false }
        working = true
        defer { working = false }
        problem = nil
        do {
            try await phone.answerImportMark(markID, keeping: candidate, plan: plan)
            answered += 1
        } catch BatchChangeError.changed {
            if let candidate { await prepareMerge(markID, keeping: candidate) }
            problem = String(localized: "The data changed. Review the updated merge.")
        } catch {
            problem = error.ledgerFailureMessage
        }
        await load()
        return marks?.isEmpty == true
    }
}

private extension PhoneLedger {
    func importReview(in importID: UUID?) throws -> (marks: [ImportMark], names: ImportNames) {
        let names = ImportNames(try importRecords())
        return (try importMarks(in: importID), names)
    }
}
