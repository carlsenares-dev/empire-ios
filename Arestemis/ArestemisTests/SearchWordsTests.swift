import Foundation
import Testing
@testable import Arestemis

@MainActor
struct SearchWordsTests {
    private func spaces(_ value: String?) -> String? {
        value?.replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{2060}", with: "")
    }

    private func itemJSON(moreQueries: String?) -> Data {
        let more = moreQueries.map { #""more_queries": \#($0), "# } ?? ""
        return Data("""
            {"query": "Lunèro Windrad", \(more)"exclude": [], "price_min": null, "price_max": 150, "vb_over_max": 15,
             "condition_min": "like_new", "for_parts": false, "auctions": true, "delivery": "shipping", "places": [],
             "radius_km": 20, "seller": "any", "extra": "Lunèro only in blue", "sources": ["kleinanzeigen", "vinted"]}
            """.utf8)
    }

    // MARK: reading and sending

    @Test func moreWordsAreReadLenientlyAndAlwaysSent() throws {
        let older = try JSONDecoder().decode(ItemSearch.self, from: itemJSON(moreQueries: nil))
        #expect(older.moreQueries.isEmpty && older.words == ["Lunèro Windrad"])
        let none = try JSONDecoder().decode(ItemSearch.self, from: itemJSON(moreQueries: "[]"))
        #expect(none == older)
        let three = try JSONDecoder().decode(ItemSearch.self,
                                             from: itemJSON(moreQueries: #"["Morila Windrad", "Lupix Windrad"]"#))
        #expect(three.query == "Lunèro Windrad" && three.moreQueries == ["Morila Windrad", "Lupix Windrad"])
        #expect(three.words == ["Lunèro Windrad", "Morila Windrad", "Lupix Windrad"])
        // Encoding always sends the field, an empty list too.
        for search in [older, three] {
            let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(search)) as? [String: Any])
            #expect(object["more_queries"] as? [String] == search.moreQueries)
            #expect(try JSONDecoder().decode(ItemSearch.self, from: JSONEncoder().encode(search)) == search)
        }
        // "Describe it"'s answer may carry them too.
        let partial = try JSONDecoder().decode(PartialItemSearch.self, from: Data(#"{"query": "A kite", "more_queries": ["B kite"]}"#.utf8))
        #expect(partial.query == "A kite" && partial.moreQueries == ["B kite"])
    }

    @Test func theSampleThingHuntHasThreeWords() throws {
        let overview = try sample(Overview.self, "overview")
        let puzzle = try #require(overview.hunts.first { $0.id == 5 }?.hunt.search.item)
        #expect(puzzle.words == ["Pixoria puzzle", "Quillu 501", "Nova Stars"] && !puzzle.extra.isEmpty)
        let hunts = try sample([Hunt].self, "hunts")
        #expect(hunts.first { $0.id == 5 }?.search.item == puzzle)
        // The other thing hunts have one word.
        #expect(overview.hunts.compactMap(\.hunt.search.item).filter { $0.moreQueries.isEmpty }.count == 2)
    }

    @Test func whatIsSent() throws {
        var draft = ItemSearchDraft()
        draft.delivery = .shipping
        draft.add(word: "Lunèro Windrad")
        draft.add(word: "Morila Windrad")
        draft.type("  Lupix Windrad ")                   // typed, not added: it still counts
        let search = try #require(draft.search())
        #expect(search.query == "Lunèro Windrad" && search.moreQueries == ["Morila Windrad", "Lupix Windrad"])
        let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(search)) as? [String: Any])
        #expect(object["query"] as? String == "Lunèro Windrad")
        #expect(object["more_queries"] as? [String] == ["Morila Windrad", "Lupix Windrad"])
        // A saved search opens with its words as chips and an empty field.
        let opened = ItemSearchDraft(search)
        #expect(opened.words == ["Lunèro Windrad", "Morila Windrad", "Lupix Windrad"] && opened.typedWord.isEmpty)
        #expect(opened.search() == search)
        // A typed repeat adds nothing to what is sent.
        var repeated = opened
        repeated.removeWord(at: 2)
        repeated.type("lunero  WINDRAD")
        #expect(repeated.search()?.moreQueries == ["Morila Windrad"])
        // One word: none more.
        var one = ItemSearchDraft()
        one.delivery = .shipping
        one.type("Nuvora")
        #expect(one.search()?.query == "Nuvora" && one.search()?.moreQueries == [])
    }

    // MARK: adding and removing chips

    @Test func returnAndACommaAddTheTypedWord() {
        var draft = ItemSearchDraft()
        draft.type("Lunèro Windrad")
        #expect(draft.typed == .adds && draft.words.isEmpty)
        let added = draft.addTypedWord()                   // Return, the field's +, leaving the field
        #expect(added)
        #expect(draft.words == ["Lunèro Windrad"] && draft.typedWord.isEmpty && draft.typed == .empty)
        let addedNothing = draft.addTypedWord()            // nothing typed: nothing added
        #expect(!addedNothing)

        draft.type("Morila Windrad,")                  // a comma ends the word
        #expect(draft.words == ["Lunèro Windrad", "Morila Windrad"] && draft.typedWord.isEmpty)
        draft.type(",")                                    // a comma alone goes
        #expect(draft.typedWord.isEmpty && draft.words.count == 2)

        // Pasted with commas: each word a chip, the last still typed.
        var pasted = ItemSearchDraft()
        pasted.type("Lunèro Windrad, Morila Windrad , Lupix")
        #expect(pasted.words == ["Lunèro Windrad", "Morila Windrad"] && pasted.typedWord == "Lupix")

        // Removing a chip.
        draft.removeWord(at: 0)
        #expect(draft.words == ["Morila Windrad"])
        draft.removeWord(at: 5)                            // not there: nothing happens
        #expect(draft.words == ["Morila Windrad"])
    }

    @Test func fiveAtMost() {
        var draft = ItemSearchDraft()
        for word in ["One kite", "Two kite", "Three kite", "Four kite"] {
            let added = draft.add(word: word)
            #expect(added)
        }
        #expect(draft.takesWords && draft.wordsNote(language: .english) == nil)
        draft.type("Five kite")
        #expect(draft.sentWords.count == 5)
        let fifth = draft.addTypedWord()
        #expect(fifth)
        // Five: the field goes, a quiet line says why, nothing more is added.
        #expect(!draft.takesWords && draft.typedWord.isEmpty)
        #expect(draft.wordsNote(language: .english) == "At most 5 search words.")
        #expect(draft.wordsNote(language: .german) == "Höchstens 5 Suchbegriffe.")
        let sixth = draft.add(word: "Six kite")
        #expect(!sixth)
        draft.type("Six kite")
        #expect(draft.typedWord.isEmpty && draft.words.count == 5 && draft.isValid == draft.problems.isEmpty)
        #expect(draft.fieldLine(.words, language: .english) == nil)
        // Removing one brings the field back.
        draft.removeWord(at: 4)
        #expect(draft.takesWords && draft.wordsNote(language: .english) == nil)
        // A search with more than five (a newer server) says so and is not sent as it is.
        var more = ItemSearchDraft()
        more.delivery = .shipping
        more.words = ["A kite", "B kite", "C kite", "D kite", "E kite", "F kite"]
        #expect(more.problems == [.words] && more.search() == nil && more.wordsNote(language: .english) == nil)
        #expect(more.fieldLine(.words, language: .german) == "Höchstens 5 Suchbegriffe.")
    }

    @Test(arguments: [AppLanguage.english, .german])
    func aRepeatIsNotAddedAndAQuietLineSaysWhy(_ language: AppLanguage) {
        let de = language == .german
        var draft = ItemSearchDraft()
        draft.add(word: "Lunèro Windrad")
        // Case, accents and spaces do not count, as on the server.
        for typed in ["lunèro windrad", "LUNERO WINDRAD", "Lunero  Windrad "] {
            draft.type(typed)
            #expect(draft.typed == .repeats("Lunèro Windrad"))
            let added = draft.addTypedWord()
            #expect(!added && draft.words == ["Lunèro Windrad"] && draft.typedWord == typed)
            #expect(draft.wordsNote(language: language)
                    == (de ? "„Lunèro Windrad“ ist schon dabei." : "“Lunèro Windrad” is there already."))
        }
        // With a comma it stays in the field (without the comma) so the line can say why.
        draft.type("lunero windrad,")
        #expect(draft.words == ["Lunèro Windrad"] && draft.typedWord == "lunero windrad")
        let again = draft.add(word: "LUNÈRO WINDRAD")
        #expect(!again)
        // Another word clears the line.
        draft.type("Lunèro Windrad blau")
        #expect(draft.typed == .adds && draft.wordsNote(language: language) == nil)
        #expect(SearchWords.key("Straße") == SearchWords.key("STRASSE"))
    }

