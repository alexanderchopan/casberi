import SwiftUI
import SwiftData
import Contacts

/// **CONTACTS IS AN APP'S PAGE (user, 2026-10-30: "this whole section … just
/// makes the app feel harder to use"; "I guess that's in the contacts app";
/// "we should move contacts to social").** Library's counts box is deleted,
/// and the one list it held that lived nowhere else, everyone Casberi knows,
/// is the Contacts app's page: a tap on Contacts in Social's folder pushes it
/// beside Library, as the Notes folder pushes Notes.
///
/// Import the address book leads it until it is yours. Then the faces, New
/// first, then everyone A–Z, and the field at the foot, across from the way
/// out: one page, the same in Settings and in Add (owner, 2026-12-21).
struct ContactsPage: View {
    @Environment(HomeRoute.self) private var route
    @Environment(BridgeStore.self) private var bridges
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context

    /// What a door named: a person, whose page opens over the list, or a
    /// word that stays in the search where it names nobody.
    var query: String = ""
    /// The door's word, until the list has opened the person or shown it
    /// names nobody. Taken once, so coming back does not type it again.
    @State private var named: String?
    @State private var landed = false

    @State private var typed = ""
    @State private var sheet: ContactsSheet?
    @State private var revision = 0
    @FocusState private var searchFocused: Bool
    /// Just kept, told to the thread once its tray is down.
    @State private var kept: (name: String, reach: String)?

    /// Standing in the Add thread, under what was said (`HomeAddChat`): the
    /// same page, its field beside the ✕.
    private var head: AnyView?
    /// The person kept there and what reaches them: the thread ends on them.
    private var added: ((String, String) -> Void)?
    init(query: String = "") {
        self.query = query
        // Held from the start: the list loads once, as it appears, and a
        // name handed to it afterwards came too late to open anyone.
        _named = State(initialValue: query.isEmpty ? nil : query)
    }
    func inThread(_ head: AnyView, added: @escaping (String, String) -> Void) -> Self {
        var copy = self
        copy.head = head
        copy.added = added
        return copy
    }

    private var connected: Bool {
        bridges.bridges.contains { $0.name == "Contacts" && $0.status != .paused }
    }

    @ViewBuilder private var importRow: some View {
        if !connected {
            DSPushRow(title: Text("Import your address book"), opens: false, action: importContacts) {
                BridgeIcon(name: "Contacts", size: DS.Face.row)
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
            }
        }
    }

    /// The page itself, the same in both places.
    private var everyone: some View {
        VStack(alignment: .leading, spacing: DSRoomChassis.leadGap) {
            importRow
            AddressesSection(query: typed,
                             openPlan: { id in sheet = .plan(id) },
                             onNew: { sheet = .newContact },
                             opens: named,
                             // Nobody of that name: the word is a search.
                             onNamed: { opened in
                                 named = nil
                                 if !opened { typed = query }
                             })
                .id(revision)
        }
    }

    private var field: some View {
        DSTraySearchField(placeholder: String(localized: "Search"), text: $typed, focus: $searchFocused,
                          submitLabel: .done) { EmptyView() }
    }

    /// Pushed on the phone's own pages, where the way back stands at the foot.
    static func ownsFoot(_ route: HomeRoute) -> Bool { route.sheet == nil && SettingsHome.bandSearches }

    /// The way back's own seat, which the field stands beside; over the
    /// keyboard, which covers it, the field takes the whole width.
    private var backSeat: DSFindSeat? {
        guard Self.ownsFoot(route), !chrome.keyboardUp else { return nil }
        return DSFindSeat(leading: DSDock.clusterInset, side: DSDock.agentSize(minimized: false),
                          lift: DSDock.agentBottomInset(minimized: false), move: true)
    }

    var body: some View {
        Group {
            if let head { thread(head) } else { page }
        }
        .onAppear {
            guard !landed else { return }
            landed = true
            // The word waits for the list to say whether it names one
            // person, so the list is never drawn cut to one row and then
            // whole again under their page.
            if named == nil, typed.isEmpty { typed = query }
        }
        // One sheet at a time: inside a sheet these push.
        .modifier(DSOneSheet(route: $sheet, pushes: { _ in head == nil && route.sheet != nil },
                             raised: { content($0) },
                             pushed: { content($0).environment(\.dsInPane, true) }))
    }

    private func thread(_ head: AnyView) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head
                // The find lists' one column (`DSTrayFew.inset`).
                everyone
                    .padding(.horizontal, DS.Space.s4 + DSTrayFew.inset)
                    .padding(.top, DS.Space.s2)
            }
            .padding(.bottom, DS.Space.trayFoot)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField { field }
    }

    private var page: some View {
        DSTray(title: String(localized: "Contacts"), height: 600) {
            // Pushed as a page, the rows stand in the title's column, as a
            // Wallet page's do (cohesion pass, 2026-12-22).
            everyone
                .padding(.horizontal, Self.ownsFoot(route) ? DSRoomChassis.titleIndent : 0)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField { field.environment(\.dsFindSeat, backSeat) }
        .environment(\.dsInPane, true)
        // The title names where back goes only when it knows (2026-12-24):
        // it said "Settings", a page that is gone. One step from Home it
        // says Home; deeper, the foot's back door speaks alone.
        .environment(\.dsTitleBack, Self.ownsFoot(route) && route.path.count == 1
                     ? DSTitleBack(word: PlaceTab.wallet.label, action: { route.goBack() }) : nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// With the environment a Catalyst sheet does not inherit.
    private func content(_ raised: ContactsSheet) -> some View {
        Group {
            switch raised {
            // The close redraws the list with the person in it.
            case .newContact:
                NewContactSheet(flashes: added == nil) { name, reach in
                    revision += 1
                    kept = (name, reach)
                }
                .onDisappear {
                    guard let person = kept else { return }
                    kept = nil
                    added?(person.name, person.reach)
                }
            // A biller's plan opens the Wallet's sheet for it.
            case .plan(let id): SubscriptionSheet(id: id).dsRaisedStack()
            }
        }
        .environment(chrome)
        .environment(bridges)
        .environment(route)
        .environment(\.modelContext, context)
    }

    /// The system's ask, here: Contacts has no page of its own to open.
    private func importContacts() {
        guard let offer = BridgeCatalog.offers.first(where: { $0.name == "Contacts" }) else { return }
        // iOS asks once. After a refusal the ask never returns, so the door
        // is Settings, named at the moment it matters.
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .denied, .restricted:
            chrome.flash(String(localized: "Contacts is off"), detail: String(localized: "Turn it on in Settings"), tone: .failure)
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
            return
        default:
            break
        }
        BridgeConnect.connect(offer, store: bridges, context: context) { ok in
            if ok {
                chrome.flash(String(localized: "Connected"), detail: BridgeConnect.landingMessage(offer), tone: .success)
                revision += 1
            } else {
                chrome.flash("Couldn't connect \(offer.name).", tone: .failure)
            }
        }
    }
}

enum ContactsSheet: Identifiable, Hashable {
    case newContact
    case plan(String)

    var id: String {
        switch self {
        case .newContact: "new"
        case .plan(let id): "plan:\(id)"
        }
    }
}
