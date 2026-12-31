import Foundation

struct TransactionDetail: Codable {
    var id: String
    var place: String
    var bankName: String? = nil
    var isOwnName: Bool? = nil
    var ownNameSource: PaymentNameSource? = nil
    var nameKey: String? = nil
    var amount: Double
    var counted: Double? = nil
    var paidBack: Double? = nil
    var paidBackBy: [PaybackDetailLink]? = nil
    var paysBack: [PaybackDetailLink]? = nil
    var countedAmount: Double { counted ?? amount }
    /// What is not linked yet, whichever way paybacks count (Settings).
    var paybackRest: Double {
        let links = amount < 0 ? paidBackBy : paysBack
        let reserved = links.map { Paybacks.total($0.map(\.linkedAmount)) }
        let linked = reserved ?? (Paybacks.cents(amount < 0 ? paidBack ?? 0 : paysBackTotal) ?? 0)
        return Double(max(0, (Paybacks.cents(abs(amount)) ?? 0) - linked)) / 100
    }
    var paysBackTotal: Double { Double(Paybacks.total((paysBack ?? []).map(\.linkedAmount))) / 100 }
    let currency: String
    var bookingDate: String
    let valueDate: String?
    let balance: Double?
    var category: String
    var categoryColor: String
    let tags: [String]
    var categorySource: String?
    var categorized: Bool
    let description: String
    let counterparty: String?
    let account: String?
    let iban: String?
    let source: String
    let externalId: String
    let raw: JSONValue
    var ledgerRevision: LedgerRevision? = nil
    /// From the dashboard's row, as its category.
    var paypalMark: PaypalMark? = nil
    var paypalCardBill: PaypalCardBill? = nil

    private enum CodingKeys: String, CodingKey {
        case id, place, bankName, isOwnName, ownNameSource, nameKey, amount, counted, paidBack, paidBackBy, paysBack
        case currency, bookingDate, valueDate, balance, category, categoryColor, tags, categorySource, categorized
        case description, counterparty, account, iban, source, externalId, raw
    }

    /// The currency it is counted and shown in.
    var countedCurrency: String { CountedCurrency.code(currency) }
    var signedAmount: String { ForeignMoney.payment(amount, currency: countedCurrency) }

    // How the page reads (dates, labels, the category's reason): `PaymentPage`.

    /// The bank's own row as it came in the file: its column names and values (the page's closed "As in your bank's
    /// file").
    var originalRows: [DetailRow]? {
        switch raw {
        case let .object(values):
            values.keys.sorted().map { DetailRow(label: $0, value: values[$0]!.displayValue) }
        case let .array(values):
            values.enumerated().map { DetailRow(label: String($0.offset), value: $0.element.displayValue) }
        default: nil
        }
    }

    static func sample(for transaction: Transaction) throws -> TransactionDetail {
        var detail = try bundledSample()
        detail.id = transaction.id
        detail.place = transaction.place
        detail.amount = transaction.amount
        detail.bookingDate = transaction.date
        return detail
    }

    static func bundledSample() throws -> TransactionDetail {
        guard let url = Bundle.main.url(forResource: "transaction-detail.sample", withExtension: "json") else {
            throw DashboardError.missingSample
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}

struct DetailRow: Identifiable, Equatable {
    let label: String
    let value: String
    var id: String { label }
    init(label: String, value: String?) { self.label = label; self.value = value ?? "" }
}

// `raw` is the service's arbitrary JSON export row, not a fixed bank schema. Also the engine's original rows in phone
// mode (`BankTxn.raw`), so it is usable off the main actor.
nonisolated enum JSONValue: Codable, Equatable, Sendable {
    case null, string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case let .string(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        }
    }

    var displayValue: String {
        switch self {
        case .null, .string(""): "—"
        case let .string(value): value
        case let .number(value): NSNumber(value: value).stringValue
        case let .bool(value): value ? "true" : "false"
        case .array, .object:
            String(decoding: (try? JSONEncoder().encode(self)) ?? Data(), as: UTF8.self)
        }
    }
}

nonisolated struct PaybackDetailLink: Codable, Equatable, Identifiable, Sendable {
    let payment: String
    let place: String
    let date: String
    /// Its bank amount; the link keeps its own positive amount separately.
    let amount: Double
    let linkedAmount: Double
    /// The currency of both payments; the home currency for a link that counts.
    var currency = HomeCurrency.euro.code
    var dormant: Bool? = nil
    var id: String { payment }
}

extension TransactionDetail {
    mutating func applyDashboard(from dashboard: Dashboard, catalog: CategoryCatalog) {
        let rows = Dictionary(dashboard.transactions.filter { $0.receiptId == nil && $0.coveredBy == nil }
            .map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard let row = rows[id] else { return }
        if dashboard.categoryChangedPaymentIds?.contains(id) == true {
            category = row.categoryName
            categoryColor = dashboard.categories.first { $0.name == category }?.color
                ?? CategoryCatalog.fallbackLook(named: category, in: catalog).color
            categorized = category != CategoryName.uncategorised
            categorySource = nil
        }
        paypalMark = row.paypalMark
        counted = row.counted
        paidBack = row.paidBack
        let cents = Paybacks.cardPurchaseCents(row.cardPurchases)
        if let counted = row.counted, cents > 0 {
            let purchases = (row.cardPurchases ?? []).compactMap { part -> PaypalCardBill.Purchase? in
                guard part.cents > 0, let purchase = rows[part.payment] else { return nil }
                return .init(payment: purchase.id, place: purchase.place, date: purchase.date,
                             amount: purchase.amount, cents: part.cents)
            }
            paypalCardBill = PaypalCardBill(booked: row.amount, counted: counted, cents: cents,
                                           purchases: purchases, currency: dashboard.homeCurrency)
        } else {
            paypalCardBill = nil
        }
        func links(_ links: [PaymentLink]?) -> [PaybackDetailLink]? {
            links.map { $0.compactMap { link in
                rows[link.payment].map {
                    PaybackDetailLink(payment: $0.id, place: $0.place, date: $0.date, amount: $0.amount,
                                      linkedAmount: link.amount, currency: dashboard.homeCurrency.code)
                }
            } }
        }
        paidBackBy = links(row.paidBackBy)
        paysBack = links(row.paysBack)
    }
}
