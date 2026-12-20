import SwiftUI
import UIKit

// The lock's screens (the logic is `AppLock`): the lock screen in a window of its own above everything, and the code
// pad that the lock screen and Settings → Lock → Own code share. Aresium's look: the app switcher cover's wall and band
// (`PrivacyCover`), keys in the header buttons' quiet look (card and line), digits in the text face with even-width figures (v3), ink only.

// MARK: - the code pad

/// Six dots for the digits typed so far: filled with ink for each, a thin ring for the rest. Shakes when `shake` grows.
struct CodeDots: View {
    let count: Int
    var shake = 0

    var body: some View {
        HStack(spacing: 18) {
            ForEach(0..<LockCode.length, id: \.self) { index in
                Circle()
                    .fill(AresiumColor.ink.opacity(index < count ? 1 : 0))
                    .overlay(Circle().strokeBorder(index < count ? AresiumColor.ink : AresiumColor.muted, lineWidth: 1.5))
                    .frame(width: 13, height: 13)
            }
        }
        .modifier(Shake(amount: CGFloat(shake)))
        .animation(.easeOut(duration: 0.4), value: shake)
        .accessibilityElement()
        .accessibilityLabel(Text("\(count) of \(LockCode.length) digits"))
    }

    /// A short side-to-side shake, as the iPhone's own code screen does on a wrong code.
    private struct Shake: GeometryEffect {
        var amount: CGFloat
        var animatableData: CGFloat {
            get { amount }
            set { amount = newValue }
        }
        func effectValue(size: CGSize) -> ProjectionTransform {
            ProjectionTransform(CGAffineTransform(translationX: 9 * sin(amount * .pi * 4), y: 0))
        }
    }
}

/// 1 to 9, then a key of the caller's (Face ID on the lock screen), 0 and delete. The keys keep their size at large
/// text sizes, as the iPhone's own keypad does; each says its digit to VoiceOver. `disabled` turns off the digits and
/// delete (a wait after wrong codes), never the caller's key.
struct CodeKeypad<Corner: View>: View {
    var disabled = false
    let type: (Character) -> Void
    let delete: () -> Void
    @ViewBuilder var corner: Corner

    private let rows: [[Character]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    var body: some View {
        Grid(horizontalSpacing: 14, verticalSpacing: 12) {
            ForEach(rows, id: \.self) { row in
                GridRow { ForEach(row, id: \.self) { digit in key(digit) } }
            }
            GridRow {
                corner.frame(width: Self.keyWidth, height: Self.keyHeight)
                key("0")
                Button(action: delete) {
                    Image(systemName: "delete.left").scaledFont(20, cap: 1.25)
                        .foregroundStyle(AresiumColor.ink2)
                        .frame(width: Self.keyWidth, height: Self.keyHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Delete"))
                .disabled(disabled).opacity(disabled ? 0.45 : 1)
            }
        }
    }

    static var keyWidth: CGFloat { 92 }
    static var keyHeight: CGFloat { 58 }

    private func key(_ digit: Character) -> some View {
        Button { type(digit) } label: {
            Text(verbatim: String(digit))
                .scaledFont(24, weight: .semibold, cap: 1.25, tabularDigits: true)
                .foregroundStyle(AresiumColor.ink)
                .frame(width: Self.keyWidth, height: Self.keyHeight)
        }
        .buttonStyle(KeyStyle())
        .disabled(disabled).opacity(disabled ? 0.45 : 1)     // the corner key (Face ID) stays: a wait is for codes only
    }

    /// A digit on the wall, with iOS's faint shade while pressed.
    private struct KeyStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: AresiumRadius.medium, style: .continuous)
            configuration.label
                .background(shape.fill(AresiumColor.press.opacity(configuration.isPressed ? 1 : 0)))
                .contentShape(shape)
        }
    }
}

extension CodeKeypad where Corner == Color {
    init(disabled: Bool = false, type: @escaping (Character) -> Void, delete: @escaping () -> Void) {
        self.init(disabled: disabled, type: type, delete: delete) { Color.clear }
    }
}

// MARK: - the lock screen

/// What shows while Aresium is locked: the app switcher cover's wall and band, then either the code (dots, keypad with
/// a Face ID key when Face ID is on, "Forgot the code?") or, with Face ID alone, one Face ID button. Calm: no slogans,
/// nothing of the data.
struct LockScreen: View {
    let lock: AppLock
    /// Deletes Aresium's data on this iPhone and the lock (`ContentView`).
    let forgot: () async throws -> Void

