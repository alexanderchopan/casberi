import SwiftUI
import UIKit

/// **THE TOAST DRAWS ABOVE EVERY SHEET.** `ShellChrome.flash` sets
/// `chrome.toast`, and the toast used to be drawn in `RootShell`'s own ZStack.
/// A SwiftUI `.sheet` is presented above that whole tree, so a flash raised
/// from inside any sheet or tray — a failure, "Address copied", an Undo —
/// drew UNDER it and nobody saw it (measured 2026-10-20 in the Move tray,
/// where every message vanished).
///
/// So the toast lives in its own clear window per scene, one level above the
/// app's window and below `PrivacyCover`'s (`.alert + 1`): above the root
/// view, every sheet and the composer, and still hidden by the app-switcher
/// cover. The window takes no touch of its own: `hitTest` answers only inside
/// the pill, and only while the pill carries an action (the drop-capture
/// Undo), the rule the in-shell toast kept with `allowsHitTesting`.
///
/// **Per scene**, for the reason `PrivacyCover`'s header gives: two iPad
/// windows each have their own `RootShell` and their own `ShellChrome`.
///
/// **The Mac keeps the toast in the shell** (`usesWindow` is false there):
/// a second UIWindow in a Catalyst scene is not measured here, and the Mac's
/// sheets are its own question. The pill is one view, `ToastPill`, drawn by
/// both, so the two cannot drift.
@MainActor
enum ToastWindow {
    /// The phone and the iPad draw the toast in its own window.
    static var usesWindow: Bool { !ProcessInfo.processInfo.isMacCatalystApp }

    private static var windows: [ObjectIdentifier: PassthroughWindow] = [:]

    /// Raise the scene's toast window once; later calls for the same scene
    /// do nothing, so `WindowSceneReader` may call it as often as it fires.
    static func install(on scene: UIWindowScene, chrome: ShellChrome) {
        guard usesWindow else { return }
        for (key, w) in windows where w.windowScene == nil { windows[key] = nil }
        let key = ObjectIdentifier(scene)
        guard windows[key] == nil else { return }
        let w = PassthroughWindow(windowScene: scene)
        let host = UIHostingController(rootView: ToastLayer(chrome: chrome) { [weak w] rect in
            w?.interactive = rect
        })
        host.view.backgroundColor = .clear
        w.backgroundColor = .clear
        // Above the app's window and its sheets, below the privacy cover.
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue - 1)
        w.rootViewController = host
        // Shown, never key: the app's window keeps the keyboard and focus.
        w.isHidden = false
        windows[key] = w
    }

    /// A window that is there only where the toast's action is.
    final class PassthroughWindow: UIWindow {
        /// The pill's frame in this window while it carries an action, else nil.
        var interactive: CGRect?

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let interactive, interactive.contains(point) else { return nil }
            return super.hitTest(point, with: event)
        }
    }
}

