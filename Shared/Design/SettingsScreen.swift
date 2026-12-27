import SwiftUI
import UIKit

/// The app a Settings screen belongs to.
struct SettingsApp {
    let name: String
    var accent: AppAccent? = nil        // the wall's light and the one highlight; nil = ink only (Empire)
    var sendsNotifications = false      // a Notifications row, opening the app's notification page in iOS Settings
    var serverData: URL? = nil
    /// Licences besides the fonts', on the Fonts & licences page (Aresium: its shop list's).
    var licences: [BundledLicence] = []
    /// A section to reveal once when opening Settings from a specific action.
    var initialSection: String? = nil
}

struct SettingsScreen<AppSection: View, AppHelp: View>: View {
    let app: SettingsApp
    let session: EmpireSession?
    let supportSender: SupportForm.Sender
    /// Where Privacy and Legal notice in About lead (`EmpireAppIdentity.legalSite`).
    let legalSite: URL
    /// Appearance is on the app's own look page, not under General (`EmpireAppIdentity.appearanceInOwnLook`).
    let appearanceInOwnLook: Bool
    /// Pages pushed here go back with a plain chevron (`EmpireAppIdentity.plainSettingsBack`, `settingsBack()`).
    let plainSettingsBack: Bool
    var sample = false                  // sample mode: a made-up email, nothing is sent
    let logOut: (() -> Void)?
    let appSection: AppSection
    /// The app's own rows at the top of Help (rows with `SettingsDivider` between them), above Contact & support.
    let appHelp: AppHelp

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    #if DEBUG
    /// Screenshots: `-openSupport` opens Contact & support at once.
    @State private var showsSupport = LaunchArguments.current.contains("-openSupport")
    #else
    @State private var showsSupport = false
    #endif
    #if DEBUG
    /// Screenshots: `-openLanguage` opens Settings → Language at once.
    @State private var showsLanguage = LaunchArguments.current.contains("-openLanguage")
    #else
    @State private var showsLanguage = false
    #endif
    #if DEBUG
    /// Screenshots: `-openFonts` opens Settings → About → Fonts & licences at once.
    @State private var showsFonts = LaunchArguments.current.contains("-openFonts")
    #else
    @State private var showsFonts = false
    #endif
    @Environment(\.drawnLook) private var look
    @State private var path: [AccountPage] = []
    @State private var revealedSection = false
    @State private var logOutQuestion = LogOutQuestion()
    @State private var browser = InAppBrowser()
    init(app: SettingsApp, session: EmpireSession, sample: Bool = false, logOut: @escaping () -> Void,
         @ViewBuilder appSection: () -> AppSection, @ViewBuilder help: () -> AppHelp) {
        self.app = app
        self.session = session
        self.supportSender = .login(session)
        self.legalSite = session.app.legalSite
        self.appearanceInOwnLook = session.app.appearanceInOwnLook
        self.plainSettingsBack = session.app.plainSettingsBack
        self.sample = sample
        self.logOut = logOut
        self.appSection = appSection()
        self.appHelp = help()
        #if DEBUG
        _path = State(initialValue: AccountPage.launched().map { [$0] } ?? [])
        #endif
    }

