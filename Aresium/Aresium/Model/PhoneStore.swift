import Foundation
import os
import SwiftData

nonisolated enum LedgerSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int

        init(id: String, customName: String?, order: Int) {
            self.id = id
            self.customName = customName
            self.order = order
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }
}

nonisolated enum LedgerSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int

        init(id: String, customName: String?, order: Int) {
            self.id = id
            self.customName = customName
            self.order = order
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
        }
    }
}

nonisolated enum LedgerSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int

        init(id: String, customName: String?, order: Int) {
            self.id = id
            self.customName = customName
            self.order = order
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
}

nonisolated enum LedgerSchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
}

nonisolated enum LedgerSchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

}

nonisolated enum LedgerSchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

}

nonisolated enum LedgerSchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil
        /// Schema 7: positive decimal euros, on the incoming payment only.
        var paybackData: Data? = nil

        var paysBack: [LedgerPayback]? {
            get { paybackData.flatMap { try? JSONDecoder().decode([LedgerPayback].self, from: $0) } }
            set { paybackData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
            paysBack = value.paysBack
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

}

nonisolated enum LedgerSchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self, FixedCostExclusion.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil
        /// Schema 7: positive decimal euros, on the incoming payment only.
        var paybackData: Data? = nil

        var paysBack: [LedgerPayback]? {
            get { paybackData.flatMap { try? JSONDecoder().decode([LedgerPayback].self, from: $0) } }
            set { paybackData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ value: LedgerPayment) {
            id = value.id
            key = LedgerPayment.key(account: value.account, source: value.source, externalId: value.externalId)
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
            paysBack = value.paysBack
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

    /// A person's exclusion of one detected series, independent of amount and shown name.
    @Model final class FixedCostExclusion {
        @Attribute(.unique) var id: String
        var key: String
        var side: String
        var cadence: String
        var anchor: String

        init(_ mark: FixedCostMark) {
            id = mark.id
            key = mark.key
            side = mark.side.rawValue
            cadence = mark.cadence.rawValue
            anchor = mark.anchor
        }
    }

}

nonisolated enum LedgerSchemaV9: VersionedSchema {
    static let versionIdentifier = Schema.Version(9, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self, FixedCostExclusion.self, ImportRecord.self, DeletedImport.self, PendingFollowUp.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil
        /// Schema 7: positive decimal euros, on the incoming payment only.
        var paybackData: Data? = nil
        var keyImportsData: Data? = nil
        var bankBalance: String? = nil
        var checkAgainst: [String] = []

        var keyImports: [String: [UUID]] {
            get { (keyImportsData.flatMap { try? JSONDecoder().decode([String: [UUID]].self, from: $0) }) ?? [:] }
            set { keyImportsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
        }

        var importIDs: [UUID] {
            LedgerPayment.importIDs(in: keyImports, primaryKey: key)
        }

        var paysBack: [LedgerPayback]? {
            get { paybackData.flatMap { try? JSONDecoder().decode([LedgerPayback].self, from: $0) } }
            set { paybackData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ value: LedgerPayment) {
            id = value.id
            key = value.key
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
            paysBack = value.paysBack
            keyImports = value.keyImports ?? [:]
            bankBalance = value.bankBalance
            checkAgainst = value.checkAgainst ?? []
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

    /// A person's exclusion of one detected series, independent of amount and shown name.
    @Model final class FixedCostExclusion {
        @Attribute(.unique) var id: String
        var key: String
        var side: String
        var cadence: String
        var anchor: String

        init(_ mark: FixedCostMark) {
            id = mark.id
            key = mark.key
            side = mark.side.rawValue
            cadence = mark.cadence.rawValue
            anchor = mark.anchor
        }
    }

    @Model final class ImportRecord {
        @Attribute(.unique) var id: UUID
        var account: String
        var fileName: String?
        var importedAt: Date
        var earlier: Bool
        var newCount: Int
        var alreadyCount: Int
        var markedCount: Int

        init(_ record: LedgerImport) {
            id = record.id
            account = record.account
            fileName = record.fileName
            importedAt = record.importedAt
            earlier = record.earlier
            newCount = record.newCount
            alreadyCount = record.alreadyCount
            markedCount = record.markedCount
        }

        var value: LedgerImport {
            LedgerImport(id: id, account: account, fileName: fileName, importedAt: importedAt, earlier: earlier,
                         newCount: newCount, alreadyCount: alreadyCount, markedCount: markedCount)
        }
    }

    @Model final class DeletedImport {
        @Attribute(.unique) var id: UUID

        init(id: UUID) { self.id = id }
    }

    @Model final class PendingFollowUp {
        @Attribute(.unique) var id: UUID
        var kind: String
        var importID: UUID?
        var createdAt: Date
        /// Membership can later grow or shrink. Keep the original scope of the receipt match here.
        var paymentIDs: [String]

        init(importID: UUID? = nil, paymentIDs: [String] = [], at date: Date = .now) {
            id = UUID()
            kind = importID == nil ? FollowUpKind.sort.rawValue : FollowUpKind.sortAndMatch.rawValue
            self.importID = importID
            createdAt = date
            self.paymentIDs = paymentIDs
        }
    }
}

nonisolated enum LedgerSchemaV10: VersionedSchema {
    static let versionIdentifier = Schema.Version(10, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self, FixedCostExclusion.self, ImportRecord.self, DeletedImport.self, PendingFollowUp.self, DeletedBookingSpan.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?
        var typedBalanceData: Data? = nil

        var hasMalformedTypedBalance: Bool { typedBalanceData != nil && typedBalance == nil }

        var typedBalance: TypedBalance? {
            get { typedBalanceData.flatMap { try? JSONDecoder().decode(TypedBalance.self, from: $0) } }
            set { typedBalanceData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil
        /// Schema 7: positive decimal euros, on the incoming payment only.
        var paybackData: Data? = nil
        var keyImportsData: Data? = nil
        var bankBalance: String? = nil
        var checkAgainst: [String] = []

        var balanceEvidenceData: Data? = nil

        var decodedBalanceEvidence: [ImportBalanceEvidence]? {
            balanceEvidenceData.flatMap { try? JSONDecoder().decode([ImportBalanceEvidence].self, from: $0) }
        }

        var hasMalformedBalanceEvidence: Bool { balanceEvidenceData != nil && decodedBalanceEvidence == nil }

        var balanceEvidence: [ImportBalanceEvidence] {
            get { decodedBalanceEvidence ?? [] }
            set { balanceEvidenceData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
        }

        var decodedKeyImports: [String: [UUID]]? {
            keyImportsData.flatMap { try? JSONDecoder().decode([String: [UUID]].self, from: $0) }
        }

        var keyImports: [String: [UUID]] {
            get { decodedKeyImports ?? [:] }
            set { keyImportsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
        }

        var importIDs: [UUID] {
            LedgerPayment.importIDs(in: keyImports, primaryKey: key)
        }

        var paysBack: [LedgerPayback]? {
            get { paybackData.flatMap { try? JSONDecoder().decode([LedgerPayback].self, from: $0) } }
            set { paybackData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ value: LedgerPayment) {
            id = value.id
            key = value.key
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
            paysBack = value.paysBack
            keyImports = value.keyImports ?? [:]
            bankBalance = value.bankBalance
            balanceEvidence = value.balanceEvidence ?? []
            checkAgainst = value.checkAgainst ?? []
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in euros, as the person typed it (decimal string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

    /// A person's exclusion of one detected series, independent of amount and shown name.
    @Model final class FixedCostExclusion {
        @Attribute(.unique) var id: String
        var key: String
        var side: String
        var cadence: String
        var anchor: String

        init(_ mark: FixedCostMark) {
            id = mark.id
            key = mark.key
            side = mark.side.rawValue
            cadence = mark.cadence.rawValue
            anchor = mark.anchor
        }
    }

    @Model final class ImportRecord {
        @Attribute(.unique) var id: UUID
        var account: String
        var fileName: String?
        var importedAt: Date
        var earlier: Bool
        var newCount: Int
        var alreadyCount: Int
        var markedCount: Int
        var isLeftOut: Bool = false
        var balanceBreakFirstDay: String?
        var balanceBreakLastDay: String?
        var skippedBookedCount: Int?

        fileprivate init(migratingAccount account: String, newCount: Int) {
            id = UUID()
            self.account = account
            fileName = nil
            importedAt = .distantPast
            earlier = true
            self.newCount = newCount
            alreadyCount = 0
            markedCount = 0
        }

        init(_ record: LedgerImport) {
            id = record.id
            account = record.account
            fileName = record.fileName
            importedAt = record.importedAt
            earlier = record.earlier
            newCount = record.newCount
            alreadyCount = record.alreadyCount
            markedCount = record.markedCount
            isLeftOut = record.isLeftOut
            balanceBreakFirstDay = record.balanceBreakFirstDay
            balanceBreakLastDay = record.balanceBreakLastDay
            skippedBookedCount = record.skippedBookedCount
        }

        var value: LedgerImport {
            LedgerImport(id: id, account: account, fileName: fileName, importedAt: importedAt, earlier: earlier,
                         newCount: newCount, alreadyCount: alreadyCount, markedCount: markedCount, isLeftOut: isLeftOut,
                         balanceBreakFirstDay: balanceBreakFirstDay, balanceBreakLastDay: balanceBreakLastDay,
                         skippedBookedCount: skippedBookedCount)
        }
    }

    @Model final class DeletedBookingSpan {
        var account: String
        var currency: String
        var firstDay: String
        var lastDay: String

        init(_ value: DeletionGap) {
            account = value.account
            currency = value.currency
            firstDay = value.firstDay
            lastDay = value.lastDay
        }

        var value: DeletionGap {
            DeletionGap(account: account, currency: currency, firstDay: firstDay, lastDay: lastDay)
        }
    }

    @Model final class DeletedImport {
        @Attribute(.unique) var id: UUID

        init(id: UUID) { self.id = id }
    }

    @Model final class PendingFollowUp {
        @Attribute(.unique) var id: UUID
        var kind: String
        var importID: UUID?
        var createdAt: Date
        /// Membership can later grow or shrink. Keep the original scope of the receipt match here.
        var paymentIDs: [String]

        init(importID: UUID? = nil, paymentIDs: [String] = [], at date: Date = .now) {
            id = UUID()
            kind = importID == nil ? FollowUpKind.sort.rawValue : FollowUpKind.sortAndMatch.rawValue
            self.importID = importID
            createdAt = date
            self.paymentIDs = paymentIDs
        }
    }
}

private extension LedgerSchemaV10 {
    struct MigratedBalanceEvidence: Encodable {
        let cents: Int
        let suppliers: [UUID]
    }

    static func migrateImportsAndBalances(in context: ModelContext) throws {
        let payments = try context.fetch(FetchDescriptor<Payment>())
        var imports = try context.fetch(FetchDescriptor<ImportRecord>())
        // Builds 33 and 34 saved V9 before assigning Earlier imports. An unreadable payload is damage.
        if imports.isEmpty, payments.allSatisfy({ $0.keyImportsData == nil || $0.decodedKeyImports?.isEmpty == true }) {
            for (account, rows) in Dictionary(grouping: payments, by: \.account) {
                let record = ImportRecord(migratingAccount: account, newCount: rows.count)
                imports.append(record)
                context.insert(record)
                for payment in rows { payment.keyImports = [payment.key: [record.id]] }
            }
        }
        let records = Dictionary(uniqueKeysWithValues: imports.map { ($0.id, $0) })
        for payment in payments where payment.source == "bank" {
            let key = [payment.account, payment.source, payment.externalId].joined(separator: "\u{1F}")
            // Only an Earlier record owning the original key can establish the balance's supplier.
            guard key == payment.key, let supplier = payment.keyImports[key]?.first(where: { id in
                records[id]?.earlier == true && records[id]?.account == payment.account
            }), let amount = payment.bankBalance ?? migrationBankGivenBalance(payment),
                let cents = migrationExactCents(amount) else { continue }
            payment.balanceEvidenceData = try JSONEncoder().encode([MigratedBalanceEvidence(cents: cents, suppliers: [supplier])])
        }
        if context.hasChanges { try context.save() }
    }

    static func migrationBankGivenBalance(_ payment: Payment) -> String? {
        guard let balance = payment.balance,
              case .object(let fields) = try? JSONDecoder().decode(JSONValue.self, from: payment.raw),
              fields[":61:"] == nil, !(fields["Amt"] != nil && (fields["BookgDt"] != nil || fields["ValDt"] != nil)),
              !fields.isEmpty, fields.values.allSatisfy({ if case .string = $0 { return true }; return false })
        else { return nil }
        return balance
    }

    static func migrationExactCents(_ amount: String) -> Int? {
        guard amount.wholeMatch(of: /-?\d+(\.\d+)?/) != nil else { return nil }
        let negative = amount.hasPrefix("-")
        let pieces = amount.dropFirst(negative ? 1 : 0).split(separator: ".")
        let fraction = pieces.count == 2 ? pieces[1] : ""
        guard fraction.dropFirst(2).allSatisfy({ $0 == "0" }) else { return nil }
        let digits = String(pieces[0]) + String(fraction.prefix(2)) + String(repeating: "0", count: max(0, 2 - fraction.count))
        guard let cents = Int(digits), cents <= 9_007_199_254_740_991 else { return nil }
        return negative ? -cents : cents
    }
}

nonisolated enum LedgerSchemaV11: VersionedSchema {
    static let versionIdentifier = Schema.Version(11, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Account.self, Payment.self, Chosen.self, Rule.self, Layout.self, Receipt.self, ShopName.self, PaymentName.self, FixedCostExclusion.self, ImportRecord.self, DeletedImport.self, PendingFollowUp.self, DeletedBookingSpan.self, LedgerSettings.self]
    }

    /// A bank account, card or PayPal account the person imported from.
    @Model final class Account {
        /// The account's key (`AccountKey`): "iban:DE…", "paypal", "bank:<profile>…", "layout:<header>".
        @Attribute(.unique) var id: String
        var name: String
        var iban: String?
        var bank: String?
        var currency: String?
        var typedBalanceData: Data? = nil

        var hasMalformedTypedBalance: Bool { typedBalanceData != nil && typedBalance == nil }

        var typedBalance: TypedBalance? {
            get { typedBalanceData.flatMap { try? JSONDecoder().decode(TypedBalance.self, from: $0) } }
            set { typedBalanceData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(id: String, name: String, iban: String?, bank: String?, currency: String?) {
            self.id = id
            self.name = name
            self.iban = iban
            self.bank = bank
            self.currency = currency
        }
    }

    /// One payment. Unique by (account, source, `externalId`), kept as `key`.
    @Model final class Payment {
        @Attribute(.unique) var id: String
        @Attribute(.unique) var key: String
        var account: String
        /// "bank" or "paypal".
        var source: String
        var externalId: String
        /// `YYYY-MM-DD`.
        var bookingDate: String
        var valueDate: String?
        var amount: String
        var currency: String
        var text: String
        var counterparty: String?
        /// The other party's IBAN, where the file has one (the own-transfer proof).
        var counterpartyIban: String?
        var balance: String?
        /// The bank's original row, as JSON.
        var raw: Data
        /// A category id (a default one, a built-in, or "custom-…"), or nil: not sorted.
        var category: String?
        /// Who set the category: `CategorySource`'s raw value.
        var categorySource: String
        /// Extra ("Add") categories it is also listed under.
        var extraCategories: [String]
        /// The order it was added in, so payments of one day keep their order.
        var sequence: Int
        /// The name for this payment alone; nil lets the shop rule apply.
        var ownName: String? = nil
        /// Schema 7: positive decimal euros, on the incoming payment only.
        var paybackData: Data? = nil
        var keyImportsData: Data? = nil
        var bankBalance: String? = nil
        var checkAgainst: [String] = []

        var balanceEvidenceData: Data? = nil
        /// The home currency when the row was first added (ISO 4217). Written once, then never changed; nil for rows from
        /// before it was kept.
        var homeAtImport: String? = nil

        var decodedBalanceEvidence: [ImportBalanceEvidence]? {
            balanceEvidenceData.flatMap { try? JSONDecoder().decode([ImportBalanceEvidence].self, from: $0) }
        }

        var hasMalformedBalanceEvidence: Bool { balanceEvidenceData != nil && decodedBalanceEvidence == nil }

        var balanceEvidence: [ImportBalanceEvidence] {
            get { decodedBalanceEvidence ?? [] }
            set { balanceEvidenceData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
        }

        var decodedKeyImports: [String: [UUID]]? {
            keyImportsData.flatMap { try? JSONDecoder().decode([String: [UUID]].self, from: $0) }
        }

        var keyImports: [String: [UUID]] {
            get { decodedKeyImports ?? [:] }
            set { keyImportsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
        }

        var importIDs: [UUID] {
            LedgerPayment.importIDs(in: keyImports, primaryKey: key)
        }

        var paysBack: [LedgerPayback]? {
            get { paybackData.flatMap { try? JSONDecoder().decode([LedgerPayback].self, from: $0) } }
            set { paybackData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ value: LedgerPayment) {
            id = value.id
            key = value.key
            account = value.account
            source = value.source
            externalId = value.externalId
            bookingDate = value.bookingDate
            valueDate = value.valueDate
            amount = value.amount
            currency = value.currency
            text = value.text
            counterparty = value.counterparty
            counterpartyIban = value.counterpartyIban
            balance = value.balance
            raw = (try? JSONEncoder().encode(value.raw ?? .null)) ?? Data("null".utf8)
            category = value.category
            categorySource = value.categorySource.rawValue
            extraCategories = value.extraCategories
            sequence = value.sequence
            ownName = value.ownName
            paysBack = value.paysBack
            keyImports = value.keyImports ?? [:]
            bankBalance = value.bankBalance
            balanceEvidence = value.balanceEvidence ?? []
            checkAgainst = value.checkAgainst ?? []
            homeAtImport = value.homeAtImport
        }
    }

    /// A category the person chose: a default one by id, or their own (`custom-…`, with its name and its look).
    @Model final class Chosen {
        @Attribute(.unique) var id: String
        var customName: String?
        var order: Int
        /// One's own category: its icon (an engine icon name, drawn by `CategorySymbol`) and colour (`#RRGGBB`), chosen
        /// when it was made and kept so it never changes. Nil for a default category (the engine's look).
        var icon: String? = nil
        var color: String? = nil

        /// Only one's own category stores a home side; defaults use the engine's catalog.
        var side: String? = nil
        var otherSide: Bool = false
        /// Internal, once-only migration marker: removing otherSide must survive reopening an older store.
        var sidesAssigned: Bool = false

        init(id: String, customName: String?, order: Int, look: CategoryLook? = nil, side: String? = nil, otherSide: Bool = false,
             sidesAssigned: Bool = true) {
            self.id = id
            self.customName = customName
            self.order = order
            icon = look?.icon
            color = look?.color
            self.side = side
            self.otherSide = otherSide
            self.sidesAssigned = sidesAssigned
        }
    }

    /// A learned rule: payments of this merchant (the engine's `merchantKey`) go to this category.
    @Model final class Rule {
        @Attribute(.unique) var merchant: String
        var category: String

        init(merchant: String, category: String) {
            self.merchant = merchant
            self.category = category
        }
    }

    /// A CSV layout the person confirmed from a guess (never a known bank's layout, which would freeze it).
    @Model final class Layout {
        /// The separator and header row it is recognised by: a newer confirmation of the same table replaces it.
        @Attribute(.unique) var id: String
        var layout: Data
        var savedAt: Date

        init(id: String, layout: Data, savedAt: Date) {
            self.id = id
            self.layout = layout
            self.savedAt = savedAt
        }
    }

    @Model final class Receipt {
        @Attribute(.unique) var id: String
        /// The purchase day, `YYYY-MM-DD`, and its time (`HH:MM`) when the receipt printed one.
        var date: String
        var time: String?
        var shop: String?
        var total: String
        /// ISO 4217 ("EUR").
        var currency: String
        /// A cash receipt in another currency: what it cost in `homeAmountCurrency`, as the person typed it (decimal
        /// string).
        var euroAmount: String?
        /// `ReceiptMethod`'s raw value: "card" or "cash".
        var method: String
        /// A category id, or nil: not sorted. Who set it: `CategorySource`'s raw value.
        var category: String?
        var categorySource: String
        /// The receipt's lines as the engine read them, top to bottom (what is kept instead of a photo).
        var rows: [String]
        /// "code" when the register's QR code was read, else "text".
        var from: String
        /// The bank payment it is joined to; nil while it waits (card) or for cash.
        var paymentID: String?
        /// Payments the person said are not this receipt's: never offered for it again.
        var declined: [String]
        var created: Date
        /// `ReceiptDirection`'s raw value: "out" (a purchase), or "in" (cash received, entered by hand).
        var direction: String = "out"
        /// `ReceiptKind`'s raw value: "receipt" (scanned or picked) or "manual" (typed by hand).
        var kind: String = "receipt"
        /// Cash out: the withdrawal payment or received-cash entry it was paid from; nil: automatic.
        var paidFrom: String? = nil
        /// The shop's name as the engine read it (a later change of the shop teaches the name, `ShopNames`).
        var shopAsRead: String? = nil
        /// The currency of `euroAmount` (ISO 4217); nil: euros.
        var homeAmountCurrency: String? = nil

        init(_ value: LedgerReceipt) {
            id = value.id
            date = value.date
            time = value.time
            shop = value.shop
            total = value.total
            currency = value.currency
            euroAmount = value.euroAmount
            method = value.method.rawValue
            category = value.category
            categorySource = value.categorySource.rawValue
            rows = value.rows
            from = value.from
            paymentID = value.paymentID
            declined = value.declined
            created = value.created
            direction = value.direction.rawValue
            kind = value.kind.rawValue
            paidFrom = value.paidFrom
            shopAsRead = value.shopAsRead
            homeAmountCurrency = value.homeAmountCurrency
        }
    }

    @Model final class ShopName {
        @Attribute(.unique) var read: String
        var name: String
        var saved: Date

        init(read: String, name: String, saved: Date) {
            self.read = read
            self.name = name
            self.saved = saved
        }
    }
    /// A payment name for every bank payment with the engine's merchant key.
    @Model final class PaymentName {
        @Attribute(.unique) var merchant: String
        var name: String

        init(merchant: String, name: String) {
            self.merchant = merchant
            self.name = name
        }
    }

    /// A person's exclusion of one detected series, independent of amount and shown name.
    @Model final class FixedCostExclusion {
        @Attribute(.unique) var id: String
        var key: String
        var side: String
        var cadence: String
        var anchor: String

        init(_ mark: FixedCostMark) {
            id = mark.id
            key = mark.key
            side = mark.side.rawValue
            cadence = mark.cadence.rawValue
            anchor = mark.anchor
        }
    }

    @Model final class ImportRecord {
        @Attribute(.unique) var id: UUID
        var account: String
        var fileName: String?
        var importedAt: Date
        var earlier: Bool
        var newCount: Int
        var alreadyCount: Int
        var markedCount: Int
        var isLeftOut: Bool = false
        var balanceBreakFirstDay: String?
        var balanceBreakLastDay: String?
        var skippedBookedCount: Int?

        /// The breaks of other currencies than the euro, as `[CurrencyBreak]`; nil: none.
        var balanceBreaksData: Data? = nil
        /// The tables it was read from, as `[FileTable]`; nil: none, or not known.
        var tablesData: Data? = nil
        /// What its result said about payments that differ (`AddedPayments`); nil: not kept.
        var keptOtherCurrency: Int? = nil
        var sameDayOtherCurrency: Int? = nil
        var changedAmount: Int? = nil
        /// How many of its new payments are on days the account had already imported; nil: not counted.
        var newOnImportedDays: Int? = nil

        var decodedBalanceBreaks: [CurrencyBreak]? {
            balanceBreaksData.flatMap { try? JSONDecoder().decode([CurrencyBreak].self, from: $0) }
        }

        var hasMalformedBalanceBreaks: Bool { balanceBreaksData != nil && decodedBalanceBreaks == nil }

        init(_ record: LedgerImport) {
            id = record.id
            account = record.account
            fileName = record.fileName
            importedAt = record.importedAt
            earlier = record.earlier
            newCount = record.newCount
            alreadyCount = record.alreadyCount
            markedCount = record.markedCount
            isLeftOut = record.isLeftOut
            balanceBreakFirstDay = record.balanceBreakFirstDay
            balanceBreakLastDay = record.balanceBreakLastDay
            skippedBookedCount = record.skippedBookedCount
            balanceBreaksData = record.balanceBreaks.flatMap { try? JSONEncoder().encode($0) }
            tablesData = record.tables.flatMap { try? JSONEncoder().encode($0) }
            keptOtherCurrency = record.keptOtherCurrency
            sameDayOtherCurrency = record.sameDayOtherCurrency
            changedAmount = record.changedAmount
            newOnImportedDays = record.newOnImportedDays
        }

        var value: LedgerImport {
            LedgerImport(id: id, account: account, fileName: fileName, importedAt: importedAt, earlier: earlier,
                         newCount: newCount, alreadyCount: alreadyCount, markedCount: markedCount, isLeftOut: isLeftOut,
                         balanceBreakFirstDay: balanceBreakFirstDay, balanceBreakLastDay: balanceBreakLastDay,
                         skippedBookedCount: skippedBookedCount, balanceBreaks: decodedBalanceBreaks,
                         tables: tablesData.flatMap { try? JSONDecoder().decode([FileTable].self, from: $0) },
                         keptOtherCurrency: keptOtherCurrency, sameDayOtherCurrency: sameDayOtherCurrency,
                         changedAmount: changedAmount, newOnImportedDays: newOnImportedDays)
        }
    }

    @Model final class DeletedBookingSpan {
        var account: String
        var currency: String
        var firstDay: String
        var lastDay: String

        init(_ value: DeletionGap) {
            account = value.account
            currency = value.currency
            firstDay = value.firstDay
            lastDay = value.lastDay
        }

        var value: DeletionGap {
            DeletionGap(account: account, currency: currency, firstDay: firstDay, lastDay: lastDay)
        }
    }

    @Model final class DeletedImport {
        @Attribute(.unique) var id: UUID

        init(id: UUID) { self.id = id }
    }

    @Model final class PendingFollowUp {
        @Attribute(.unique) var id: UUID
        var kind: String
        var importID: UUID?
        var createdAt: Date
        /// Membership can later grow or shrink. Keep the original scope of the receipt match here.
        var paymentIDs: [String]

        init(importID: UUID? = nil, paymentIDs: [String] = [], at date: Date = .now) {
            id = UUID()
            kind = importID == nil ? FollowUpKind.sort.rawValue : FollowUpKind.sortAndMatch.rawValue
            self.importID = importID
            createdAt = date
            self.paymentIDs = paymentIDs
        }
    }

    /// What holds for the whole store: one row. A store without it has not decided its home currency yet.
    @Model final class LedgerSettings {
        static let onlyKey = "store"

        /// Always `onlyKey`.
        @Attribute(.unique) var key: String
        /// ISO 4217. Read it through `PhoneLedger.homeCurrency()`.
        var homeCurrency: String

        init(homeCurrency: String) {
            key = Self.onlyKey
            self.homeCurrency = homeCurrency
        }
    }
}

private extension LedgerSchemaV11 {
    /// Every store from before the home currency was kept counts in euros, an empty one too.
    static func settleEuro(in context: ModelContext) throws {
        guard try context.fetch(FetchDescriptor<LedgerSettings>()).isEmpty else { return }
        context.insert(LedgerSettings(homeCurrency: "EUR"))
        try context.save()
    }
}

/// Version 12 only adds to what an import keeps; every other model is version 11's.
nonisolated enum LedgerSchemaV12: VersionedSchema {
    static let versionIdentifier = Schema.Version(12, 0, 0)
    static var models: [any PersistentModel.Type] {
        [LedgerSchemaV11.Account.self, LedgerSchemaV11.Payment.self, LedgerSchemaV11.Chosen.self, LedgerSchemaV11.Rule.self,
         LedgerSchemaV11.Layout.self, LedgerSchemaV11.Receipt.self, LedgerSchemaV11.ShopName.self, LedgerSchemaV11.PaymentName.self,
         LedgerSchemaV11.FixedCostExclusion.self, ImportRecord.self, LedgerSchemaV11.DeletedImport.self,
         LedgerSchemaV11.PendingFollowUp.self, LedgerSchemaV11.DeletedBookingSpan.self, LedgerSchemaV11.LedgerSettings.self]
    }

    @Model final class ImportRecord {
        @Attribute(.unique) var id: UUID
        var account: String
        var fileName: String?
        var importedAt: Date
        var earlier: Bool
        var newCount: Int
        var alreadyCount: Int
        var markedCount: Int
        var isLeftOut: Bool = false
        var balanceBreakFirstDay: String?
        var balanceBreakLastDay: String?
        var skippedBookedCount: Int?

        /// The breaks of other currencies than the euro, as `[CurrencyBreak]`; nil: none.
        var balanceBreaksData: Data? = nil
        /// The tables it was read from, as `[FileTable]`; nil: none, or not known.
        var tablesData: Data? = nil
        /// What its result said about payments that differ (`AddedPayments`); nil: not kept.
        var keptOtherCurrency: Int? = nil
        var sameDayOtherCurrency: Int? = nil
        var changedAmount: Int? = nil
        /// How many of its new payments are on days the account had already imported; nil: not counted.
        var newOnImportedDays: Int? = nil
        /// Schema 12: the account id its file gets by itself; nil: from before that was kept.
        var fileAccount: String? = nil
        /// Schema 12: the file's payments that were left out because other accounts have them, as `[LeftOutPayments]`; nil: none.
        var leftOutPaymentsData: Data? = nil

        var decodedBalanceBreaks: [CurrencyBreak]? {
            balanceBreaksData.flatMap { try? JSONDecoder().decode([CurrencyBreak].self, from: $0) }
        }

        var hasMalformedBalanceBreaks: Bool { balanceBreaksData != nil && decodedBalanceBreaks == nil }

        var leftOutPayments: [LeftOutPayments]? {
            get { leftOutPaymentsData.flatMap { try? JSONDecoder().decode([LeftOutPayments].self, from: $0) } }
            set { leftOutPaymentsData = newValue.flatMap { try? JSONEncoder().encode($0) } }
        }

        init(_ record: LedgerImport) {
            id = record.id
            account = record.account
            fileName = record.fileName
            importedAt = record.importedAt
            earlier = record.earlier
            newCount = record.newCount
            alreadyCount = record.alreadyCount
            markedCount = record.markedCount
            isLeftOut = record.isLeftOut
            balanceBreakFirstDay = record.balanceBreakFirstDay
            balanceBreakLastDay = record.balanceBreakLastDay
            skippedBookedCount = record.skippedBookedCount
            balanceBreaksData = record.balanceBreaks.flatMap { try? JSONEncoder().encode($0) }
            tablesData = record.tables.flatMap { try? JSONEncoder().encode($0) }
            keptOtherCurrency = record.keptOtherCurrency
            sameDayOtherCurrency = record.sameDayOtherCurrency
            changedAmount = record.changedAmount
            newOnImportedDays = record.newOnImportedDays
            fileAccount = record.fileAccount
            leftOutPayments = record.leftOutPayments
        }

        var value: LedgerImport {
            LedgerImport(id: id, account: account, fileName: fileName, importedAt: importedAt, earlier: earlier,
                         newCount: newCount, alreadyCount: alreadyCount, markedCount: markedCount, isLeftOut: isLeftOut,
                         balanceBreakFirstDay: balanceBreakFirstDay, balanceBreakLastDay: balanceBreakLastDay,
                         skippedBookedCount: skippedBookedCount, balanceBreaks: decodedBalanceBreaks,
                         tables: tablesData.flatMap { try? JSONDecoder().decode([FileTable].self, from: $0) },
                         keptOtherCurrency: keptOtherCurrency, sameDayOtherCurrency: sameDayOtherCurrency,
                         changedAmount: changedAmount, newOnImportedDays: newOnImportedDays, fileAccount: fileAccount,
                         leftOutPayments: leftOutPayments)
        }
    }
}

nonisolated enum LedgerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [LedgerSchemaV1.self, LedgerSchemaV2.self, LedgerSchemaV3.self, LedgerSchemaV4.self, LedgerSchemaV5.self, LedgerSchemaV6.self, LedgerSchemaV7.self, LedgerSchemaV8.self, LedgerSchemaV9.self, LedgerSchemaV10.self, LedgerSchemaV11.self,
         LedgerSchemaV12.self]
    }
    /// Earlier stages are lightweight. Versions 2 and 8 only add a model; versions 3–7 and 12 add attributes with defaults (3 and 5 also a model): SwiftData moves the
    /// store on by itself, one stage after the other. Version 4's looks are chosen when the store is opened
    /// (`PhoneLedger.giveOwnCategoriesLooks`), since a lightweight stage cannot compute them.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: LedgerSchemaV1.self, toVersion: LedgerSchemaV2.self),
         .lightweight(fromVersion: LedgerSchemaV2.self, toVersion: LedgerSchemaV3.self),
         .lightweight(fromVersion: LedgerSchemaV3.self, toVersion: LedgerSchemaV4.self),
         .lightweight(fromVersion: LedgerSchemaV4.self, toVersion: LedgerSchemaV5.self),
         .lightweight(fromVersion: LedgerSchemaV5.self, toVersion: LedgerSchemaV6.self),
         .lightweight(fromVersion: LedgerSchemaV6.self, toVersion: LedgerSchemaV7.self),
         .lightweight(fromVersion: LedgerSchemaV7.self, toVersion: LedgerSchemaV8.self),
         .custom(fromVersion: LedgerSchemaV8.self, toVersion: LedgerSchemaV9.self, willMigrate: nil,
                 didMigrate: { context in
             let payments = try context.fetch(FetchDescriptor<LedgerSchemaV9.Payment>())
             for (account, rows) in Dictionary(grouping: payments, by: \.account) {
                 let id = UUID()
                 context.insert(LedgerSchemaV9.ImportRecord(LedgerImport(id: id, account: account, fileName: nil,
                     importedAt: .distantPast, earlier: true, newCount: rows.count, alreadyCount: 0, markedCount: 0)))
                 for payment in rows { payment.keyImports = [payment.key: [id]] }
             }
             try context.save()
         }),
         .custom(fromVersion: LedgerSchemaV9.self, toVersion: LedgerSchemaV10.self, willMigrate: nil,
                 didMigrate: { context in
             try LedgerSchemaV10.migrateImportsAndBalances(in: context)
         }),
         .custom(fromVersion: LedgerSchemaV10.self, toVersion: LedgerSchemaV11.self, willMigrate: nil,
                 didMigrate: { context in
             try LedgerSchemaV11.settleEuro(in: context)
         }),
         .lightweight(fromVersion: LedgerSchemaV11.self, toVersion: LedgerSchemaV12.self)]
    }
}

/// The version the app opens its store with; tests that make a store use it too, so a new version needs no change there.
typealias LedgerSchemaCurrent = LedgerSchemaV12
typealias StoredAccount = LedgerSchemaV11.Account
typealias StoredPayment = LedgerSchemaV11.Payment
typealias StoredChosen = LedgerSchemaV11.Chosen
typealias StoredRule = LedgerSchemaV11.Rule
typealias StoredLayout = LedgerSchemaV11.Layout
typealias StoredReceipt = LedgerSchemaV11.Receipt
typealias StoredShopName = LedgerSchemaV11.ShopName
typealias StoredPaymentName = LedgerSchemaV11.PaymentName
typealias StoredFixedCostExclusion = LedgerSchemaV11.FixedCostExclusion
typealias StoredImport = LedgerSchemaV12.ImportRecord
typealias StoredDeletedImport = LedgerSchemaV11.DeletedImport
typealias StoredFollowUp = LedgerSchemaV11.PendingFollowUp

typealias StoredDeletionGap = LedgerSchemaV11.DeletedBookingSpan
typealias StoredSettings = LedgerSchemaV11.LedgerSettings

nonisolated struct PhoneStorage: Sendable {
    let root: URL

    /// `Application Support/Aresium/`.
    static var standard: PhoneStorage {
        PhoneStorage(root: URL.applicationSupportDirectory.appending(path: "Aresium", directoryHint: .isDirectory))
    }

    static let storeName = "ledger.store"
    private static let log = Logger(subsystem: "de.ares-empire.aresium", category: "storage")

    /// The store's folder: `<root>/local/`. (Ares account ids, the old folders' names, are 15 letters and digits, so
    /// "local" is never one of them.)
    var directory: URL { root.appending(path: "local", directoryHint: .isDirectory) }

    var storeURL: URL { directory.appending(path: Self.storeName) }

    var hasStore: Bool { FileManager.default.fileExists(atPath: storeURL.path) }

    var bankOutboxURL: URL { root.appending(path: "bank-outbox.json") }

    /// Opens (or creates) the phone's store, after moving an older per-account store over (`moveOldStore`). Call off the
    /// main actor: the ledger then works on its own.
    func open() throws -> PhoneLedger {
        try moveOldStore()
        let manager = FileManager.default
        if manager.fileExists(atPath: directory.path) {
            try manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
        } else {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                        attributes: [.protectionKey: FileProtectionType.complete])
        }
        let schema = Schema(versionedSchema: LedgerSchemaCurrent.self)
        let configuration = ModelConfiguration("Aresium", schema: schema, url: storeURL,
                                               allowsSave: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: LedgerMigrationPlan.self,
                                           configurations: configuration)
        // One's own categories made before version 4 get their looks now, in the order they were made.
        let opening = ModelContext(container)
        opening.autosaveEnabled = false
        try PhoneLedger.giveOwnCategoriesLooks(in: opening)
        try PhoneLedger.giveCategoriesSides(in: opening)
        try PhoneLedger.giveAmountsTheirHome(in: opening)
        if opening.hasChanges { try opening.save() }
        // New files inherit the folder's protection; the ones SQLite made before (or an older store's) get it here.
        for file in (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
            try? manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: file.path)
        }
        return PhoneLedger(modelContainer: container)
    }

    /// Deletes everything in the storage folder but the lock's install marker (`LockInstallMarker`): the phone's store,
    /// any older per-account store left behind by the moving over (with a store file or not), files left by
    /// interrupted writes, hidden ones included, and the bank outbox, so nothing of Aresium's payments stays on the
    /// iPhone (the privacy policy promises that for this action). Folders go first and the outbox last, so it is kept
    /// when removing the ledger fails. Then lists the folder again and throws (`NotDeleted`) unless only the marker is
    /// left; a folder that is not there counts as deleted, one that can't be listed does not. Only Settings → "Delete
    /// Aresium data on this iPhone" and the lock's "Forgot the code?" call this; logging out, leaving Aresium and
    /// deleting the Ares account never do.
    func delete() throws {
        do {
            guard try FilePresence.exists(root) else { return }
            let entries = try remaining()
            let outbox = entries.filter { $0.lastPathComponent == bankOutboxURL.lastPathComponent }
            let folders = try entries.filter { try isFolder($0) }
            let files = entries.filter { !folders.contains($0) && !outbox.contains($0) }
            for entry in folders + files + outbox { try FilePresence.remove(entry) }
            let left = try remaining()
            guard left.isEmpty else {
                Self.log.error("\(left.count, privacy: .public) items in the storage folder were not deleted")
                throw NotDeleted()
            }
        } catch let error as NotDeleted {
            throw error
        } catch {
            Self.log.error("Aresium's data was not deleted: \(String(describing: error), privacy: .public)")
            throw NotDeleted()
        }
    }

    /// Everything in the storage folder but the lock's install marker, hidden entries included; throws when the folder
    /// can't be listed.
    private func remaining() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [])
            .filter { $0.lastPathComponent != LockInstallMarker.fileName }
    }

    /// A folder itself, never one a link points to.
    private func isFolder(_ url: URL) throws -> Bool {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return attributes[.type] as? FileAttributeType == .typeDirectory
    }

    /// Something of Aresium's data on this iPhone could not be deleted, or it could not be told whether it was.
    nonisolated struct NotDeleted: LocalizedError, Equatable {
        var errorDescription: String? {
            String(localized: "Aresium couldn’t delete all of its data on this iPhone. Try again.")
        }
    }

    // MARK: moving an older store over

    /// What `moveOldStore` did.
    enum Move: Equatable {
        /// The phone's store exists already, or there is no older one: nothing moved.
        case nothing
        /// The older store in this folder became the phone's store; `leftBehind` older stores stay as they are.
        case moved(from: String, leftBehind: Int)
    }

    /// Before the phone's store exists: an older per-account store (`<root>/<account id>/ledger.store`) becomes it, by
    /// moving its folder (never a copy, so the data is never twice on the phone). With several, the most recently
    /// changed one moves (its newest file decides) and the others stay untouched, where an update could still reach them.
    @discardableResult
    func moveOldStore() throws -> Move {
        guard !hasStore else { return .nothing }
        let candidates = oldStores()
        guard let newest = candidates.max(by: { $0.changed < $1.changed }) else { return .nothing }
        let manager = FileManager.default
        // A folder without a store file holds nothing that opens (left from a store deleted half-way): it makes room.
        if manager.fileExists(atPath: directory.path) { try manager.removeItem(at: directory) }
        try manager.moveItem(at: newest.folder, to: directory)
        let others = candidates.count - 1
        Self.log.notice("an older per-account store became this iPhone's store; \(others, privacy: .public) other per-account stores stay untouched")
        return .moved(from: newest.folder.lastPathComponent, leftBehind: others)
    }

    /// Every older per-account store: a folder in `root` other than `local` with a store file, and when its newest file
    /// last changed.
    func oldStores() -> [(folder: URL, changed: Date)] {
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey]
        guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: keys,
                                                             options: [.skipsHiddenFiles]) else { return [] }
        return folders.compactMap { folder in
            guard folder.lastPathComponent != directory.lastPathComponent,
                  (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  manager.fileExists(atPath: folder.appending(path: Self.storeName).path) else { return nil }
            let files = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
            let changed = files.compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
                .max() ?? .distantPast
            return (folder, changed)
        }
    }
}
