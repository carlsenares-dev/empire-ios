import Foundation

/// A shop's name as the payment lists show it, made from the bank's text for a payment. In order:
/// 1. what follows "//" goes (a card payment's town or branch: "SHOP//TOWN/DE");
/// 2. a payment service's prefix goes ("PAYPAL *", "SUMUP *", "SQ *", "ZTL*", "IZ *", …), and a card's ("VISA ");
/// 3. words in brackets go ("(Europe)");
/// 4. the name ends before the first reference: a word starting with "#", a word with four digits or more, a number of
///    three digits or more, a word such as "Nr", "Ref", "Fil", "Filiale", or a "*" inside a word (an order number
///    follows it: "SHOP*AB12CD");
/// 5. the name ends before a legal form after its first word ("GmbH", "UAB", "S.a.r.l.", "S.C.A.", "Ltd", "B.V.", …);
/// 6. a chain the list knows (`chains`) is shown by its brand alone (what follows is a slogan, a branch or a town); a
///    brand that is also a word or a name ("PENNY", "SHELL") only alone or before the chain's own words ("MARKT");
/// 7. a country code, "&" or punctuation at the end goes;
/// 8. text written all in capitals is shown in title case: words of one or two letters and three-letter words without a
///    vowel stay capitals ("EU", "DHL"), small words ("am", "und", "of") are lower case after the first word.
/// Where nothing is left, the bank's text as it is (trimmed). Names the person gave a payment are never changed
/// (`shown(_:of:)`). The rule has no language: German and English bank texts go through the same steps.
nonisolated enum MerchantNameRule {
    /// The name a payment list shows for a payment titled `title`: the bank's text made clean; a name the person gave,
    /// a receipt's name, a covered payment's or a transfer's as it is.
    static func shown(_ title: String, of transaction: Transaction) -> String {
        shown(title, ownName: keepsName(transaction))
    }

    /// A payment whose name stays as it is: one the person gave, a receipt's, a covered payment's, and a transfer's (in
    /// euros, counted on neither side: own transfers, savings), which is often a person's or an account's name.
    static func keepsName(_ transaction: Transaction) -> Bool {
        transaction.isOwnName == true || transaction.receiptId != nil || transaction.coveredBy != nil
            || (transaction.countsOnNoSide && !transaction.isForeignCurrency)
    }

    /// `title` made clean, or as it is where it is a name of one's own.
    static func shown(_ title: String, ownName: Bool) -> String { ownName ? title : clean(title) }

    static func clean(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = trimmed
        if let cut = text.range(of: "//") { text = String(text[..<cut.lowerBound]) }
        text = text.replacingOccurrences(of: servicePrefix, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: cardPrefix, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
        var words: [String] = []
        for word in text.split(whereSeparator: \.isWhitespace).map(String.init) {
            if isReference(word) { break }
            if !words.isEmpty, isLegalForm(word) { break }
            if let star = word.firstIndex(of: "*") {
                if star > word.startIndex { words.append(String(word[..<star])) }
                break
            }
            words.append(word)
        }
        if let chain = chain(words) { return chain }
        while words.count > 1, let last = words.last, endsName(last) { words.removeLast() }
        let edges = CharacterSet(charactersIn: ",.;:-*/&").union(.whitespaces)
        let name = titleCased(words.joined(separator: " ")).trimmingCharacters(in: edges)
        return name.isEmpty ? trimmed : name
    }

    private static let servicePrefix = #"^\s*(?:PAYPAL|PP[0-9.]*|SUMUP|SQ|ZTL|ZETTLE|IZ|STRIPE|KLARNA)\s*\*\s*"#
    private static let cardPrefix = #"^\s*(?:VISA|MASTERCARD|GIROCARD)\s+(?=\S)"#
    private static let legalForms: Set<String> = [
        "gmbh", "mbh", "ag", "kg", "ohg", "ug", "ek", "eg", "se", "kgaa", "gbr", "gesmbh", "ltd", "limited", "llc", "inc",
        "corp", "plc", "bv", "nv", "sa", "sarl", "sas", "sca", "sl", "srl", "uab", "oy", "aps",
    ]
    private static let referenceWords: Set<String> = ["nr", "ref", "kdnr", "kundennr", "fil", "filiale", "rgnr", "mandat"]

    /// Well-known chains by the bank's spelling of their first word, or of their first two words run together, without
    /// case, accents or punctuation; each shown by its brand. Supermarkets, drugstores, fuel, transport, streaming and
    /// online shops; those also a word or a name in `ambiguous`. "Kornblick" and "Tankpunkt" are the made-up chains of the
    /// sample data.
    static let chains: [String: String] = [
        // Supermarkets
        "aldi": "Aldi", "lidl": "Lidl", "rewe": "REWE", "edeka": "EDEKA", "netto": "Netto", "penny": "Penny",
        "kaufland": "Kaufland", "norma": "Norma", "tegut": "tegut", "globus": "Globus", "alnatura": "Alnatura",
        "spar": "Spar", "billa": "Billa", "hofer": "Hofer", "jumbo": "Jumbo", "albertheijn": "Albert Heijn",
        "carrefour": "Carrefour", "tesco": "Tesco", "sainsburys": "Sainsbury's", "asda": "Asda",
        "morrisons": "Morrisons", "waitrose": "Waitrose", "walmart": "Walmart", "costco": "Costco",
        "wholefoods": "Whole Foods", "kornblick": "Kornblick",
        // Drugstores
        "dm": "dm", "rossmann": "Rossmann", "budni": "Budni", "boots": "Boots", "superdrug": "Superdrug",
        "walgreens": "Walgreens", "cvs": "CVS",
        // Fuel
        "aral": "Aral", "shell": "Shell", "esso": "Esso", "jet": "JET", "omv": "OMV", "bp": "BP", "agip": "Agip",
        "eni": "Eni", "texaco": "Texaco", "totalenergies": "TotalEnergies", "tankpunkt": "Tankpunkt",
        // Transport
        "deutschebahn": "Deutsche Bahn", "flixbus": "FlixBus", "flixtrain": "FlixTrain", "uber": "Uber",
        "bolt": "Bolt", "lufthansa": "Lufthansa", "eurowings": "Eurowings", "ryanair": "Ryanair",
        "easyjet": "easyJet", "sixt": "Sixt", "trainline": "Trainline", "blablacar": "BlaBlaCar",
        // Streaming
        "netflix": "Netflix", "spotify": "Spotify", "disney": "Disney+", "dazn": "DAZN", "audible": "Audible",
        "deezer": "Deezer", "crunchyroll": "Crunchyroll", "joyn": "Joyn",
        // Online shops
        "amazon": "Amazon", "amzn": "Amazon", "ebay": "eBay", "zalando": "Zalando", "aboutyou": "About You",
        "temu": "Temu", "shein": "Shein", "aliexpress": "AliExpress", "etsy": "Etsy", "ikea": "IKEA",
        "mediamarkt": "MediaMarkt", "lieferando": "Lieferando", "wolt": "Wolt", "deliveroo": "Deliveroo",
        "applecom": "Apple", "applecombill": "Apple",
    ]
    /// Brands that are also a common word or name: the chain only alone or before the chain's own words (`chain`).
    private static let ambiguous: Set<String> = [
        "penny", "norma", "hofer", "bolt", "sixt", "shell", "jet", "spar", "globus", "jumbo", "boots", "netto",
    ]
    /// Words that follow a brand in its chain's own bank texts: a slogan's, the kind of shop.
    private static let chainWords: Set<String> = [
        "sagt", "danke", "markt", "marken", "discount", "markendiscount", "supermarkt", "supermarket", "superstore",
        "store", "stores", "express", "station", "servicestation", "tankstelle", "tankstation",
    ]
    private static let countryCodes: Set<String> = ["DE", "DEU", "AT", "AUT", "NL", "NLD", "LU", "LUX", "IE", "IRL", "FR",
                                                    "BE", "GB", "UK", "US", "USA", "CH", "ES", "IT"]
    private static let smallWords: Set<String> = ["am", "im", "an", "auf", "bei", "der", "die", "das", "und", "von", "vom",
                                                  "zum", "zur", "the", "and", "of", "for"]

    private static func folded(_ word: some StringProtocol) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter(\.isLetter)
    }

    private static func isReference(_ word: String) -> Bool {
        if word.hasPrefix("#") { return true }
        let digits = word.filter(\.isNumber).count
        if digits >= 4 { return true }
        if digits >= 3, word.allSatisfy({ $0.isNumber || ".-/".contains($0) }) { return true }
        return referenceWords.contains(folded(word))
    }

    /// A legal form; "S.p.A." only with its dots or as "SpA", since "Spa" is also a word.
    private static func isLegalForm(_ word: String) -> Bool {
        let form = folded(word)
        if form == "spa" { return word.contains(".") || word == "SpA" }
        return legalForms.contains(form)
    }

    /// The brand of a chain the list knows: by the first two words run together ("MEDIA MARKT"), by the first word
    /// ("NETFLIX.COM", "REWE-MARKT", "APPLE.COM/BILL": also by its letters before ".", "-" or "/").
    private static func chain(_ words: [String]) -> String? {
        guard let first = words.first else { return nil }
        if words.count > 1, let brand = chains[folded(first) + folded(words[1])] { return brand }
        let word = folded(first)
        if let brand = chains[word] {
            // A brand that is also a word or a name ("PENNY LANE", "SHELL SAVINGS"): the chain only alone (before a
            // reference or the card's town) or before the chain's own words ("PENNY SAGT DANKE", "SHELL STATION").
            guard ambiguous.contains(word) else { return brand }
            return words.dropFirst().allSatisfy(isChainWord) ? brand : nil
        }
        let lead = first.split(whereSeparator: { ".-/".contains($0) }).first ?? ""
        return lead.isEmpty ? nil : chains[folded(lead)]
    }

    /// A word of a chain's own bank texts after its brand: a slogan's or the kind of shop, a country code, punctuation.
    private static func isChainWord(_ word: String) -> Bool {
        chainWords.contains(folded(word)) || countryCodes.contains(word) || folded(word).isEmpty
    }

    /// A last word that is no part of a name: a country code in capitals, or only punctuation.
    private static func endsName(_ word: String) -> Bool {
        if countryCodes.contains(word) { return true }
        return folded(word).isEmpty && !word.contains(where: \.isNumber)
    }

    private static func titleCased(_ text: String) -> String {
        guard !text.contains(where: \.isLowercase) else { return text }
        let vowels = Set("AEIOUÄÖÜY")
        return text.split(separator: " ").enumerated().map { index, word -> String in
            let lower = word.lowercased()
            if index > 0, smallWords.contains(lower) { return lower }
            let letters = word.filter(\.isLetter)
            if letters.count <= 2 || (letters.count == 3 && !letters.contains(where: vowels.contains)) { return String(word) }
            return word.split(separator: "-", omittingEmptySubsequences: false)
                .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }.joined(separator: "-")
        }.joined(separator: " ")
    }
}
