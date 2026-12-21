import SwiftUI

extension View {
    /// Makes a button one accessibility element of its own (its words and value set on it after this) that still does
    /// the button's action when VoiceOver activates it: an element that leaves out its children leaves out the
    /// button's own activation with them.
    func buttonElement(_ action: @escaping () -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }
}