    @Test(arguments: [AppLanguage.english, .german])
    func aWordTooShortStaysInTheField(_ language: AppLanguage) {
        let de = language == .german
        var draft = ItemSearchDraft()
        draft.delivery = .shipping
        draft.add(word: "Lupix Windrad")
        draft.type("K")
        let added = draft.addTypedWord()
        #expect(draft.typed == .tooShort && !added && draft.typedWord == "K")
        // It is not lost on Save: the form says what is wrong instead.
        #expect(draft.problems == [.words] && draft.search() == nil)
        #expect(draft.fieldLine(.words, language: language) == (de ? "Mindestens 2 Zeichen." : "At least 2 characters."))
        draft.type("K,")
        #expect(draft.words == ["Lupix Windrad"] && draft.typedWord == "K")
        // The field keeps at most 100 characters.
        draft.type(String(repeating: "x", count: 140))
        #expect(draft.typedWord.count == 100 && draft.typed == .adds)
        // A new form is empty and quiet; Save says what is missing.
        let empty = ItemSearchDraft()
        #expect(empty.fieldLine(.words, language: language) == nil)
        #expect(empty.hint(language: language) == (de ? "Gib ein, was du suchst." : "Type what you look for."))
    }

    @Test func describeItMergesWords() {
        var draft = ItemSearchDraft()
        draft.add(word: "Lunèro Windrad")
        draft.apply(PartialItemSearch(query: "lunero windrad", moreQueries: ["Lupix Windrad", "x", "Virelli Windrad"]))
        #expect(draft.words == ["Lunèro Windrad", "Lupix Windrad", "Virelli Windrad"])
        draft.apply(PartialItemSearch(moreQueries: ["A kite", "B kite", "C kite"]))
        #expect(draft.words.count == 5 && draft.words.last == "B kite")
        draft.apply(PartialItemSearch(query: nil, moreQueries: nil))
        #expect(draft.words.count == 5)
    }

