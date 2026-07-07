import UIKit

private enum HomeScreenQuickAction {
    static let deletionFeedbackType = "com.david.socialmediablocker.deletionFeedback"
    static let deletionFeedbackTitle = "Deleting? Tell us why"
    static let deletionFeedbackSubtitle = "Send feedback before you delete."
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        configureHomeScreenQuickActions(for: application)
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: connectingSceneSession.configuration.name,
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = AppSceneDelegate.self
        return configuration
    }

    private func configureHomeScreenQuickActions(for application: UIApplication) {
        application.shortcutItems = [
            UIApplicationShortcutItem(
                type: HomeScreenQuickAction.deletionFeedbackType,
                localizedTitle: HomeScreenQuickAction.deletionFeedbackTitle,
                localizedSubtitle: HomeScreenQuickAction.deletionFeedbackSubtitle,
                icon: UIApplicationShortcutIcon(systemImageName: "square.and.pencil"),
                userInfo: nil
            )
        ]
    }
}

final class AppSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let shortcutItem = connectionOptions.shortcutItem else { return }
        DispatchQueue.main.async {
            HomeScreenQuickActionHandler.handle(shortcutItem)
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(HomeScreenQuickActionHandler.handle(shortcutItem))
    }
}

enum HomeScreenQuickActionHandler {
    @discardableResult
    static func handle(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
        guard shortcutItem.type == HomeScreenQuickAction.deletionFeedbackType else {
            return false
        }

        openDeletionFeedbackEmail()
        return true
    }

    private static func openDeletionFeedbackEmail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = AppConfiguration.supportEmailAddress

        guard let url = components.url else { return }
        UIApplication.shared.open(url)
    }
}
