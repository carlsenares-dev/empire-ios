import Foundation
import Testing
@testable import Empire

struct AppLanguageTests {
    @Test func picksGermanOnlyWhenTheBundleMatchesGerman() {
        #expect(AppLanguage.from(["de"]) == .german)
        #expect(AppLanguage.from(["de-DE", "en"]) == .german)
        #expect(AppLanguage.from(["en"]) == .english)
        #expect(AppLanguage.from(["en", "de"]) == .english)
        #expect(AppLanguage.from([]) == .english)
    }

    @Test func onlyEnglishInTheUnitedStatesWritesAmericanDates() {
        for region in [Locale.Region.unitedKingdom, .ireland, .australia, .canada, .germany] {
            AppLanguage.$scopedRegion.withValue(region) {
                #expect(AppLanguage.german.locale.identifier == "de_DE")
                #expect(AppLanguage.english.locale.identifier == "en_GB")
            }
        }
        AppLanguage.$scopedRegion.withValue(.unitedStates) {
            #expect(AppLanguage.german.locale.identifier == "de_DE")
            #expect(AppLanguage.english.locale.identifier == "en_US")
            #expect(AppLanguage.english.currencyLocale.identifier == "en_GB")
        }
    }

    @Test func germanWritesGermanNumbers() {
        #expect(1400.formatted(.currency(code: "EUR").precision(.fractionLength(0)).locale(AppLanguage.german.locale))
                == "1.400\u{a0}€")
    }

    @Test func everyRequestCarriesTheLanguageUnlessOneIsSet() {
        var request = URLRequest(url: URL(string: "https://www.ares-empire.de/api/empire")!)
        #expect(request.withLanguage(.german).value(forHTTPHeaderField: "Accept-Language") == "de")
        #expect(request.withLanguage(.english).value(forHTTPHeaderField: "Accept-Language") == "en")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        #expect(request.withLanguage(.german).value(forHTTPHeaderField: "Accept-Language") == "en")
    }
}