    @Test func keptDraftsFromBeforeStillOpen() throws {
        var draft = ItemSearchDraft()
        draft.add(word: "Lunèro Windrad")
        draft.type("Kit")
        #expect(try JSONDecoder().decode(ItemSearchDraft.self, from: JSONEncoder().encode(draft)) == draft)

        let saved = try JSONDecoder().decode(ItemSearch.self, from: itemJSON(moreQueries: nil))
        let opened = ItemSearchDraft(saved, name: nil)
        func earlier(_ draft: ItemSearchDraft, query: String) throws -> ItemSearchDraft {
            var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
            object.removeValue(forKey: "words")
            object.removeValue(forKey: "typedWord")
            object["query"] = query
            return try JSONDecoder().decode(ItemSearchDraft.self, from: JSONSerialization.data(withJSONObject: object))
        }
        #expect(try earlier(opened, query: "Lunèro Windrad") == opened)
        let spaced = try earlier(ItemSearchDraft(), query: " Nimble Works Cirra ")
        #expect(spaced.words == ["Nimble Works Cirra"] && spaced.typedWord.isEmpty)
        // A text that is no word yet stays typed.
        let short = try earlier(ItemSearchDraft(), query: "H")
        #expect(short.words.isEmpty && short.typedWord == "H")
    }


