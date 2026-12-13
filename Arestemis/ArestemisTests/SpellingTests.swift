import Foundation
import Testing
@testable import Arestemis

@MainActor
struct SpellingTests {
    private let pirva = Spelling.Suggestion(word: "Pivra Windrad", suggestion: "Pirva Windrad")
    private let morila = Spelling.Suggestion(word: "Morrila Windrad", suggestion: "Morila Windrad")

    /// A thing search that can be saved (shipped, so it needs no place) with these words as chips.
    private func draft(_ words: [String]) -> ItemSearchDraft {
        var draft = ItemSearchDraft()
        draft.delivery = .shipping
        for word in words { draft.add(word: word) }
        return draft
    }

    /// A server check that records what it was asked and answers `answer` (or throws `failure`).
    private nonisolated final class FakeCheck: @unchecked Sendable {
        var asked: [[String]] = []
        var answer = Spelling(suggestions: [], checked: true)
        var failure: Error?
        var delay: Duration = .zero
        var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

        var ask: @Sendable ([String]) async throws -> Spelling {
            { words in
                self.asked.append(words)
                if self.delay > .zero { try await self.sleep(self.delay) }
                if let failure = self.failure { throw failure }
                return self.answer
            }
        }
    }

    // MARK: the contract

    private func untimedCheck() -> SpellingCheck {
        let clock = TestClock()
        return SpellingCheck(sleep: { try await clock.sleep(for: $0) })
    }

    @Test func theAnswersDecode() throws {
        let found = try JSONDecoder().decode(Spelling.self, from: ArestemisSamples.spellingSuggestion)
        #expect(found == Spelling(suggestions: [pirva], checked: true))
        let unchecked = try JSONDecoder().decode(Spelling.self, from: ArestemisSamples.spellingUnchecked)
        #expect(unchecked == Spelling(suggestions: [], checked: false))
        // Lenient: nothing said is nothing to show.
        #expect(try JSONDecoder().decode(Spelling.self, from: Data("{}".utf8)) == Spelling(suggestions: [], checked: false))
        // Kept as it came.
        #expect(try JSONDecoder().decode(Spelling.self, from: JSONEncoder().encode(found)) == found)
    }

    @Test func theWordsAreSentAsTheContractSays() async throws {
        let transport = FakeTransport()
        transport.answer("POST /search/spelling", json: ArestemisSamples.spellingSuggestion)
        let api = ArestemisAPI(transport: transport, token: { "fictional-token" })
        let answer = try await api.spelling(words: ["Pivra Windrad", "Lupix Windrad"])
        #expect(answer.suggestions == [pirva] && answer.checked)
        let request = try #require(transport.requests("POST /search/spelling").only)
        #expect(try body(request)?["words"] as? [String] == ["Pivra Windrad", "Lupix Windrad"])
        #expect(request.timeoutInterval == 5)
    }

    @Test func onlySuggestionsForTheWordsAsTheyAreApply() {
        let answer = Spelling(suggestions: [
            pirva,
            Spelling.Suggestion(word: "Lupix Windrad", suggestion: "LUPIX windrad"),      // only the case: no change
            Spelling.Suggestion(word: "Lunèro Windrad", suggestion: "Lunero Windrad"),     // a word not sent
            Spelling.Suggestion(word: "Pivra Windrad", suggestion: "Pirva Kite"),            // a second for one word
            morila,
        ], checked: true)
        #expect(answer.applicable(to: ["Pivra Windrad", "Lupix Windrad", "Morrila Windrad"]) == [pirva, morila])
        // In the words' order, not the answer's.
        #expect(answer.applicable(to: ["Morrila Windrad", "Pivra Windrad"]) == [morila, pirva])
        #expect(Spelling(suggestions: [pirva], checked: false).applicable(to: ["Pivra Windrad"]).isEmpty)
    }

    // MARK: the entry a suggestion replaces