/// The toast as it stands over everything, crossfading when a flash replaces
/// it. **On the phone it lands at the foot beside the Move button, where the
/// slip prints (2026-12-07):** 140 above the edge put it over Home's category
/// labels and "Needs you". The iPad and the Mac keep it bottom-centred, 140
/// up, clear of their own bars. Drawn by `ToastWindow` on the phone
/// and the iPad, and by `RootShell` on the Mac.
struct ToastLayer: View {
    let chrome: ShellChrome
    /// Told the pill's frame while it carries an action, and nil otherwise,
    /// so the window above can take that touch and no other.
    var onInteractive: ((CGRect?) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: PhoneHome.isOn ? .bottomLeading : .bottom) {
            Color.clear
            #if DEBUG
            PrivateStepsPreview()
            #endif
            if let toast = chrome.toast {
                ToastPill(chrome: chrome, text: toast, detail: chrome.toastDetail, mark: chrome.toastMark,
                          tone: chrome.toastTone, action: chrome.toastAction)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in
                        onInteractive?(chrome.toastAction == nil ? nil : rect)
                    }
                    // On Home the + opens into it, leftward, and it runs
                    // from margin to margin (`FootBar`).
                    .frame(maxWidth: chrome.toastFromPlus ? .infinity : nil, alignment: .trailing)
                    .padding(.leading, PhoneHome.isOn ? DS.Space.s4 : 0)
                    .padding(.trailing, !PhoneHome.isOn ? 0 : chrome.toastFromPlus ? DS.Space.s4 : ToastPill.moveClearance)
                    .modifier(FootBarSeat(other: 140))
                    .transition(FootBarArrival(fromPlus: chrome.toastFromPlus, reduceMotion: reduceMotion))
                    // A plain outcome pill lets taps fall through to what is
                    // under it; only a toast carrying an action stays
                    // interactive (perf/hit-test pass 2026-07-13).
                    .allowsHitTesting(chrome.toastAction != nil)
            }
        }
        .onChange(of: chrome.toast == nil || chrome.toastAction == nil) { _, plain in
            if plain { onInteractive?(nil) }
        }
        // The window inherits nothing from the shell: the person's mode and
        // language, the same two the shell applies to its whole tree.
        .environment(chrome)
        .environment(\.locale, LanguageStore.shared.locale)
        .preferredColorScheme(
            ThemeStore.shared.isLight && ThemeStore.shared.backgroundPhoto == nil ? .light : .dark
        )
    }
}

/// Transient chrome: one surface for everything that arrives at the bottom
/// edge, its one action a word in the pick's ink (a verb is a word).
/// It was paper, the slip's small sibling with its torn end (owner,
/// 2026-12-06 and 12-07); it is glass again since 2026-12-21, see the body.
/// A failure's words take `DS.attentionInk`; red sat too near the action
/// beside it to tell apart.
struct ToastPill: View {
    let chrome: ShellChrome
    let text: String
    // Handed in, not read off `chrome`: as the bar closes the toast is
    // already gone there, and its words would blank before it did.
    var detail: String?
    var mark: String?
    var tone: ShellChrome.Tone = .neutral
    var action: ShellChrome.ToastAction?

    /// Clear of the foot's trailing corner on a page off Home.
    static let moveClearance: CGFloat = 96

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: DS.Space.s2) {
                // The first thing ever gets the mark. Once. The first-ever
                // kept ask (composer delight, 2026-07-21) shares the treatment —
                // both are "your first standing X with Casberi" moments.
                if text == "Your first thing" || text.hasPrefix("Your first standing question") {
                    CasberiAppIcon(size: DS.Face.badge)
                } else if let mark {
                    // A moment's toast wears the brand it's about —
                    // whose news this is, said before a word is read.
                    BridgeIcon(name: mark, size: DS.Face.badge, circular: true)
                }
                FootBarWords(word: text, detail: detail, ink: tone == .failure ? DS.attentionInk : DS.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let action {
                    // The one action is a word in the pick's ink, as the slip's
                    // Try again is; drawn on the paper, targeted 44.
                    Button {
                        action.run()
                        // Kept up for VoiceOver (`ShellChrome.flash`): taken, it goes.
                        if UIAccessibility.isVoiceOverRunning, chrome.toast == text { chrome.dismissToast() }
                    } label: {
                        Text(action.label)
                            .dsText(.label15)
                            .fontWeight(.semibold)
                            .foregroundStyle(DS.pickInk)
                            .padding(.leading, DS.Space.s2)
                            .dsTapTarget(Rectangle())
                    }
                    .buttonStyle(RowPress())
                }
            }
            .accessibilityElement(children: action == nil ? .combine : .contain)
            // A flash that replaces another crossfades here, in the one bar.
            .id([text, detail].compactMap { $0 }.joined(separator: "\n"))
            .transition(.opacity)
        }
        // **GLASS (owner, 2026-12-21: "Make it glass"), and the + opened
        // since 2026-12-23 (`FootBar`).** It was the slip's paper with a
        // torn end (2026-12-06, 12-07), which could not be told from Home's
        // bubbles under it.
        .modifier(FootBar())
        // VoiceOver's escape takes down a toast kept up for it (spec
        // 2026-12-10 item 34).
        .accessibilityAction(.escape) { chrome.dismissToast() }
    }
}
