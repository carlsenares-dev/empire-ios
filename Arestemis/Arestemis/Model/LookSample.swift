#if DEBUG
import Foundation

enum LookSample {
    static func content(_ original: SampleContent) throws -> SampleContent {
        var content = original
        guard let card = content.overview.hunts.firstIndex(where: { $0.id == 5 }),
              var search = content.overview.hunts[card].hunt.search.item,
              let index = content.matches.firstIndex(where: { $0.id == 34 }) else { return content }
        search.query = "Costume coat"
        search.moreQueries = []
        search.extra = ""
        search.priceMax = 137
        search.look = "Stage costume with a wide collar for a moon play."
        search.lookMin = 6
        content.overview.hunts[card].hunt.search = .item(search)

        var listing = try JSONSerialization.jsonObject(with: JSONEncoder().encode(content.matches[index].listing)) as! [String: Any]
        var item = listing["item"] as? [String: Any] ?? [:]
        func photos(_ names: [String]) -> [String] { names.map { "\(SamplePhotoScheme.name)://\($0)" } }
        func accepted(_ object: [String: Any]) throws -> Listing {
            try JSONDecoder().decode(Listing.self, from: JSONSerialization.data(withJSONObject: object))
        }

        let coat = photos(["look-coat-front.jpg", "look-coat-back.jpg", "look-coat-collar.jpg"])
        item["price"] = 119
        listing["item"] = item
        listing["title"] = "Moonlight long costume coat"
        listing["url"] = "https://example.invalid/listings/moonlight-coat"
        listing["description"] = "Fictional sample: a long coat with a straight cut."
        listing["image_url"] = coat[0]
        listing["photo_urls"] = coat
        let vote: Vote? = switch LaunchArguments.value("-sampleLookVote") {
        case "none": nil
        case let value?: Vote(rawValue: value) ?? .up
        case nil: .up
        }
        let found = content.matches[index].found
        content.matches[index] = Match(
            id: 34, huntID: 5, state: .new, found: found, listing: try accepted(listing),
            reason: "Matches the search.", warnings: [],
            look: LookVerdict(score: 8, length: .long, cut: .unisex, fur: .unknown,
                              reason: "A broad collar suits the costume.",
                              reasonDE: "Der breite Kragen passt zum Kostüm."),
            vote: vote)

        // Filtered out by the look check: its reason as the server writes it, "Look n/10: <German reason>".
        let jacket = photos(["look-jacket.jpg"])
        item["price"] = 120
        listing["item"] = item
        listing["title"] = "Moonlight cropped jacket"
        listing["url"] = "https://example.invalid/listings/moonlight-jacket"
        listing["description"] = "Fictional sample: a short jacket."
        listing["image_url"] = jacket[0]
        listing["photo_urls"] = jacket
        content.rejected.append(Rejected(id: 13, huntID: 5, found: found, listing: try accepted(listing),
                                         reason: "Look 4/10: Zu kurz, endet an der Hüfte statt unter dem Knie.",
                                         vote: .down))
        let overcoat = photos(["look-overcoat.jpg"])
        item["price"] = 90
        listing["item"] = item
        listing["title"] = "Camel wool overcoat"
        listing["url"] = "https://example.invalid/listings/camel-overcoat"
        listing["description"] = "Fictional sample: a plain stage coat."
        listing["image_url"] = overcoat[0]
        listing["photo_urls"] = overcoat
        content.rejected.append(Rejected(id: 14, huntID: 5, found: found, listing: try accepted(listing),
                                         reason: "Look 3/10: Schlichter Mantel, schmale Revers statt breitem Kragen."))
        return content
    }
}
#endif