    init(app: SettingsApp, identity: EmpireAppIdentity, sample: Bool = false,
         @ViewBuilder appSection: () -> AppSection, @ViewBuilder help: () -> AppHelp) {
        self.app = app
        self.session = nil
        self.supportSender = .contact(identity)
        self.legalSite = identity.legalSite
        self.appearanceInOwnLook = identity.appearanceInOwnLook
        self.plainSettingsBack = identity.plainSettingsBack
        self.sample = sample
        self.logOut = nil
        self.appSection = appSection()
        self.appHelp = help()
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        appSection
                        general
                        help
                        about
                        if let session, let logOut {
                            account(session: session, logOut: logOut).id(Self.accountID)
                        }
                    }
                    .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 34)
                }
                .task {
                    guard let section = app.initialSection, !revealedSection else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(section, anchor: .top)
                    revealedSection = true
                }
                #if DEBUG
                .task(id: session?.token == nil) {
                    // Screenshots: `-scrollToAccount` shows the Account section (again once a sample login arrived).
                    guard session != nil, LaunchArguments.current.contains("-scrollToAccount") else { return }
                    try? await Task.sleep(for: .milliseconds(300))
                    proxy.scrollTo(Self.accountID, anchor: .bottom)
                }
                #endif
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background { SettingsWall(accent: app.accent) }
            .navigationTitle(Text("Settings", tableName: "Shared"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        if look.look.plainBarButtons {
                            Text("Done", tableName: "Shared").lookFont(17, weight: .semibold).foregroundStyle(look.ink)
                        } else {
                            Text("Done", tableName: "Shared")
                        }
                    }
                }
                .sharedBackgroundVisibility(look.look.plainBarButtons ? .hidden : .automatic)
            }
            .navigationDestination(for: AccountPage.self) { page in
                if let session {
                    switch page {
                    case .changePassword:
                        ChangePasswordScreen(app: app, session: session, sample: sample, closeSettings: accountEnded)
                    case .leave: LeaveAppScreen(app: app, session: session, sample: sample, closeSettings: accountEnded)
                    case .delete: DeleteAccountScreen(app: app, session: session, sample: sample, closeSettings: accountEnded)
                    }
                }
            }
        }
        .environment(\.plainSettingsBack, plainSettingsBack)
        .inAppBrowser(browser)
        .tint(look.ownAccent ?? look.ink)
        .toggleStyle(EmpireSwitchStyle(accent: app.accent))
        .presentationDetents([.large])
        .presentationBackground(look.ground)
        .sheet(isPresented: $showsSupport) {
            SupportSheet(sender: supportSender, accent: app.accent, sample: sample)
        }
    }

    private static var accountID: String { "settings-account" }

    // MARK: sections

    private var general: some View {
        SettingsSection(String(localized: LocalizedStringResource("General", table: "Shared", locale: .appLanguage))) {
            Button { showsLanguage = true } label: {
                SettingsRow(symbol: "globe", title: String(localized: LocalizedStringResource("Language", table: "Shared",
                                                                             locale: .appLanguage)),
                            value: AppLanguage.current.name)
            }
            .buttonStyle(SettingsRowStyle())
            .navigationDestination(isPresented: $showsLanguage) { LanguageScreen(app: app).settingsBack() }
            if !appearanceInOwnLook {
                SettingsDivider()
                AppearanceSettingsRow(app: app)
            }
            if app.sendsNotifications {
                SettingsDivider()
                Button { open(UIApplication.openNotificationSettingsURLString) } label: {
                    SettingsRow(symbol: "bell", title: String(localized: LocalizedStringResource("Notifications", table: "Shared",
                                                                                 locale: .appLanguage)),
                                subtitle: String(localized: LocalizedStringResource("In iOS Settings", table: "Shared",
                                                                                    locale: .appLanguage)),
                                trailing: .external)
                }
                .buttonStyle(SettingsRowStyle())
            }
        }
    }

    private var help: some View {
        SettingsSection(String(localized: LocalizedStringResource("Help", table: "Shared", locale: .appLanguage))) {
            if !(appHelp is EmptyView) {
                appHelp
                SettingsDivider()
            }
            Button { showsSupport = true } label: {
                SettingsRow(symbol: "envelope", title: String(localized: LocalizedStringResource("Contact & support", table: "Shared",
                                                                             locale: .appLanguage)))
            }
            .buttonStyle(SettingsRowStyle())
        }
    }

    private var about: some View {
        SettingsSection(String(localized: LocalizedStringResource("About", table: "Shared", locale: .appLanguage))) {
            Button { openLegal(.privacy) } label: {
                SettingsRow(symbol: "hand.raised", title: String(localized: LocalizedStringResource("Privacy", table: "Shared",
                                                                             locale: .appLanguage)),
                            trailing: .external)
            }
            .buttonStyle(SettingsRowStyle())
            SettingsDivider()
            Button { openLegal(.imprint) } label: {
                SettingsRow(symbol: "doc.text", title: String(localized: LocalizedStringResource("Legal notice", table: "Shared",
                                                                             locale: .appLanguage)),
                            trailing: .external)
            }
            .buttonStyle(SettingsRowStyle())
            SettingsDivider()
            Button { showsFonts = true } label: {
                SettingsRow(symbol: "textformat", title: String(localized: LocalizedStringResource("Fonts & licences", table: "Shared",
                                                                             locale: .appLanguage)))
            }
            .buttonStyle(SettingsRowStyle())
            .navigationDestination(isPresented: $showsFonts) { FontsScreen(accent: app.accent, licences: app.licences).settingsBack() }
            SettingsDivider()
            HStack {
                if look.look.rowSymbols { SettingsRowSymbol(name: "info.circle").padding(.trailing, 2) }
                Text("Version", tableName: "Shared").lookFont(15, weight: .medium).foregroundStyle(look.ink)
                Spacer(minLength: 12)
                Text(verbatim: AppVersion.text()).lookNumberFont(13, weight: .regular).foregroundStyle(look.secondary)
            }
            .frame(minHeight: 50).padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
        }
    }

    private func account(session: EmpireSession, logOut: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            SettingsSection(String(localized: LocalizedStringResource("Account", table: "Shared", locale: .appLanguage))) {
                if let email = sample ? "sample@example.com" : session.email {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Signed in as", tableName: "Shared").lookFont(12).foregroundStyle(look.muted)
                        Text(verbatim: email).lookFont(15, weight: .medium).foregroundStyle(look.ink)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading).padding(.horizontal, 16)
                    .accessibilityElement(children: .combine)
                    SettingsDivider()
                }
                NavigationLink(value: AccountPage.changePassword) {
                    SettingsRow(title: String(localized: LocalizedStringResource("Change password", table: "Shared",
                                                                                 locale: .appLanguage)))
                }
                .buttonStyle(SettingsRowStyle())
                SettingsDivider()
                Button { logOutQuestion.ask() } label: {
                    SettingsRow(title: String(localized: LocalizedStringResource("Log out", table: "Shared",
                                                                                 locale: .appLanguage)),
                                subtitle: String(localized: LocalizedStringResource("In all Ares apps on this iPhone",
                                                                                    table: "Shared",
                                                                                    locale: .appLanguage)),
                                trailing: .none)
                }
                .buttonStyle(SettingsRowStyle())
                .confirmationDialog(Text(verbatim: LogOutQuestion.title()),
                                    isPresented: Binding(get: { logOutQuestion.isAsking },
                                                         set: { if !$0 { logOutQuestion.cancel() } }),
                                    titleVisibility: .visible) {
                    Button(role: .destructive) {
                        logOutQuestion.confirm {
                            dismiss()
                            logOut()
                        }
                    } label: { Text("Log out", tableName: "Shared") }
                    Button(role: .cancel) { logOutQuestion.cancel() } label: { Text("Cancel", tableName: "Shared") }
                } message: {
                    Text(verbatim: LogOutQuestion.message())
                }
            }
            // Leaving and deleting apart from the everyday rows, in the hub's soft red. Leaving only while the account
            // has this app.
            VStack(spacing: 0) {
                if sample || session.services.contains(session.app.service) {
                    NavigationLink(value: AccountPage.leave) {
                        SettingsRow(title: String(localized: LocalizedStringResource("Leave \(app.name)", table: "Shared",
                                                                                     locale: .appLanguage)), tint: FormButtonStyle.dangerInk)
                    }
                    .buttonStyle(SettingsRowStyle())
                    SettingsDivider()
                }
                NavigationLink(value: AccountPage.delete) {
                    SettingsRow(title: String(localized: LocalizedStringResource("Delete Ares account",
                                                                                 table: "Shared", locale: .appLanguage)),
                                tint: FormButtonStyle.dangerInk)
                }
                .buttonStyle(SettingsRowStyle())
            }
            .glassCard()
        }
    }

    /// Close Settings after the account leaves. In sample mode also leave the sample.
    private func accountEnded() {
        dismiss()
        if sample { logOut?() }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) { openURL(url) }
    }

    /// A legal page inside the app; Safari only if the in-app browser cannot show it.
    private func openLegal(_ page: LegalPage) {
        let url = page.url(on: legalSite)
        if !browser.open(url) { openURL(url) }
    }
}

