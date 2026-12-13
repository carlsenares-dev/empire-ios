import Foundation
import Testing
@testable import Empire

@MainActor
struct RingAccessTests {
    private func decode(_ json: String) throws -> EmpireData {
        try JSONDecoder().decode(EmpireData.self, from: Data(json.utf8))
    }

    private func hub(projects: [String] = [], addable: [String] = []) -> String {
        EmpireFixtures.member(projects: projects, addable: addable)
    }

    @Test func ringUsesAnUnknownServiceExactlyAsSent() throws {
        let project = EmpireFixtures.province("comet", state: "open", access: "granted")
        let data = try decode(hub(projects: [project]))
        let ring = try #require(data.projects.only)
        #expect(ring.slug == "comet" && ring.name == "Comet")
        #expect(ring.logo == "brand/comet.webp" && ring.app == "comet://")
        #expect(!ring.isComingSoon && ring.installURL == nil)
        var minimal = try #require(JSONSerialization.jsonObject(with: Data(project.utf8)) as? [String: Any])
        for key in ["name", "logo", "url", "app"] { minimal.removeValue(forKey: key) }
        let bytes = try JSONSerialization.data(withJSONObject: minimal)
        let fallback = try JSONDecoder().decode(Province.self, from: bytes)
        #expect(fallback.name == "comet" && fallback.logo.isEmpty)
        #expect(fallback.app == nil && fallback.url.isEmpty)
    }

    @Test func theNewHubsFieldsDecode() throws {
        let data = try decode(EmpireFixtures.catalog())
        let ring = try #require(data.projects.only)
        #expect(ring.access == .granted && ring.install == "https://install.example.invalid/demo/FICTION1")
        #expect(ring.installURL == URL(string: "https://install.example.invalid/demo/FICTION1"))
        #expect(data.addable.map(\.slug) == ["arestemis", "aresium"])
        #expect(data.addable.map(\.access) == [.notRequested, .notRequested])
        #expect(data.addable.map(\.canRequest) == [true, false])           // Aresium is coming soon
        #expect(data.addable.allSatisfy { $0.install == nil })

        let asked = try decode(EmpireFixtures.catalog(arestemis: "requested"))
        #expect(asked.addable.first?.access == .requested && asked.addable.first?.canRequest == false)
    }

    /// An older hub sends neither field: the ring's apps count as granted, the "+" list's as not asked for, no link.
    @Test func anOlderHubWithoutTheFieldsStillDecodes() throws {
        let old = try decode(hub(projects: [EmpireFixtures.province("lumen", state: "open", access: nil, install: nil)],
                                 addable: [EmpireFixtures.province("arestemis", state: "open", access: nil, install: nil),
                                           EmpireFixtures.province("aresium", state: "coming-soon", access: nil,
                                                                   install: nil)]))
        #expect(old.projects.map(\.access) == [.granted] && old.projects.first?.install == nil)
        #expect(old.addable.map(\.access) == [.notRequested, .notRequested])
        #expect(old.addable.map(\.canRequest) == [true, false])

        let emptyRing = try decode(EmpireFixtures.emptyRing)
        #expect(emptyRing.addable.only?.access == .notRequested && emptyRing.addable.only?.canRequest == false)
        for user in [false, true] {
            let sample = try EmpireSamples.load(user: user)
            #expect(sample.projects.allSatisfy { $0.access == .granted })
            #expect(sample.addable.allSatisfy { $0.access != .granted })
        }
    }

    /// A value this build does not know (a newer hub) or of the wrong type follows the list it is in.
    @Test func unknownOrWrongValuesFallBackSafely() throws {
        let data = try decode(hub(
            projects: [EmpireFixtures.province("lumen", state: "open", access: "suspended", install: "42"),
                       EmpireFixtures.province("orbit", state: "open", access: nil, rawAccess: "7", install: "true")],
            addable: [EmpireFixtures.province("arestemis", state: "open", access: "declined"),
                      EmpireFixtures.province("mosaic", state: "open", access: nil, rawAccess: "[]")]))
        #expect(data.projects.map(\.access) == [.granted, .granted])
        #expect(data.projects.allSatisfy { $0.install == nil })
        #expect(data.addable.map(\.access) == [.notRequested, .notRequested])
    }

    @Test func onlyAnHTTPSInstallLinkOpens() {
        let base = Province(slug: "lumen", name: "Lumen", url: "", logo: "", status: "CONQUERED", domain: "",
                            blurb: "", detail: .init(about: "", features: [], setup: "", wip: [], ideas: []),
                            state: "open", live: nil, app: "lumen://")
        #expect(base.installURL == nil)
        #expect(base.with(install: "https://apps.apple.com/app/id000000").installURL != nil)
        #expect(base.with(install: "HTTPS://install.example.invalid/demo/FICTION1").installURL != nil)
        for link in ["http://install.example.invalid/demo/x", "javascript:alert(1)", "itms-services://x", "https://", "",
                     "not a link"] {
            #expect(base.with(install: link).installURL == nil, "\(link)")
        }
    }

    /// What the app holds goes back out and in unchanged (the store keeps what it decoded).
    @Test func theNewFieldsSurviveARoundTrip() throws {
        let data = try decode(EmpireFixtures.catalog(arestemis: "requested"))
        #expect(try JSONDecoder().decode(EmpireData.self, from: JSONEncoder().encode(data)) == data)
    }

    // MARK: The "+" sheet's states in sample mode

    @Test func theCatalogSampleShowsEveryState() throws {
        let sample = try EmpireSamples.catalog()
        #expect(!sample.me.admin && sample.ideas.isEmpty && sample.pending == 0)
        let ring = try #require(sample.projects.only)
        #expect(ring.slug == "arestemis" && ring.installURL != nil && ring.access == .granted)
        #expect(sample.addable.map(\.slug) == ["lumen", "mosaic", "aresium"])
        #expect(sample.addable.map(\.access) == [.notRequested, .requested, .notRequested])
        #expect(sample.addable.map(\.canRequest) == [true, false, false])
        #expect(sample.addable.last?.isComingSoon == true)
        #expect(sample.chronicle.allSatisfy { $0.project == "arestemis" })
    }

    /// Sample mode asks in memory: the app becomes "asked", a coming-soon one stays as it is, nothing is sent.
    @Test func sampleModeAsksInMemory() async throws {
        let session = EmpireSession(app: .empire, storage: EmpireMemoryTokens(), restoreOnLaunch: false)
        let transport = EmpireFakeTransport()
        let store = EmpireStore(session: session, client: EmpireAPI(transport: transport), sample: true,
                                sampleUser: false, sampleCatalog: true)
        await store.reload()
        #expect(store.data == (try EmpireSamples.catalog()))
        #expect(await store.request("lumen"))
        #expect(store.data?.addable.first { $0.slug == "lumen" }?.access == .requested)
        #expect(await store.request("aresium"))
        #expect(store.data?.addable.first { $0.slug == "aresium" }?.access == .notRequested)
        await store.reload()
        #expect(store.data?.addable.first { $0.slug == "lumen" }?.access == .requested)
        await store.loadApprovals()
        #expect(store.approvals.isEmpty)                                // a member: no approvals
        #expect(transport.requests.isEmpty)
    }

    @Test func theCatalogSampleNeedsSampleData() {
        #expect(!EmpireSamples.enabled(arguments: ["Empire", "-sampleCatalog"]))
        #expect(EmpireSamples.enabled(arguments: ["Empire", "-sampleData", "-sampleCatalog"]))
    }
}
