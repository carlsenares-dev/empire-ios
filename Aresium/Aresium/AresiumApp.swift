import SwiftUI
import UserNotifications

@main
struct AresiumApp: App {
    @UIApplicationDelegateAdaptor(InboxLaunchDelegate.self) private var launchDelegate
    /// The lock and its window, one per launch: a language restart builds the screens again but keeps them (it is no
    /// new launch, so it does not lock).
    @State private var lockWindow: LockWindow
    /// Aresium with the look it runs in (`AresiumLaunchLook`).
    private let identity = AresiumLaunchLook.identity()
    private let showsRedesign = AresiumLaunchLook.showsRedesign()

    init() {
        AppFont.register()
        AresiumFont.register()
        #if DEBUG
        ThemeState.startSample()
        #endif
        _lockWindow = State(initialValue: LockWindow(lock: AppLock.forLaunch()))
    }

    var body: some Scene {
        WindowGroup {
            AppRoot(identity: identity, widget: .aresium, cover: .aresium) {
                Group {
                    #if DEBUG
                    if LookSampler.isOn { LookSampler() } else { ContentView(lockWindow: lockWindow) }
                    #else
                    ContentView(lockWindow: lockWindow)
                    #endif
                }
                .followsChromeChoices()                     // the chrome for the window's look and the person's choices
                .environment(\.showsRedesign, showsRedesign)
            }
        }
    }
}

/// A fresh configuration lets SwiftUI wrap our delegate without wrapping its own delegate again.
final class InboxLaunchDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler:
                                                @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// The completion-handler form, answered on the main thread (`NotificationTap`; the `async` form crashed taps).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let url = PushCenter.url(from: response.notification.request.content.userInfo)
        NotificationTap.answer(completionHandler) { MessageTapRouter.shared.open(action: action, url: url) }
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = InboxSceneDelegate.self
        return configuration
    }
}

final class InboxSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        ImportFileReader.clearInbox(excluding: connectionOptions.urlContexts.map(\.url))
    }
}