extension SettingsScreen where AppHelp == EmptyView {
    init(app: SettingsApp, session: EmpireSession, sample: Bool = false, logOut: @escaping () -> Void,
         @ViewBuilder appSection: () -> AppSection) {
        self.init(app: app, session: session, sample: sample, logOut: logOut, appSection: appSection) { EmptyView() }
    }

    init(app: SettingsApp, identity: EmpireAppIdentity, sample: Bool = false,
         @ViewBuilder appSection: () -> AppSection) {
        self.init(app: app, identity: identity, sample: sample, appSection: appSection) { EmptyView() }
    }
}

extension SettingsScreen where AppSection == EmptyView, AppHelp == EmptyView {
    init(app: SettingsApp, session: EmpireSession, sample: Bool = false, logOut: @escaping () -> Void) {
        self.init(app: app, session: session, sample: sample, logOut: logOut) { EmptyView() }
    }
}

// MARK: - pieces (public so an app's own section can look the same)

/// A section of the Settings screen: a tracked-caps heading over one glass card of rows.
struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content
    @Environment(\.drawnLook) private var look

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(text: title).padding(.leading, look.headingInset)
            VStack(spacing: 0) { content }.glassCard()
        }
        .padding(.top, 26)
    }
}

/// A note on a page of such sections (what they do, where their data is): it starts where their headings start.
struct SettingsNote: View {
    let text: String
    @Environment(\.drawnLook) private var look

