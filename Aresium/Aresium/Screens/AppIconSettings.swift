import SwiftUI
import UIKit

/// One icon the home screen can show.
enum AresiumAppIcon: String, CaseIterable, Identifiable {
    case original
    case cubeMirror
    case cubeOneLine

    var id: String { rawValue }

    /// The name iOS knows the icon by: nil is the primary icon, the others match the `.icon` documents' names.
    var alternateName: String? {
        switch self {
        case .original: nil
        case .cubeMirror: "CubeMirror"
        case .cubeOneLine: "CubeOneLine"
        }
    }

    /// The icon iOS reports as current; an unknown name (an icon a later build removed) reads as the original.
    init(alternateName: String?) {
        self = Self.allCases.first { $0.alternateName == alternateName } ?? .original
    }

    var title: String {
        switch self {
        case .original: String(localized: "Original")
        case .cubeMirror: String(localized: "Cube with mirror")
        case .cubeOneLine: String(localized: "Cube with one line")
        }
    }

    var preview: String {
        switch self {
        case .original: "IconPreviewOriginal"
        case .cubeMirror: "IconPreviewCubeMirror"
        case .cubeOneLine: "IconPreviewCubeOneLine"
        }
    }
}

struct AppIconSettingsSection: View {
    @State private var current = AresiumAppIcon(alternateName: UIApplication.shared.alternateIconName)
    /// The icon being set while iOS asks (its own alert) and answers.
    @State private var pending: AresiumAppIcon?

    var body: some View {
        if UIApplication.shared.supportsAlternateIcons {
            VStack(alignment: .leading, spacing: 0) {
                SettingsSection(String(localized: "App icon")) {
                    ForEach(AresiumAppIcon.allCases) { icon in
                        if icon != AresiumAppIcon.allCases.first { SettingsDivider() }
                        Button { choose(icon) } label: { row(icon) }
                            .buttonStyle(SettingsRowStyle())
                            .disabled(pending != nil)
                    }
                }
                FormNote(text: String(localized: "The two cube icons are a test. Which icon the App Store shows isn't decided yet."))
                    .padding(.top, 10)
            }
        }
    }

    private func row(_ icon: AresiumAppIcon) -> some View {
        HStack(spacing: 12) {
            Image(icon.preview)
                .resizable()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            Text(icon.title).font(.system(.subheadline, weight: .medium)).foregroundStyle(AresiumColor.ink)
            Spacer(minLength: 12)
            if (pending ?? current) == icon {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(AresiumColor.steel)
            }
        }
        .frame(minHeight: 60).padding(.horizontal, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current == icon ? .isSelected : [])
    }

    private func choose(_ icon: AresiumAppIcon) {
        guard icon != current, pending == nil else { return }
        pending = icon
        Task { @MainActor in
            // On failure the check mark goes back to the icon the home screen still shows.
            try? await UIApplication.shared.setAlternateIconName(icon.alternateName)
            current = AresiumAppIcon(alternateName: UIApplication.shared.alternateIconName)
            pending = nil
        }
    }
}
