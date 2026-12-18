import UIKit

/// **THE ICON'S LONG PRESS (owner, 2026-12-18): Move, Risks, Transactions and
/// Hide balances**, retiring 2026-10-01's "no quick actions". Risks carries
/// how many are new, as Home's widget says it; the fourth reads Show balances
/// while they are hidden. Require Face ID stands under them, iOS's own.
///
/// **REGISTERED here, DELIVERED to the scene delegate (prd §377,
/// docs/gotchas.md).** A SwiftUI app is scene-based, so a tap on a running
/// app arrives at `windowScene(_:performActionFor:)` and a cold launch's in
/// `UIScene.ConnectionOptions.shortcutItem`; `CasberiSceneDelegate` takes
/// both. The list is rewritten as the app leaves the foreground, so it
/// says what was true then.
@MainActor
enum QuickActions {
    enum Kind: String, CaseIterable { case move, risks, transactions, privacy }

    private static let prefix = "com.casberi.app.quick."
    static let received = Notification.Name("QuickAction.received")

    /// A door the shell has not opened yet: a cold launch's waits for it.
    static var pending: Kind?

    /// Risks' unseen count, as Home last drew it; zero says nothing.
    static var risksNew = 0

    static func publish() {
        #if !targetEnvironment(macCatalyst)
        let hidden = BalancePrivacy.shared.hidden
        UIApplication.shared.shortcutItems = [
            item(.move, String(localized: "Move"), nil, "dollarsign"),
            item(.risks, String(localized: "Risks"),
                 risksNew > 0 ? String(localized: "\(risksNew) new") : nil, "exclamationmark.shield"),
            item(.transactions, String(localized: "Transactions"), nil, "list.bullet"),
            item(.privacy, hidden ? String(localized: "Show balances") : String(localized: "Hide balances"),
                 nil, hidden ? "eye" : "eye.slash"),
        ]
        #endif
    }

    /// Takes a quick action; false for one that is not Casberi's.
    @discardableResult
    static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard item.type.hasPrefix(prefix),
              let kind = Kind(rawValue: String(item.type.dropFirst(prefix.count))) else { return false }
        NSLog("[Casberi] quickAction: %@", kind.rawValue)
        if kind == .privacy {
            // Before the first frame on a cold launch: the balance never shows.
            BalancePrivacy.shared.hidden.toggle()
            publish()
            return true
        }
        pending = kind
        NotificationCenter.default.post(name: received, object: nil)
        return true
    }

    private static func item(_ kind: Kind, _ title: String, _ subtitle: String?,
                             _ symbol: String) -> UIApplicationShortcutItem {
        UIApplicationShortcutItem(type: prefix + kind.rawValue, localizedTitle: title,
                                  localizedSubtitle: subtitle,
                                  icon: UIApplicationShortcutIcon(systemImageName: symbol))
    }
}

/// The scene's delegate, for the one thing SwiftUI does not hand on: quick
/// actions (`QuickActions`). SwiftUI keeps the window.
final class CasberiSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let item = connectionOptions.shortcutItem else { return }
        MainActor.assumeIsolated { _ = QuickActions.handle(item) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(MainActor.assumeIsolated { QuickActions.handle(shortcutItem) })
    }

    func sceneWillResignActive(_ scene: UIScene) {
        MainActor.assumeIsolated { QuickActions.publish() }
    }
}
