import Foundation

#if DEBUG
nonisolated enum DebugLaunch {
    static var isTesting: Bool {
        NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// `-importFile <path>`, once per file: files imported at launch as if picked, in the person's own store too.
    static func importFiles(_ arguments: [String] = LaunchArguments.current) -> [URL] {
        zip(arguments, arguments.dropFirst()).filter { $0.0 == "-importFile" }.map { URL(filePath: $0.1) }
    }
}

/// The arguments a made-up store is filled by: the launch's, or a test's own.
nonisolated enum SampleLaunch {
    @TaskLocal static var arguments: [String]?

    static var current: [String] { arguments ?? LaunchArguments.current }

    /// What follows the argument; nil when it isn't there, or is the last one.
    static func value(_ name: String) -> String? {
        let all = current
        guard let index = all.firstIndex(of: name), all.indices.contains(index + 1) else { return nil }
        return all[index + 1]
    }
}
#endif

/// The home currency of a made-up store: `-homeCurrency <CODE>` beside `-samplePhone` or `-samplePhoneEmpty`, else the
/// euro. Its files and drafts are in it, and an empty one is proposed it. Every other launch, and so the person's own
/// store, has none, whatever its arguments say; a Release build never has one.
nonisolated enum SampleHome {
    #if DEBUG
    static var currency: HomeCurrency? {
        do { return try asked(by: SampleLaunch.current) }
        catch { fatalError("\(error)") }
    }

    /// What the files and drafts are in.
    static var written: HomeCurrency { currency ?? .euro }

    /// The code after `-homeCurrency` can't be a home currency, or is missing.
    struct Unusable: Error, Equatable, CustomStringConvertible {
        let code: String
        var description: String { "-homeCurrency \(code): Aresium can't add up in this. It takes a code such as GBP or JPY." }
    }

    static func asked(by arguments: [String]) throws(Unusable) -> HomeCurrency? {
        guard arguments.contains("-samplePhone") || arguments.contains("-samplePhoneEmpty") else { return nil }
        guard let index = arguments.firstIndex(of: "-homeCurrency") else { return .euro }
        let code = arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
        guard let currency = HomeCurrency(code) else { throw Unusable(code: code) }
        return currency
    }

    /// Two currencies that aren't the home one, for payments no total counts.
    static var foreign: (first: String, second: String) {
        let codes = ["CHF", "USD", "EUR"].filter { $0 != written.code }
        return (codes[0], codes[1])
    }

    // MARK: the made-up amounts

    /// The samples are written down in euros. A currency without decimals has as many units as another has cents (45.00
    /// becomes 4500), so a rent stays a rent.
    static func amount(_ euros: Double) -> Double { written.decimals == 0 ? (euros * 100).rounded() : euros }

    /// The same in hundredths, as the store counts.
    static func hundredths(_ cents: Int) -> Int { written.decimals == 0 ? cents * 100 : cents }

    /// A file's or a receipt's text in the home currency: every "EUR", and, for one without decimals, every amount with
    /// two of them ("1.234,56", and "1234.56" between XML tags). `keepsCents` writes ",00" there all the same
    /// ("123.456,00"), where the reader has to find the amounts by itself: it doesn't take plain whole numbers for them.
    static func text(_ euros: String, keepsCents: Bool = false) -> String {
        guard written != .euro else { return euros }
        let text = euros.replacing(/\bEUR\b/, with: written.code)
        guard written.decimals == 0 else { return text }
        return text.replacing(/(?:[0-9]{1,3}(?:\.[0-9]{3})+|[0-9]+),[0-9]{2}(?![0-9%])/) { amount in
            let units = units(amount.output)
            return keepsCents ? units.formatted(.number.locale(Locale(identifier: "de_DE"))) + ",00" : String(units)
        }
        .replacing(/>([0-9]+\.[0-9]{2})</) { ">\(units($0.output.1))<" }
    }

    /// "1.234,56" as 123456.
    private static func units(_ amount: Substring) -> Int { Int(amount.filter(\.isNumber)) ?? 0 }

    static func file(_ euros: ImportFile, keepsCents: Bool = false) -> ImportFile {
        guard written != .euro, let text = String(data: euros.data, encoding: .utf8) else { return euros }
        return ImportFile(name: euros.name, data: Data(self.text(text, keepsCents: keepsCents).utf8))
    }
    #else
    static let currency: HomeCurrency? = nil
    #endif
}
