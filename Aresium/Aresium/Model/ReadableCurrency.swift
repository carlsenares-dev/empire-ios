import Foundation

/// Every currency a file or a receipt may carry, home currency or not (the engine's `isReadableCurrency`).
nonisolated enum ReadableCurrency {
    /// By code: ISO 4217's currencies, and the Bulgarian lev of older files.
    static let codes: [String] = """
        AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BGN BHD BIF BMD BND BOB BRL BSD BTN BWP BYN BZD CAD CDF
        CHF CLP CNY COP CRC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GNF GTQ GYD
        HKD HNL HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR KMF KPW KRW KWD KYD KZT LAK LBP LKR LRD
        LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK
        PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP SLE SOS SRD SSP STN SVC SYP SZL THB TJS
        TMT TND TOP TRY TTD TWD TZS UAH UGX USD UYU UZS VED VES VND VUV WST XAF XCD XCG XOF XPF YER ZAR ZMW ZWG
        """.split(whereSeparator: \.isWhitespace).map(String.init)

    /// "Swiss Franc (CHF)" / "Schweizer Franken (CHF)"; the code alone where the platform has no name for it.
    static func name(of code: String, language: AppLanguage = .current) -> String {
        let name = HomeCurrency.name(of: code, language: language)
        return name == code ? code : "\(name) (\(code))"
    }

    /// The codes whose name or code holds every word of `text`, whatever its case and accents; all of them for no text.
    static func search(_ text: String, language: AppLanguage = .current) -> [String] {
        let words = plain(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return codes }
        return codes.filter { code in
            let name = plain(name(of: code, language: language))
            return words.allSatisfy { name.contains($0) }
        }
    }

    /// In small letters without accents ("Złoty" and "zloty" are the same).
    private static func plain(_ text: String) -> String {
        (text.applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? text)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