    var body: some View { FormNote(text: text, inset: look.headingInset) }
}

/// One row: the title on the left, an optional quiet value, and where it leads (a page, or out of the app). At the
/// accessibility sizes the value stands under the title, both in whole words (`WholeWords`).
struct SettingsRow: View {
    enum Trailing { case push, external, none }

    /// The row's symbol, shown where the app's look has row symbols (`AppLook.rowSymbols`).
    var symbol: String? = nil
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var trailing: Trailing = .push
    /// The title's colour (the hub's soft red for leaving and deleting); nil: ink.
    var tint: Color? = nil
    @Environment(\.drawnLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 10) {
            if look.look.rowSymbols, let symbol { SettingsRowSymbol(name: symbol) }
            if typeSize.isAccessibilitySize {
                // The value under the title, each in whole words: beside it the title kept room for a few letters.
                VStack(alignment: .leading, spacing: 2) {
                    WholeWords(title).lookFont(15, weight: .medium).foregroundStyle(tint ?? look.ink)
                    if let subtitle { WholeWords(subtitle).lookFont(12).foregroundStyle(look.muted) }
                    if let value { WholeWords(value).lookFont(15).foregroundStyle(look.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).lookFont(15, weight: .medium).foregroundStyle(tint ?? look.ink)
                    if let subtitle { Text(subtitle).lookFont(12).foregroundStyle(look.muted) }
                }
                Spacer(minLength: 12)
                if let value { Text(value).lookFont(15).foregroundStyle(look.secondary).lineLimit(1) }
            }
            switch trailing {
            case .push:
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(look.mark)
            case .external:
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(look.mark)
            case .none:
                EmptyView()
            }
        }
        .frame(minHeight: subtitle == nil ? 50 : 58).padding(.horizontal, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The thin line between rows inside a card.
struct SettingsDivider: View {
    /// The rows have a symbol where the look has them; false: rows that never have one (a choice page's).
    var symbols = true
    @Environment(\.drawnLook) private var look
    var body: some View {
        // The line starts under the words, as iOS's own lists draw it: after the symbol where the rows have one.
        Rectangle().fill(look.line).frame(height: 1)
            .padding(.leading, symbols && look.look.rowSymbols ? 16 + SettingsRowSymbol.width + 10 : 16).padding(.trailing, 16)
    }
}

/// A choice page's mark on the chosen row (Language, Appearance, a look's choice): 14 pt at the standard text size,
/// growing with the rows' words up to one and a half times that.
struct SettingsCheckmark: View {
    let tint: Color

    var body: some View {
        Image(systemName: "checkmark")
            .modifier(FaceFont(face: .system(tabularDigits: false), size: 14, weight: .semibold, relativeTo: .subheadline,
                               maximum: 21))
            .foregroundStyle(tint)
    }
}

/// A Settings row's symbol: in the accent (else ink), in a fixed column so the rows' words line up.
struct SettingsRowSymbol: View {
    let name: String
    @Environment(\.drawnLook) private var look

    static let width: CGFloat = 26

    var body: some View {
        Image(systemName: name).font(.system(size: 16, weight: .medium))
            .foregroundStyle(look.ownAccent ?? look.ink)
            .frame(width: Self.width)
            .accessibilityHidden(true)
    }
}

extension View {
    /// A row of the app's own (a switch, …) with its symbol at the start where the app's look has row symbols
    /// (`AppLook.rowSymbols`); else as it is. Before the row's padding.
    func settingsSymbol(_ name: String) -> some View { modifier(SettingsSymbol(name: name)) }
}

private struct SettingsSymbol: ViewModifier {
    let name: String
    @Environment(\.drawnLook) private var look

    func body(content: Content) -> some View {
        if look.look.rowSymbols {
            HStack(spacing: 10) {
                SettingsRowSymbol(name: name)
                content
            }
        } else {
            content
        }
    }
}

/// A row that answers a press with a faint shade, like the rows of iOS's own lists.
struct SettingsRowStyle: ButtonStyle {
    @Environment(\.drawnLook) private var look

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                // A new look starts it anew: a highlight still fading out would keep the old look's colour over the new one.
                (configuration.isPressed ? look.press : .clear)
                    .id(look.window)
                    .transition(.identity)
            }
    }
}

/// The wall, with the app's accent as a faint light when it has one that lights it (`AppAccent.lightsWall`) and the
/// app's look keeps it; else the look's ground.
struct SettingsWall: View {
    let accent: AppAccent?
    @Environment(\.drawnLook) private var look