    @Test func aRefusalNamesItsWord() {
        #expect(SearchWords.wordIndex(field: "search.query") == 0)
        #expect(SearchWords.wordIndex(field: "search.more_queries[0]") == 1)
        #expect(SearchWords.wordIndex(field: "search.more_queries[3]") == 4)
        for field in ["search.more_queries", "search.more_queries[]", "search.more_queries[-1]", "search.more_queries[+1]", "search.more_queries[x]",
                      "search.extra", "more_queries[1]"] {
            #expect(SearchWords.wordIndex(field: field) == nil)
        }
        #expect(SearchWords.isWordsField("search.more_queries") && SearchWords.isWordsField("search.more_queries[2]"))
        #expect(SearchWords.isWordsField("search.query") && !SearchWords.isWordsField("search.extra")
                && !SearchWords.isWordsField(nil))
        #expect(SearchWords.refusalFields.isSuperset(of: ["search.query", "search.more_queries", "search.more_queries[0]",
                                                          "search.more_queries[3]"]))

        let words = ["Lunèro Windrad", "Morila Windrad", "Lupix Windrad"]
        #expect(SearchWords.refusalLine("Duplicate search words", field: "search.more_queries[1]", words: words,
                                        language: .english) == "“Lupix Windrad”: Duplicate search words")
        #expect(SearchWords.refusalLine("Doppelte Suchbegriffe", field: "search.more_queries[1]", words: words,
                                        language: .german) == "„Lupix Windrad“: Doppelte Suchbegriffe")
        #expect(SearchWords.refusalLine("Zu kurz", field: "search.query", words: words, language: .german)
                == "„Lunèro Windrad“: Zu kurz")
        #expect(SearchWords.refusalLine("Too many", field: "search.more_queries", words: words) == "Too many")
        #expect(SearchWords.refusalLine("Gone", field: "search.more_queries[3]", words: words) == "Gone")
    }

    @Test func theFormShowsTheServersRefusalAtTheWords() async throws {
        let transport = FakeTransport()
        let (store, _, _) = try await makeStore(transport: transport)
        await store.reloadOverview()
        transport.answer("POST /hunts", 400, json: Data("""
            {"error": "Doppelte Suchbegriffe", "field": "search.more_queries[1]"}
            """.utf8))
        var draft = ItemSearchDraft()
        draft.delivery = .shipping
        for word in ["Lunèro Windrad", "Morila Windrad", "Lupix Windrad"] { draft.add(word: word) }
        let search = try #require(draft.search())
        #expect(await store.saveHunt(id: nil, kind: .item, name: nil, search: .item(search),
                                     fieldsShown: SearchWords.refusalFields) == nil)
        // At the words, not over the tabs.
        #expect(store.searchError == "Doppelte Suchbegriffe" && store.searchErrorField == "search.more_queries[1]")
        #expect(store.notice == nil)
        #expect(SearchWords.refusalLine(try #require(store.searchError), field: try #require(store.searchErrorField),
                                        words: draft.sentWords, language: .german)
                == "„Lupix Windrad“: Doppelte Suchbegriffe")
        let sent = try #require(try body(transport.requests("POST /hunts").first)?["search"] as? [String: Any])
        #expect(sent["query"] as? String == "Lunèro Windrad")
        #expect(sent["more_queries"] as? [String] == ["Morila Windrad", "Lupix Windrad"])
    }

    @Test func theSampleImitatesTheServersRules() async throws {
        let session = EmpireSession(app: .arestemis, storage: MemoryTokens(), restoreOnLaunch: false)
        let store = ArestemisStore(session: session, backend: try SampleBackend(), sample: true, placeDelay: .zero)
        await store.reloadOverview()
        var search = try #require(store.card(5)?.hunt.search.item)
        search.moreQueries = ["Quillu 501", "QUILLU  501"]
        #expect(await store.saveHunt(id: 5, kind: .item, name: nil, search: .item(search),
                                     fieldsShown: SearchWords.refusalFields) == nil)
        #expect(store.searchErrorField == "search.more_queries[1]" && store.searchError == "Duplicate search words")
        search.moreQueries = ["Quillu 501"]
        #expect(await store.saveHunt(id: 5, kind: .item, name: nil, search: .item(search)) != nil)
        #expect(store.card(5)?.hunt.search.item?.words == ["Pixoria puzzle", "Quillu 501"])
    }

    // MARK: names and cards

    @Test(arguments: [AppLanguage.english, .german])
    func theNameIsTheFirstWordAndHowManyMore(_ language: AppLanguage) throws {
        let de = language == .german
        #expect(SearchWords.title([]) == nil && SearchWords.title(["Nuvora"]) == "Nuvora")
        #expect(SearchWords.title(["Lunèro Windrad", "Morila Windrad", "Lupix Windrad"]) == "Lunèro Windrad + 2")

        // The Name field's grey placeholder follows the words, the typed one too.
        var draft = ItemSearchDraft()
        draft.add(word: "Lunèro Windrad")
        #expect(draft.namePlaceholder(language: language) == "Lunèro Windrad")
        draft.type("Morila Windrad")
        #expect(draft.namePlaceholder(language: language) == "Lunèro Windrad + 1")
        draft.type("lunero windrad")                      // a repeat is no word more
        #expect(draft.namePlaceholder(language: language) == "Lunèro Windrad")

        // The cards: the name, else the first word and "+ 2"; the details as for one word.
        let overview = try sample(Overview.self, "overview")
        let sites = SiteNames(statuses: overview.sources)
        let puzzle = try #require(overview.hunts.first { $0.id == 5 })
        let card = HuntText(puzzle, sites: sites, language: language)
        #expect(card.title == "Pixoria puzzle + 2" && puzzle.hunt.displayName(language: language) == "Pixoria puzzle + 2")
        #expect(HuntText.automaticTitle(puzzle.hunt.search, language: language) == "Pixoria puzzle + 2")
        #expect(spaces(card.details) == (de ? "bis 47 € · Versand · Kleinanzeigen · Vinted"
                                            : "up to €47 · Shipping · Kleinanzeigen · Vinted"))
        // The page lists every word where it lists the search's settings.
        let page = HuntText(puzzle, sites: sites, allWords: true, language: language)
        #expect(page.title == "Pixoria puzzle + 2")
        #expect(spaces(page.details) == (de ? "Pixoria puzzle, Quillu 501, Nova Stars · bis 47 € · Versand · Kleinanzeigen · Vinted"
                                            : "Pixoria puzzle, Quillu 501, Nova Stars · up to €47 · Shipping · Kleinanzeigen · Vinted"))
        // Each word stays on one line; the lines break after a comma or between the parts.
        #expect(page.details?.hasPrefix("Pixoria\u{a0}puzzle, Quillu\u{a0}501, Nova\u{a0}Stars · ") == true)

        // Under an own name the card leads with the words in short, the page with all of them.
        var named = puzzle
        named.hunt.name = "Puzzle"
        #expect(HuntText(named, sites: sites, language: language).title == "Puzzle")
        #expect(spaces(HuntText(named, sites: sites, language: language).details)?.hasPrefix("Pixoria puzzle + 2 · ") == true)
        #expect(spaces(HuntText(named, sites: sites, allWords: true, language: language).details)?
            .hasPrefix("Pixoria puzzle, Quillu 501, Nova Stars · ") == true)

        // One word: as before, on the page too.
        let chair = try #require(overview.hunts.first { $0.id == 2 })
        #expect(HuntText(chair, sites: sites, allWords: true, language: language) == HuntText(chair, sites: sites, language: language))
    }
}
