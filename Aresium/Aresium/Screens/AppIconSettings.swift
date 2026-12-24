import SwiftUI
import UIKit

/// One icon the home screen can show: the cube in one of the accent's finishes.
enum AresiumAppIcon: String, CaseIterable, Identifiable {
    case silver, gold, roseGold, blue, green, red

    var id: String { rawValue }

    /// The finish the cube is in; its name is the icon's name.
    var finish: ChromeFinish {
        switch self {
        case .silver: .silver
        case .gold: .gold
        case .roseGold: .roseGold
        case .blue: .blue
        case .green: .green
        case .red: .red
        }
    }

    /// The `.icon` document's name; silver's is the primary icon (`ASSETCATALOG_COMPILER_APPICON_NAME`), the others
    /// are the alternates (`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`).
    var iconName: String {
        switch self {
        case .silver: "CubeSilver"
        case .gold: "CubeGold"
        case .roseGold: "CubeRoseGold"
        case .blue: "CubeBlue"
        case .green: "CubeGreen"
        case .red: "CubeRed"
        }
    }

    /// The name iOS knows the icon by: nil is the primary icon (silver).
    var alternateName: String? { self == .silver ? nil : iconName }

    /// The icon iOS reports as current; an unknown name (an icon a later build removed) reads as silver, the primary.
    init(alternateName: String?) {
        self = Self.allCases.first { $0.alternateName == alternateName } ?? .silver
    }

    /// Whether choosing this icon has to ask iOS: whenever the name iOS has set (`systemName`) is not this icon's, an
    /// unknown one included. A name an older build set reads as silver (`init(alternateName:)`), yet choosing silver
    /// still has to clear it.
    func needsSetting(over systemName: String?) -> Bool { systemName != alternateName }

    /// The image set holding the same drawing as the icon's `.icon` document, but `largestPreview` points wide: the
    /// catalog keeps a picture of an SVG at up to three times its own size.
    var preview: String { "IconPreview\(iconName)" }

    /// The side a preview is drawn at where the text is largest, in points, which is also its SVG's width and height.
    static let largestPreview = 68.0

    /// The `.icon` documents' fill under the cube (`srgb:0,0,0`): part of the icon, the same in light and dark.
    static let fill = Color(.sRGB, red: 0, green: 0, blue: 0)

    /// The rounded square's corner as a share of the icon's side, as the home screen cuts it.
    static let cornerShare = 0.2237
}

/// Settings → the app icon: the six cubes as small icons in one row (two rows of three when the text is so large that
/// six don't fit), the current one ringed. A tap sets it; iOS shows its own alert.
struct AppIconSettingsSection: View {
    @State private var current = AresiumAppIcon(alternateName: UIApplication.shared.alternateIconName)
    /// The icon being set while iOS asks (its own alert) and answers.
    @State private var pending: AresiumAppIcon?
    @ScaledMetric(relativeTo: .body) private var scaledSide = 44.0
    @Environment(\.drawnLook) private var look

    /// The icon's side: grows with the text, up to 72 pt.
    private var side: Double { min(scaledSide, AresiumAppIcon.largestPreview + inset) }
    /// The preview stands this much inside it, so that the ring keeps clear of it.
    private let inset = 4.0

    var body: some View {
        if UIApplication.shared.supportsAlternateIcons {
            SettingsSection(String(localized: "App icon")) {
                ViewThatFits(in: .horizontal) {
                    row(AresiumAppIcon.allCases)
                    VStack(spacing: 12) {
                        row(Array(AresiumAppIcon.allCases.prefix(3)))
                        row(Array(AresiumAppIcon.allCases.suffix(3)))
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("appIconPicker")
            }
        }
    }

    private func row(_ icons: [AresiumAppIcon]) -> some View {
        HStack(spacing: 0) {
            ForEach(icons) { icon in
                button(icon)
                if icon != icons.last { Spacer(minLength: 4) }
            }
        }
    }

    private func button(_ icon: AresiumAppIcon) -> some View {
        let ringed = (pending ?? current) == icon
        let ring = side + 6
        return Button { choose(icon) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: ring * AresiumAppIcon.cornerShare, style: .continuous)
                    .strokeBorder(ringed ? AnyShapeStyle(look.ink) : AnyShapeStyle(.clear), lineWidth: 1.5)
                    .frame(width: ring, height: ring)
                Image(icon.preview)
                    .resizable()
                    .scaledToFit()
                    .background(AresiumAppIcon.fill)
                    .frame(width: side - inset, height: side - inset)
                    .clipShape(RoundedRectangle(cornerRadius: (side - inset) * AresiumAppIcon.cornerShare,
                                                style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(pending != nil)
        .accessibilityLabel(Text(verbatim: icon.finish.name))
        .accessibilityAddTraits(current == icon ? .isSelected : [])
        .accessibilityIdentifier("appIcon-\(icon.rawValue)")
    }

    private func choose(_ icon: AresiumAppIcon) {
        // Not by `current`: a name left over from an older build reads as silver there, but iOS still shows it.
        guard pending == nil, icon.needsSetting(over: UIApplication.shared.alternateIconName) else { return }
        pending = icon
        Task { @MainActor in
            // On failure the ring goes back to the icon the home screen still shows.
            try? await UIApplication.shared.setAlternateIconName(icon.alternateName)
            current = AresiumAppIcon(alternateName: UIApplication.shared.alternateIconName)
            pending = nil
        }
    }
}