    @State private var entry = CodeEntry()
    @State private var shake = 0
    @State private var wrongLine = false
    @State private var confirmsForgot = false
    @State private var forgetting = false
    @State private var forgotProblem: String?
    /// The wordmark's height, as the Face ID button stands 44 pt under it.
    @State private var markHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            if lock.unreadable {
                GeometryReader { proxy in
                    ScrollView {
                        unreadableLayout
                            .frame(minHeight: proxy.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            } else if lock.hasCode {
                GeometryReader { proxy in codeLayout(width: proxy.size.width, height: proxy.size.height) }
            } else {
                // Measured over the whole screen, as the cover is, so the band sits exactly where the cover has it.
                GeometryReader { proxy in faceIDLayout(width: proxy.size.width, height: proxy.size.height) }.ignoresSafeArea()
            }
        }
        .sensoryFeedback(.error, trigger: shake)
        .deleteQuestion(Text("Forgot the code?"), isPresented: $confirmsForgot, delete: Text("Delete Aresium data"),
                        message: Text("A forgotten code can’t be reset. Deleting Aresium’s data on this iPhone removes the code with it; afterwards you can restore an export."),
                        deletes: forget)
    }

    /// The lock settings can't be read: Retry, and, as on the code's screen, "Forgot the code?" (it deletes Aresium's
    /// data on this iPhone, then the lock; a lock that can't be removed either brings this screen back).
    private var unreadableLayout: some View {
        VStack(spacing: 16) {
            Text("Aresium couldn’t read the lock settings.")
                .aresiumType(.body)
                .foregroundStyle(AresiumColor.ink)
                .multilineTextAlignment(.center)
            Button(action: lock.retryReadingSettings) {
                Text("Retry")
                    .aresiumType(.bodyStrong)
                    .foregroundStyle(AresiumColor.steel)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(forgetting || lock.isRecovering)
            forgotButton
            if let forgotProblem {
                FormProblem(text: forgotProblem)
            } else if forgetting {
                ProgressView().tint(AresiumColor.ink2)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    /// "Forgot the code?", quieter than the screen's own action: asks before deleting.
    private var forgotButton: some View {
        Button { confirmsForgot = true } label: {
            Text("Forgot the code?").font(Font.system(.footnote, weight: .medium)).foregroundStyle(AresiumColor.ink2)
                .multilineTextAlignment(.center)
                .frame(minHeight: 44).padding(.horizontal, 16).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(forgetting)
    }

    // MARK: with a code

    private func codeLayout(width: CGFloat, height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // The cover's band, in the middle of the room above the code.
                Spacer(minLength: 24)
                mark(width: width)
                Spacer(minLength: 28)
                Text("Enter your code").font(Font.system(.body, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, LookSpace.margin)
                    .accessibilityAddTraits(.isHeader)
                CodeDots(count: entry.digits.count, shake: reduceMotion ? 0 : shake).padding(.top, 22)
                status.frame(minHeight: 40).padding(.top, 10).padding(.horizontal, 24)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    CodeKeypad(disabled: lock.remainingWait() > 0 || lock.isChecking || forgetting || lock.isRecovering,
                               type: type, delete: { entry.delete() }) {
                        if lock.faceID {
                            Button { Task { await lock.unlockWithBiometrics() } } label: {
                                Image(systemName: biometrySymbol).scaledFont(24, cap: 1.25)
                                    .foregroundStyle(AresiumColor.ink2)
                                    .frame(width: CodeKeypad<Color>.keyWidth, height: CodeKeypad<Color>.keyHeight)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(lock.isRecovering)
                            .accessibilityLabel(Text(unlockWithBiometry))
                        } else {
                            Color.clear
                        }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .padding(.top, 24)
                forgotButton
                    .padding(.top, 14).padding(.bottom, 6)
            }
            .frame(maxWidth: .infinity, minHeight: height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
    }

    /// Under the dots: a wrong code, the wait after too many, or why "Forgot the code?" did not go through.
    @ViewBuilder private var status: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let wait = lock.remainingWait()
            Group {
                if let forgotProblem {
                    FormProblem(text: forgotProblem)
                } else if wait > 0 {
                    Text("Too many wrong codes. Try again in \(Self.clock(wait)).")
                        .foregroundStyle(AresiumColor.ink2)
                } else if wrongLine {
                    Text("Wrong code").foregroundStyle(FormProblem.ink)
                } else if lock.isChecking || forgetting {
                    ProgressView().tint(AresiumColor.ink2)
                }
            }
            .font(Font.system(.footnote, weight: .medium)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func type(_ digit: Character) {
        wrongLine = false
        entry.type(digit)
        guard entry.isComplete else { return }
        let typed = entry.digits
        Task {
            let result = await lock.enterCode(typed)
            entry.clear()
            if result == .wrong || result == .waiting {       // a stale answer (the lock changed meanwhile) says nothing
                wrongLine = result == .wrong
                shake += 1
            }
        }
    }

    private func forget() {
        forgetting = true
        forgotProblem = nil
        Task {
            do { try await forgot() } catch { forgotProblem = error.localizedDescription }
            forgetting = false
        }
    }

    /// "4:59": minutes and seconds of a wait, rounded up.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: with Face ID alone

    /// The cover as it is (the band in the middle of the wall), with one Face ID button 44 pt under it; the button grows
    /// downwards at large text sizes, so the band stays where the cover has it.
    private func faceIDLayout(width: CGFloat, height: CGFloat) -> some View {
        let band = markHeight
        return ZStack(alignment: .top) {
            mark(width: width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { markHeight = $0 }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if lock.faceID {
                Button { Task { await lock.unlockWithBiometrics() } } label: {
                    Label { Text(unlockWithBiometry) } icon: { Image(systemName: biometrySymbol) }
                        .font(Font.system(.subheadline, weight: .semibold)).foregroundStyle(AresiumColor.ink)
                        .padding(.horizontal, 22).frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(lock.isAuthenticating || lock.isRecovering)
                .padding(.horizontal, 24)
                .padding(.top, (height + band) / 2 + 44)
            }
        }
        .frame(width: width, height: height)
    }

    /// The app switcher's cover wordmark (`PrivacyCover.aresium`): "ARESIUM" in Marcellus in the chrome, inside the
    /// screen's margins.
    private func mark(width: CGFloat) -> some View {
        ChromeLetters(width: width).followsChromeChoices()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Aresium"))
    }

    // MARK: words and marks

    private var biometrySymbol: String {
        switch lock.biometry {
        case .touchID: "touchid"
        case .opticID: "opticid"
        case .faceID: "faceid"
        case .none: "lock.open"
        }
    }

    private var unlockWithBiometry: String {
        switch lock.biometry {
        case .touchID: String(localized: "Unlock with Touch ID")
        case .opticID: String(localized: "Unlock with Optic ID")
        case .faceID: String(localized: "Unlock with Face ID")
        case .none: String(localized: "Unlock")
        }
    }
}

// MARK: - the window

/// The lock screen's own window, above everything the app shows (sheets, alerts, and the app switcher cover: while
/// locked, the lock screen is all there is to see). It follows `AppLock`: shown when it locks (at launch, and coming
/// back after more than 10 seconds in the background, before the app is seen), faded out when it opens. It tells the
/// lock when the scene goes to the background, comes back, and is active (Face ID is offered once by itself).
/// One per launch (`AresiumApp`); `ContentView` attaches it to the app's window and hands it "Forgot the code?".
@MainActor
final class LockWindow {
    let lock: AppLock
    /// Deletes Aresium's data on this iPhone and the lock (`ContentView`).
    var forgot: () async throws -> Void = {}
    private weak var appWindow: UIWindow?
    private var window: UIWindow?
    private var host: UIHostingController<AnyView>?
    private var observers: [NSObjectProtocol] = []

    init(lock: AppLock) {
        self.lock = lock
        lock.lockedChanged = { [weak self] locked in
            if locked { self?.show() } else { self?.hide() }
        }
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Called whenever the app's window is known; a window it already serves changes nothing.
    func attach(to appWindow: UIWindow?) {
        guard let appWindow, appWindow !== self.appWindow, let scene = appWindow.windowScene else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        window?.isHidden = true
        self.appWindow?.accessibilityElementsHidden = false
        self.appWindow = appWindow

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 2              // the app switcher cover is .alert + 1
        let host = UIHostingController(rootView: content())
        host.view.backgroundColor = UIColor(named: "LaunchBackground")
        window.rootViewController = host
        window.accessibilityViewIsModal = true
        host.view.accessibilityViewIsModal = true
        window.accessibilityElementsHidden = true
        window.isHidden = true
        self.window = window
        self.host = host

        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIScene.didEnterBackgroundNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lock.enteredBackground() }
            },
            center.addObserver(forName: UIScene.willEnterForegroundNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lock.willEnterForeground() }
            },
            center.addObserver(forName: UIScene.didActivateNotification, object: scene, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lock.becameActive() }
            },
        ]
        if lock.isLocked { show() }
        if scene.activationState == .foregroundActive { lock.becameActive() }
    }

    private func content() -> AnyView {
        AnyView(LockScreen(lock: lock) { [weak self] in try await self?.forgot() }
            .environment(\.locale, AppLanguage.current.locale))
    }

    private func show() {
        guard let window, let host else { return }
        appWindow?.accessibilityElementsHidden = true
        window.accessibilityElementsHidden = false
        host.rootView = content()                       // in the language and the mode the app shows now
        window.overrideUserInterfaceStyle = appWindow?.overrideUserInterfaceStyle ?? .unspecified
        appWindow?.endEditing(true)                     // no keyboard over the lock, no typing into the hidden app
        window.layer.removeAllAnimations()
        window.alpha = 1
        window.isHidden = false
        window.makeKey()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private func hide() {
        guard let window else { return }
        window.accessibilityElementsHidden = true
        appWindow?.accessibilityElementsHidden = false
        guard !window.isHidden else { return }
        appWindow?.makeKey()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            window.alpha = 0
        } completion: { [weak self] finished in
            if finished, self?.lock.isLocked == false { window.isHidden = true }
        }
    }
}

/// Finds the app's window for the lock window (`LockWindow.attach`).
struct LockWindowReader: UIViewRepresentable {
    let lockWindow: LockWindow

    func makeUIView(context: Context) -> ReaderView { ReaderView(lockWindow: lockWindow) }
    func updateUIView(_ view: ReaderView, context: Context) {}

    final class ReaderView: UIView {
        let lockWindow: LockWindow
        init(lockWindow: LockWindow) {
            self.lockWindow = lockWindow
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            lockWindow.attach(to: window)
        }
    }
}