    var body: some View {
        if let light = look.wallLight(accent) { ProvinceWall(accent: light) } else { look.ground.ignoresSafeArea() }
    }
}

// MARK: - About pages

/// Settings → About → Fonts & licences: the two typefaces, each opening its licence, and the app's other licences
/// (`SettingsApp.licences`) in a card of their own; with none, the fonts' card alone, as before.
struct FontsScreen: View {
    let accent: AppAccent?
    var licences: [BundledLicence] = []
    @Environment(\.drawnLook) private var look
    #if DEBUG
    /// Screenshots: `-openLicence <name>` opens that licence at once (`-openFonts -openLicence name-suggestion-index`).
    @State private var shown: BundledLicence?
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if licences.isEmpty {
                    VStack(spacing: 0) { fonts }.glassCard().padding(.top, 22)
                } else {
                    SettingsSection(String(localized: LocalizedStringResource("Fonts", table: "Shared",
                                                                              locale: .appLanguage))) { fonts }
                    let data = licences.filter { $0.kind == .data }, code = licences.filter { $0.kind == .code }
                    if !data.isEmpty {
                        SettingsSection(String(localized: LocalizedStringResource("Data", table: "Shared",
                                                                                  locale: .appLanguage))) { rows(data) }
                    }
                    if !code.isEmpty {
                        SettingsSection(String(localized: LocalizedStringResource("Code", table: "Shared",
                                                                                  locale: .appLanguage))) { rows(code) }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background { SettingsWall(accent: accent) }
        .navigationTitle(Text("Fonts & licences", tableName: "Shared"))
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .navigationDestination(item: $shown) { licence in
            LicenceScreen(title: licence.name, text: licence.text(), accent: accent, links: licence.links).settingsBack()
        }
        .task {
            let arguments = LaunchArguments.current
            if let index = arguments.firstIndex(of: "-openLicence"), arguments.indices.contains(index + 1) {
                shown = licences.first { $0.name == arguments[index + 1] }
            }
        }
        #endif
    }

    /// One card's licences, each opening its text.
    @ViewBuilder private func rows(_ licences: [BundledLicence]) -> some View {
        ForEach(Array(licences.enumerated()), id: \.element.id) { index, licence in
            if index > 0 { SettingsDivider() }
            NavigationLink {
                LicenceScreen(title: licence.name, text: licence.text(), accent: accent, links: licence.links).settingsBack()
            } label: {
                row(Text(verbatim: licence.name).lookFont(15, weight: .medium),
                    detail: "\(licence.purpose), \(licence.licenceName)")
            }
            .buttonStyle(SettingsRowStyle())
        }
    }

    /// The typefaces' rows (the card is the caller's: alone, or a section's).
    @ViewBuilder private var fonts: some View {
        ForEach(Array(BundledFont.allCases.enumerated()), id: \.element) { index, font in
            if index > 0 { SettingsDivider() }
            NavigationLink {
                LicenceScreen(title: font.rawValue, text: font.licence(), accent: accent).settingsBack()
            } label: {
                row(Text(verbatim: font.rawValue)
                        .font(font == .jetBrainsMono ? AppFont.number(15, weight: .medium) : AppFont.text(15, weight: .medium)),
                    detail: BundledFont.licenceName)
            }
            .buttonStyle(SettingsRowStyle())
        }
    }

    private func row(_ title: some View, detail: String) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                title.foregroundStyle(look.ink)
                Text(verbatim: detail).lookFont(12).foregroundStyle(look.muted)
            }
            Spacer(minLength: 12)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(look.mark)
        }
        .frame(minHeight: 58).padding(.horizontal, 16).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One licence file, as it ships with the app (English, like the licence itself): a typeface's or another licence's.
struct LicenceScreen: View {
    let title: String
    let text: String?
    let accent: AppAccent?
    var links: [BundledLicence.SourceLink] = []
    @Environment(\.drawnLook) private var look

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(links, id: \.url) { link in
                    Link(destination: link.url) {
                        Text(verbatim: link.title).lookFont(14, weight: .medium)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 4)
                }
                let paragraphs = text.map(LicenceParagraph.paragraphs) ?? []
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                    if paragraph.isHeading {
                        SectionHeading(text: paragraph.text).padding(.top, 10)
                    } else {
                        Text(verbatim: paragraph.text)
                            .lookFont(index == 0 ? 14 : 13, weight: index == 0 ? .medium : .regular)
                            .foregroundStyle(index == 0 ? look.ink : look.secondary)
                            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background { SettingsWall(accent: accent) }
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
    }
}
