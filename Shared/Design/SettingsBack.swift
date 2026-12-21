import SwiftUI

extension EnvironmentValues {
    /// Pages pushed inside this Settings go back with a plain chevron (`EmpireAppIdentity.plainSettingsBack`); Settings
    /// sets it on its stack.
    @Entry var plainSettingsBack = false
}

extension View {
    /// A page pushed inside Settings: the system's back button, or where the app's identity asks for it a plain chevron,
    /// with the system's back swipe kept (`backSwipe`). `holds`: the page cannot be left now, by button or swipe.
    func settingsBack(holds: Bool = false) -> some View { modifier(SettingsBack(holds: holds)) }
}

/// Back on a page pushed inside Settings (`settingsBack(holds:)`).
private struct SettingsBack: ViewModifier {
    let holds: Bool
    @Environment(\.plainSettingsBack) private var plain
    @Environment(\.dismiss) private var dismiss
    @Environment(\.drawnLook) private var look

    func body(content: Content) -> some View {
        // `plain` is the stack's and the same on every page, so a page keeps its identity while `holds` changes.
        if plain {
            content
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    if !holds {
                        ToolbarItem(placement: .topBarLeading) {
                            PlainBackButton(tint: look.ownAccent ?? look.ink) { dismiss() }
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
                .backSwipe(!holds)
        } else {
            content.navigationBarBackButtonHidden(holds)
        }
    }
}

/// Back as a plain chevron in the look's accent, no bubble, 44 pt to tap.
struct PlainBackButton: View {
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .modifier(FaceFont(face: .system(tabularDigits: false), size: 19, weight: .semibold,
                                   relativeTo: .title3, maximum: 29))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Back", tableName: "Shared"))
        // The system back button's identifier, so UI automation finds back the same way on every page.
        .accessibilityIdentifier("BackButton")
    }
}
