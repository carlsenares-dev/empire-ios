import Foundation

extension BundledLicence {
    static func townLocations(language: AppLanguage = .current) -> BundledLicence {
        BundledLicence(name: language.string("© OpenStreetMap contributors"),
                       purpose: language.string("Town locations for thing searches"),
                       licenceName: "ODbL 1.0", file: "town-locations-licence", links: [
                        .init(title: language.string("OpenStreetMap copyright and contributors"),
                              url: URL(string: "https://www.openstreetmap.org/copyright")!),
                        .init(title: language.string("Open Database License (ODbL) 1.0"),
                              url: URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!),
                       ])
    }
}