    @Test func aSuggestionReplacesExactlyItsEntry() {
        var words = draft(["Pivra Windrad", "Lupix Windrad", "Morrila Windrad"])
        let replaced1 = words.replace(word: "Morrila Windrad", with: "Morila Windrad")
        #expect(replaced1)
        #expect(words.words == ["Pivra Windrad", "Lupix Windrad", "Morila Windrad"])
        let replaced2 = words.replace(word: "Pivra Windrad", with: " Pirva Windrad ")
        #expect(replaced2)
        #expect(words.words == ["Pirva Windrad", "Lupix Windrad", "Morila Windrad"])
        // A word the search does not have, or no word at all, changes nothing.
        let replaced3 = words.replace(word: "Lunèro Windrad", with: "Lunero Windrad")
        #expect(!replaced3)
        let replaced4 = words.replace(word: "Lupix Windrad", with: " ")
        #expect(!replaced4)
        #expect(words.words == ["Pirva Windrad", "Lupix Windrad", "Morila Windrad"])

        // The word still typed (sent as the last entry) is replaced where it is.
        var typed = draft(["Lupix Windrad"])
        typed.type("Pivra Windrad")
        #expect(typed.sentWords == ["Lupix Windrad", "Pivra Windrad"])
        let replaced5 = typed.replace(word: "Pivra Windrad", with: "Pirva Windrad")
        #expect(replaced5)
        #expect(typed.words == ["Lupix Windrad"] && typed.typedWord == "Pirva Windrad")

        // A correction that is there already: the misspelled entry goes, the other stays where it is.
        var repeated = draft(["Pirva Windrad", "Pivra Windrad", "Lupix Windrad"])
        let replaced6 = repeated.replace(word: "Pivra Windrad", with: "pirva windrad")
        #expect(replaced6)
        #expect(repeated.words == ["Pirva Windrad", "Lupix Windrad"])
    }

    // MARK: the save's flow

    @Test func aSuggestionHoldsTheSave() async {
        let check = untimedCheck()
        let server = FakeCheck()
        server.answer = Spelling(suggestions: [pirva], checked: true)
        let words = ["Pivra Windrad", "Lupix Windrad"]
        #expect(await !check.beforeSaving(words, ask: server.ask))
        #expect(server.asked == [words])
        #expect(check.suggestions == [pirva] && !check.isChecking)
        // The chips stay while the words do.
        check.wordsChanged(words)
        #expect(check.suggestions == [pirva])
    }

    @Test func aTapReplacesExactlyOneEntryAndASecondSaveSaves() async {
        let check = untimedCheck()
        let server = FakeCheck()
        server.answer = Spelling(suggestions: [pirva, morila], checked: true)
        var form = draft(["Pivra Windrad", "Lupix Windrad", "Morrila Windrad"])
        #expect(await !check.beforeSaving(form.sentWords, ask: server.ask))
        #expect(check.suggestions == [pirva, morila])

        // The extra word's chip: only that entry changes, the main words' chip stays.
        check.take(morila, in: &form)
        #expect(form.words == ["Pivra Windrad", "Lupix Windrad", "Morila Windrad"])
        #expect(check.suggestions == [pirva])
        check.wordsChanged(form.sentWords)                  // the form's onChange after the tap
        #expect(check.suggestions == [pirva])

        #expect(await check.beforeSaving(form.sentWords, ask: server.ask))
        #expect(server.asked.count == 1)
        #expect(form.search()?.query == "Pivra Windrad" && form.search()?.moreQueries == ["Lupix Windrad", "Morila Windrad"])

        // The main words' chip, then Save: also without asking again.
        check.take(pirva, in: &form)
        #expect(form.words == ["Pirva Windrad", "Lupix Windrad", "Morila Windrad"] && check.suggestions.isEmpty)
        #expect(await check.beforeSaving(form.sentWords, ask: server.ask))
        #expect(server.asked.count == 1)
    }

    @Test func noSuggestionAnErrorOrATimeoutSavesAtOnce() async {
        let words = ["Pivra Windrad"]
        // No suggestion, and a check that could not run.
        for answer in [Spelling(suggestions: [], checked: true), Spelling(suggestions: [pirva], checked: false)] {
            let server = FakeCheck()
            server.answer = answer
            let check = untimedCheck()
            #expect(await check.beforeSaving(words, ask: server.ask))
            #expect(check.suggestions.isEmpty && server.asked == [words])
        }
        // A failure: saved, and not asked again in this form.
        let failing = FakeCheck()
        failing.failure = HTTPError.server(503, nil)
        let check = untimedCheck()
        #expect(await check.beforeSaving(words, ask: failing.ask))
        #expect(await check.beforeSaving(words, ask: failing.ask))
        #expect(failing.asked == [words] && check.suggestions.isEmpty)

        #expect(SpellingCheck.limit == .seconds(5))
    }

    @Test func timeoutReturnsWithinBudget() async {
        let words = ["Pivra Windrad"]
        // Too slow: saved once the limit has passed, without its answer.
        let slow = FakeCheck()
        slow.answer = Spelling(suggestions: [pirva], checked: true)
        slow.delay = .seconds(30)
        let limited = SpellingCheck(limit: .milliseconds(50))
        let started = ContinuousClock.now
        #expect(await limited.beforeSaving(words, ask: slow.ask))
        #expect(ContinuousClock.now - started < .seconds(5))
        #expect(limited.suggestions.isEmpty && !limited.isChecking)
        // The form waits five seconds at most.
        #expect(SpellingCheck.limit == .seconds(5))
    }

