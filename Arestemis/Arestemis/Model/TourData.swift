import Foundation

enum TourData {
    /// The searches' ids, in the Hunts list's order.
    static let flat = 1, thing = 2, watch = 3, monitor = 4
    /// The name a made-up application text is signed with.
    static let name = "Alex"

    static func content(now: Date = .now, language: AppLanguage = .current) throws -> SampleContent {
        let words = Words(language: language)
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ type: T.Type, _ object: Any) throws -> T {
            try decoder.decode(type, from: JSONSerialization.data(withJSONObject: object))
        }
        let times = Times(now: now)
        let hunts: [[String: Any]] = [flatCard(words, times), thingCard(times), watchCard(words, times),
                                      monitorCard(times)]
        let overview: [String: Any] = [
            "version": 2,
            "me": ["id": "tour", "name": name],
            "hunt": hunts[0]["hunt"]!,
            "sources": ["wg_gesucht", "kleinanzeigen", "immowelt", "immoscout24", "ebay"].map { source in
                ["source": source, "name": siteNames[source]!, "state": "ok", "checked": times.lastScan,
                 "note": NSNull()]
            },
            "last_scan": times.lastScan,
            "counts": ["new": 0, "today": 0, "saved": 0, "applied": 0],    // counted by the sample server
            "latest": [],
            "hunts": hunts,
        ]
        return SampleContent(overview: try decode(Overview.self, overview),
                             matches: try decode([Match].self, matches(words, times)),
                             rejected: try decode([Rejected].self, rejected(words, times)),
                             settings: try decode(Settings.self, [
                                "application_mode": "ai", "own_text": "", "application_notes": "", "about_me": "",
                                "notify": ["push": true, "time_sensitive": true],
                             ]),
                             kinds: try decode([OfferedKind].self, kinds(language)),
                             places: [],
                             histories: [monitor: try history(now: now)],
                             application: { listing, name in words.application(title: listing.title, name: name) })
    }

    // MARK: the searches

    private static let siteNames = ["wg_gesucht": "WG-Gesucht", "kleinanzeigen": "Kleinanzeigen",
                                    "immowelt": "Immowelt", "immoscout24": "ImmoScout24", "ebay": "eBay"]
    private static let flatSites = ["wg_gesucht", "kleinanzeigen", "immowelt", "immoscout24"]
    private static let quarzau: [String: Any] = ["id": "wg:9901", "name": "Quarzau", "region": "Beispielland",
                                                "sources": flatSites]
    private static let mondtal: [String: Any] = ["id": "wg:9902", "name": "Mondtal bei Quarzau", "region": "Beispielland",
                                                  "sources": flatSites]
    private static let cantina = "https://menu.example.invalid/cantina/speiseplan/demo.html"
    private static let consolePage = "https://console.example.invalid/demo/console"

    private static func hunt(_ id: Int, _ kind: String, name: String?, search: [String: Any], _ times: Times,
                             lastScan: String? = nil) -> [String: Any] {
        ["id": id, "kind": kind, "name": name ?? NSNull(), "active": true, "search": search,
         "created": times.ago(days: 9), "updated": times.ago(days: 9), "activated": times.ago(days: 9),
         "last_scan": lastScan ?? times.lastScan]
    }

    private static func card(_ hunt: [String: Any], sources: [String] = [], page: Any = NSNull(),
                             price: Any = NSNull()) -> [String: Any] {
        ["hunt": hunt, "counts": ["new": 0, "today": 0, "saved": 0, "applied": 0], "sources": sources,
         "slowed": false, "page": page, "price": price]
    }

    private static func flatCard(_ words: Words, _ times: Times) -> [String: Any] {
        card(hunt(flat, "flat", name: nil, search: [
            "kinds": ["flat", "wg"], "people": 1, "flatmates_max": 2, "places": [quarzau, mondtal],
            "districts": ["Mintpark", "Glasufer"], "sqm_min": 37, "sqm_max": NSNull(), "room_sqm_min": 17,
            "room_sqm_max": NSNull(), "rooms_min": NSNull(), "rent_cold_min": NSNull(), "rent_cold_max": NSNull(),
            "rent_warm_min": 315, "rent_warm_max": 1230, "move_in_from": times.moveIn, "move_in_until": times.moveInUntil,
            "sublet": "exclude", "extra": words.string("A balcony would be nice, not on the ground floor"),
            "sources": flatSites,
        ], times), sources: flatSites)
    }

    private static func thingCard(_ times: Times) -> [String: Any] {
        card(hunt(thing, "item", name: nil, search: [
            "query": "Nimble Works Cirra", "exclude": [], "price_min": NSNull(), "price_max": 468, "vb_over_max": 45,
            "condition_min": NSNull(), "for_parts": false, "auctions": true, "delivery": "either", "places": [mondtal],
            "radius_km": 20, "seller": "any", "extra": "", "sources": ["kleinanzeigen", "ebay"],
        ], times), sources: ["kleinanzeigen", "ebay"])
    }

    /// The Cantina's menu, read twice a day: is there risotto this week?
    private static func watchCard(_ words: Words, _ times: Times) -> [String: Any] {
        card(hunt(watch, "watch", name: words.string("Risotto at the Cantina"), search: [
            "url": cantina, "change": words.string("there is risotto this week"), "every": 720,
        ], times, lastScan: times.ago(hours: 3)), page: [
            "page_title": words.string("Cantina Mondtal menu"), "host": "menu.example.invalid",
            "now": words.risotto, "read": "ok", "checked": times.ago(hours: 3), "changed": times.ago(days: 1),
            "note": NSNull(),
        ])
    }

    private static func monitorCard(_ times: Times) -> [String: Any] {
        card(hunt(monitor, "price", name: nil, search: [
            "url": consolePage, "history": true, "alarm": ["below": 450.0, "back_in_stock": true], "every": 60,
        ], times, lastScan: times.ago(minutes: 2)), price: [
            "product": "Pixeluna Switch 2", "host": "console.example.invalid", "price": 449.0,
            "currency": "EUR", "availability": "in_stock", "source": "shop", "read": "ok", "checked": times.ago(minutes: 2),
            "note": NSNull(), "low_30d": 449.0, "high_30d": 480.25, "since": times.ago(days: 365),
        ])
    }

    // MARK: the listings

    private static func listing(source: String, title: String, url: String, city: String? = nil,
                                description: String = "", flat: [String: Any] = [:], item: Any = NSNull(),
                                page: Any = NSNull(), priceChange: Any = NSNull(), posted: Any = NSNull())
        -> [String: Any] {
        var listing: [String: Any] = [
            "source": source, "source_name": siteNames[source] ?? URLComponents(string: url)?.host ?? source,
            "url": url, "title": title, "kind": NSNull(), "rent_warm": NSNull(), "rent_cold": NSNull(),
            "sqm": NSNull(), "rooms": NSNull(), "flatmates": NSNull(), "city": city ?? NSNull(), "district": NSNull(),
            "address": NSNull(), "available_from": NSNull(), "available_until": NSNull(), "furnished": NSNull(),
            "posted": posted, "image_url": NSNull(), "description": description, "item": item, "page": page,
            "price_change": priceChange,
        ]
        listing.merge(flat) { _, new in new }
        return listing
    }

    private static func match(_ id: Int, hunt: Int, state: String = "new", found: String, listing: [String: Any],
                              reason: String, warnings: [String] = []) -> [String: Any] {
        ["id": id, "hunt_id": hunt, "state": state, "found": found, "listing": listing, "reason": reason,
         "warnings": warnings, "application": NSNull(), "at_start": false, "over_max": NSNull()]
    }

    private static func chair(price: Int, kind: String, shipping: String, cost: Any = NSNull(), condition: String,
                              distance: Any = NSNull(), bids: Any = NSNull(), ends: Any = NSNull()) -> [String: Any] {
        ["price": price, "price_kind": kind, "shipping": shipping, "shipping_cost": cost, "condition": condition,
         "condition_label": NSNull(), "seller": "private", "distance_km": distance, "reserved": false, "bids": bids,
         "ends": ends]
    }

    private static func matches(_ words: Words, _ times: Times) -> [[String: Any]] {
        [
            match(101, hunt: flat, found: times.ago(minutes: 3), listing: listing(
                source: "immoscout24", title: words.string("Bright 2-room flat with balcony in Mintpark"),
                url: "https://immobilienscout24.example.invalid/expose/90000101", city: "Quarzau",
                description: words.string("Two bright rooms and a balcony overlooking a fictional sculpture garden. There is a reading nook beside the kitchen."),
                // Furnished is not stated, so step 6's "–" is on the page.
                flat: ["kind": "flat", "rent_warm": 934, "rent_cold": 717, "sqm": 42, "rooms": 2, "district": "Mintpark",
                       "address": "Fabelsternstraße", "available_from": times.moveIn],
                posted: times.ago(minutes: 4)),
                  reason: words.string("Two rooms with a balcony in Mintpark, under your warm rent limit and free when you want to move in."),
                  warnings: [words.string("The listing does not say how much the deposit is.")]),
            // Three office chairs.
            match(201, hunt: thing, found: times.ago(minutes: 25), listing: listing(
                source: "ebay", title: words.string("Nimble Works Cirra office chair, model Q, auction"),
                url: "https://ebay.example.invalid/itm/900000000201", city: "Kometenau",
                description: words.string("Model Q, original armrests, a few marks on the base."),
                item: chair(price: 310, kind: "auction", shipping: "yes", cost: 25.25, condition: "good", bids: 7,
                            ends: times.ahead(hours: 2)),
                posted: times.ago(minutes: 30)),
                  reason: words.string("A Cirra in model Q; the bid is still well under your limit.")),
            match(202, hunt: thing, found: times.ago(hours: 2), listing: listing(
                source: "kleinanzeigen", title: words.string("Nimble Works Cirra, model Q, like new"),
                url: "https://kleinanzeigen.example.invalid/s-anzeige/cirra/9000000202", city: "Mondtal",
                description: words.string("Barely used, from a home office. Pickup in Mondtal."),
                item: chair(price: 400, kind: "fixed", shipping: "pickup_only", condition: "like_new", distance: 5),
                posted: times.ago(hours: 2)),
                  reason: words.string("A Cirra in model Q under your price limit, 5 km away.")),
            match(203, hunt: thing, found: times.ago(hours: 5), listing: listing(
                source: "kleinanzeigen", title: words.string("Cirra office chair with adjustable armrests"),
                url: "https://kleinanzeigen.example.invalid/s-anzeige/cirra/9000000203", city: "Quarzau",
                description: words.string("Model Q, black. Shipping possible."),
                item: chair(price: 420, kind: "negotiable", shipping: "yes", cost: 39.0, condition: "good"),
                posted: times.ago(hours: 5)),
                  reason: words.string("A Cirra that ships, a little under your limit.")),
            // The menu changed: risotto on Tuesday.
            match(301, hunt: watch, found: times.ago(days: 1), listing: listing(
                source: "page", title: words.string("Cantina Mondtal menu"), url: cantina,
                page: ["added": [words.risotto], "removed": [words.string("Tuesday: vegetable lasagne")],
                       "now": words.risotto]),
                  reason: words.string("Risotto with peas on Tuesday")),
            // The console fell under the alarm's price.
            match(401, hunt: monitor, found: times.ago(hours: 1), listing: listing(
                source: "page", title: "Pixeluna Switch 2", url: consolePage,
                priceChange: ["old": 480.25, "new": 449.0, "currency": "EUR", "availability": "in_stock",
                              "kind": "below"]),
                  reason: words.alarm(product: "Pixeluna Switch 2", new: 449.0, old: 480.25)),
        ]
    }

    private static func rejected(_ words: Words, _ times: Times) -> [[String: Any]] {
        [
            ["id": 501, "hunt_id": flat, "found": times.ago(hours: 6), "listing": listing(
                source: "immoscout24", title: words.string("Furnished 1-room flat, Glasufer"),
                url: "https://immobilienscout24.example.invalid/expose/90000501", city: "Quarzau",
                description: words.string("Furnished, for a limited time only."),
                flat: ["kind": "flat", "rent_warm": 950, "sqm": 30, "rooms": 1, "district": "Glasufer",
                       "available_from": times.moveIn, "available_until": times.subletEnd, "furnished": true],
                posted: times.ago(hours: 6)),
             "reason": words.string("A sublet with an end date; you excluded sublets.")],
            ["id": 502, "hunt_id": flat, "found": times.ago(hours: 20), "listing": listing(
                source: "kleinanzeigen", title: words.string("Swap: my 2 rooms in Mintpark for 3 rooms"),
                url: "https://kleinanzeigen.example.invalid/s-anzeige/tausch/3000000502", city: "Quarzau",
                description: words.string("Flat swap: I offer 2 rooms and am looking for 3."),
                flat: ["kind": "flat", "rent_warm": 890, "sqm": 45, "rooms": 2, "district": "Mintpark"],
                posted: times.ago(hours: 20)),
             "reason": words.string("A flat swap, not a flat to rent.")],
        ]
    }

    // MARK: the kinds and the price history

    private static func kinds(_ language: AppLanguage) -> [[String: Any]] {
        func site(_ source: String, _ name: String, auctions: Bool = false, delivery: String = "both") -> [String: Any] {
            ["source": source, "name": name, "ready": true, "auctions": auctions, "delivery": delivery]
        }
        return [
            ["kind": "flat", "name": SearchKind.flat.choiceTitle(language: language),
             "sources": flatSites.map { site($0, siteNames[$0]!) }],
            ["kind": "item", "name": SearchKind.item.choiceTitle(language: language),
             "sources": [site("kleinanzeigen", "Kleinanzeigen"), site("ebay", "eBay", auctions: true),
                         site("mydealz", "mydealz", delivery: "shipping"), site("bikemarkt", "MTB-News Bikemarkt"),
                         site("ikea_preowned", "IKEA Preowned", delivery: "pickup"),
                         site("vinted", "Vinted", delivery: "shipping")]],
            ["kind": "price", "name": SearchKind.price.choiceTitle(language: language), "sources": []],
            ["kind": "watch", "name": SearchKind.watch.choiceTitle(language: language), "sources": []],
        ]
    }

    /// The console's year of prices: the contract's sample history (numbers only), moved to end an hour ago.
    private static func history(now: Date) throws -> [PricePoint] {
        let raw = try ArestemisSamples.decode(Prices.self, from: "prices-9")
        guard let last = raw.points.last.flatMap({ Timestamp.parse($0.at) }) else { return raw.points }
        let shift = now.addingTimeInterval(-3600).timeIntervalSince(last)
        return try ArestemisSamples.decode(Prices.self, from: "prices-9", shift: shift).points
    }

    // MARK: words and times

    /// The tour's words in one language.
    private struct Words {
        let language: AppLanguage

        func string(_ key: LocalizedStringResource) -> String { language.string(key) }

        /// The menu's line now.
        var risotto: String { string("Tuesday: risotto with peas") }

        func alarm(product: String, new: Double, old: Double) -> String {
            let new = PriceWords.money(new, language: language), old = PriceWords.money(old, language: language)
            return language.string("\(product): \(new) (was \(old))")
        }

        /// A made-up application text for a flat, in the app's language.
        func application(title: String, name: String) -> String {
            language.string("Hello,\n\nI read your listing “\(title)” with great interest. Could you share a floor plan?\n\nI would be glad to come to a viewing.\n\nBest regards\n\(name)")
        }
    }

    /// The tour's moments around `now`, as the server writes them.
    private struct Times {
        let now: Date

        var lastScan: String { ago(seconds: 40) }
        func ago(seconds: TimeInterval) -> String { ArestemisSamples.iso(now.addingTimeInterval(-seconds)) }
        func ago(minutes: Double) -> String { ago(seconds: minutes * 60) }
        func ago(hours: Double) -> String { ago(seconds: hours * 3600) }
        func ago(days: Double) -> String { ago(seconds: days * 86_400) }
        func ahead(hours: Double) -> String { ArestemisSamples.iso(now.addingTimeInterval(hours * 3600)) }

        /// Moving in: the first of next month, until the first of the month two after; a sublet ends four months on.
        var moveIn: String { firstOfMonth(after: 1) }
        var moveInUntil: String { firstOfMonth(after: 3) }
        var subletEnd: String { firstOfMonth(after: 5) }

        private func firstOfMonth(after months: Int) -> String {
            let calendar = Calendar.app
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
            return DateOnly.string(calendar.date(byAdding: .month, value: months, to: start) ?? start)
        }
    }
}