    @Test func timeoutCancelsTheCheckWithoutItsSuggestions() async {
        let clock = TestClock()
        let slow = FakeCheck()
        slow.answer = Spelling(suggestions: [pirva], checked: true)
        slow.delay = .seconds(30)
        slow.sleep = { try await clock.sleep(for: $0) }
        let limited = SpellingCheck(limit: .milliseconds(50), sleep: { try await clock.sleep(for: $0) })
        let saving = Task { await limited.beforeSaving(["Pivra Windrad"], ask: slow.ask) }
        await clock.sleeping(for: .seconds(30))
        await clock.sleeping(for: .milliseconds(50))
        #expect(limited.isChecking)
        clock.advance(by: .milliseconds(50))
        #expect(await saving.value)
        #expect(limited.suggestions.isEmpty && !limited.isChecking)
        #expect(SpellingCheck.limit == .seconds(5))
    }

    @Test func aChangeByHandClearsTheChipsAndItsWordsAreAskedNext() async {
        let check = untimedCheck()
        let server = FakeCheck()
        server.answer = Spelling(suggestions: [pirva], checked: true)
        var form = draft(["Pivra Windrad", "Lupix Windrad"])
        #expect(await !check.beforeSaving(form.sentWords, ask: server.ask))
        form.add(word: "Lunèro Windrad")
        check.wordsChanged(form.sentWords)
        #expect(check.suggestions.isEmpty)
        // The next save asks about the new word alone (the server has no suggestion for it) and saves.
        server.answer = Spelling(suggestions: [], checked: true)
        #expect(await check.beforeSaving(form.sentWords, ask: server.ask))
        #expect(server.asked == [["Pivra Windrad", "Lupix Windrad"], ["Lunèro Windrad"]])
        server.answer = Spelling(suggestions: [Spelling.Suggestion(word: "Morrila Windrad",
                                                                   suggestion: "Morila Windrad")], checked: true)
        form.add(word: "Morrila Windrad")
        #expect(await !check.beforeSaving(form.sentWords, ask: server.ask))
        // Removing a word clears them too.
        form.removeWord(at: 0)
        check.wordsChanged(form.sentWords)
        #expect(check.suggestions.isEmpty)
        #expect(server.asked.last == ["Morrila Windrad"])
    }

    @Test func theCheckIsBusyWhileItRunsThroughTheStore() async throws {
        let transport = FakeTransport()
        transport.answer("POST /search/spelling", json: ArestemisSamples.spellingSuggestion)
        let gate = RequestGate()
        transport.gates["POST /search/spelling"] = gate
        let (store, _, _) = try await makeStore(transport: transport)
        let check = untimedCheck()
        let ask: @Sendable ([String]) async throws -> Spelling = { [store] words in try await store.spelling(words) }
        let saving = Task { await check.beforeSaving(["Pivra Windrad"], ask: ask) }
        await gate.waitUntilPaused()
        #expect(check.isChecking)
        // A second tap meanwhile saves nothing.
        let again = await check.beforeSaving(["Pivra Windrad"], ask: ask)
        #expect(!again)
        gate.resume()
        let saved = await saving.value
        #expect(!saved)
        #expect(!check.isChecking && check.suggestions == [pirva])
        #expect(transport.requests("POST /search/spelling").count == 1)
    }

    // MARK: the sample

    @Test func theSampleSuggestsAsTheServerWould() async throws {
        let sample = try SampleBackend()
        let answer = try await sample.spelling(words: ["Pivra Windrad", "Lupix Windrad", "Morrila  Windrad"])
        #expect(answer.checked)
        #expect(answer.suggestions == [pirva, Spelling.Suggestion(word: "Morrila  Windrad",
                                                                  suggestion: "Morila  Windrad")])
        let unchecked = try await SampleBackend(options: .init(spelling: "unchecked")).spelling(words: ["Pivra Windrad"])
        #expect(unchecked == Spelling(suggestions: [], checked: false))
        await #expect(throws: (any Error).self) {
            _ = try await SampleBackend(options: .init(spelling: "failed")).spelling(words: ["Pivra Windrad"])
        }
        let options = LaunchOptions(arguments: ["-sampleData", "-sampleSpelling", "slow"])
        #expect(options.spelling == "slow")
    }

    // MARK: the chips' words

    @Test(arguments: [AppLanguage.english, .german])
    func theHeadingIsTheUberallFormsOwn(_ language: AppLanguage) {
        #expect(language.string("Did you mean…") == (language == .german ? "Meintest du …" : "Did you mean…"))
    }
}
