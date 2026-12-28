import SwiftData
import SwiftUI

extension WalletbeatDirectoryScreen.Kind: DSSectionScope {}

/// Every wallet Walletbeat rates.
///
/// THE SORT IS THE WHOLE DESIGN PROBLEM, and it is solved by refusing the obvious thing.
/// A "best first" order needs a composite score across five dimensions; Walletbeat
/// publishes no such number and neither do we, so offering one would put our weighting
/// behind their name. The default is ALPHABETICAL, and the only re-order offered is
/// by how much has been REVIEWED — which is a fact about Walletbeat's coverage, not a
/// judgment of the wallet.
///
/// Measured 2026-08-20: sixteen of the 32 have fewer than a quarter of their attributes
/// judged and two have none at all, which is exactly why "Most reviewed" is a useful sort
/// and "best" would be a lie — most of this list is a list of unknowns, and the screen has
/// to say so rather than paint 32 confident strips.
struct WalletbeatDirectoryScreen: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
	@Environment(\.modelContext) private var modelContext
	@Environment(BridgeStore.self) private var store

	enum Kind: String, CaseIterable, Identifiable {
		case software, hardware
		var id: String { rawValue }
		var label: String {
			switch self {
			case .software: return String(localized: "Software")
			case .hardware: return String(localized: "Hardware")
			}
		}
	}

	enum Order: String, CaseIterable, Identifiable {
		case name, reviewed
		var id: String { rawValue }
		var label: String {
			switch self {
			case .name: return String(localized: "A–Z")
			case .reviewed: return String(localized: "Most reviewed")
			}
		}
	}

	@State private var kind: Kind = .software
	@State private var order: Order = .name
	@State private var watchedIDs: Set<String> = []
	/// Wallets with an incident Walletbeat still lists as open.
	///
	/// This screen is where somebody chooses which wallet to trust, and until now
	/// it drew coverage and a maturity stage — but not that one of these wallets
	/// has an unresolved breach, which is landed data one join away. The single
	/// most decision-relevant fact on the screen was the one it withheld.
	@State private var openIncidents: Set<String> = []
	/// Wallets whose app has really announced itself to this device over WalletConnect.
	/// The one fact on this screen that is about the PERSON rather than about
	/// the wallet, which is why it is drawn apart from the finding line below it.
	@State private var connected: Set<String> = []
	@State private var opened: String?

	var body: some View {
		List {
			// The page's name is a row (2026-12-24): it stood in a system
			// title bar, the last pages that did. A sheet's stack keeps its bar.
			if !inSheetStack {
			    Section { DSRoomTitleRow(title: String(localized: "Every wallet")).dsRoomTitleListRow() }
			}
			Section {
				VStack(alignment: .leading, spacing: DS.Space.s3) {
					// The app's own scope control, not UIKit's gray segmented one
					// — the switcher every room's rail already wears.
					DSSectionSwitcher(sections: Kind.allCases, active: kind, scrolls: false) { picked in
						withAnimation(DS.Motion.standard) { kind = picked }
					}

					DSRangeChips(ranges: Order.allCases, range: order, label: { $0.label }) { picked in
						withAnimation(DS.Motion.standard) { order = picked }
					}
				}
			}
			.listRowSeparator(.hidden)
			.listRowBackground(Color.clear)
			.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.inset,
			                          bottom: DS.Space.s1, trailing: DSRoomChassis.inset))

			ForEach(entries) { entry in
				row(entry)
					.listRowSeparator(.hidden)
					.listRowBackground(Color.clear)
					.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
					                          bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
			}

			Section {
				DSFootnote(prose: String(localized: "\(WalletbeatCopy.attribution). Unrated isn't a verdict.\n\nAs of \(WalletbeatDirectory.generated); followed wallets live."))
			}
			.listRowSeparator(.hidden)
			.listRowBackground(Color.clear)
			.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
			                          bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
		}
		.listStyle(.plain)
		.scrollContentBackground(.hidden)
		.dsAdaptiveContentWidth()
		.dsPageBackground()
		.dsSoftScrollEdges()
		.navigationTitle(Text(verbatim: String(localized: "Every wallet")))
		.toolbar(inSheetStack ? .automatic : .hidden, for: .navigationBar)
		.dsOneSheet(item: $opened, pushes: { _ in inSheetStack }) { walletID in
			WalletbeatCardScreen(walletID: walletID)
		}
		.onAppear(perform: load)
	}

	@ViewBuilder
	private func row(_ entry: WalletbeatEntry) -> some View {
		let counts = entry.overall
		let watching = watchedIDs.contains(entry.id)
		HStack(alignment: .center, spacing: DS.Space.s3) {
			WalletbeatMark(name: entry.name, walletID: entry.id)
			VStack(alignment: .leading, spacing: 2) {
				// The shape stands on the name's line, so the words under both
				// have the row's width and don't wrap to four lines.
				HStack(alignment: .center, spacing: DS.Space.s3) {
					Text(entry.name)
						.dsText(.body20)
						.foregroundStyle(DS.textPrimary)
						.lineLimit(2)
						.fixedSize(horizontal: false, vertical: true)
						.frame(maxWidth: .infinity, alignment: .leading)
						.layoutPriority(1)
					WalletbeatShape(counts: counts)
				}
				// ITS OWN LINE, deliberately. It could be squeezed into the fact line
				// below, but that line's order is ruled — an unresolved incident
				// leads it because it outranks coverage — and this is not a finding at
				// all: it says which of the thirty-two rows are about software this
				// person actually runs. Different question, different line, and the
				// ruling below is left exactly as it was.
				if connected.contains(entry.id) {
					Text(WalletbeatCopy.connectedMarker)
						.dsText(.label15)
						.foregroundStyle(DS.pickInk)
				}
				// FIRST, and in words. It outranks coverage because coverage
				// describes how much Walletbeat has looked, and this describes
				// what they found and have not seen fixed.
				if openIncidents.contains(entry.id) {
					Text(String(localized: "Unresolved incident"))
						.dsText(.label15)
						.foregroundStyle(DS.attentionInk)
				}
				// Coverage, then Walletbeat's own maturity stage where they publish
				// one, as ONE line that wraps between words (side by side, the
				// two squeezed until words broke mid-letter). Hardware wallets have
				// no stage in their schema, so it is absent rather than a dash.
				Text(verbatim: [WalletbeatCopy.coverage(counts), WalletbeatCopy.stage(entry.stage)]
					.compactMap { $0 }.joined(separator: " · "))
					.dsText(.label15)
					.foregroundStyle(DS.textTertiary)
					.fixedSize(horizontal: false, vertical: true)
			}
			// The words take the row's slack themselves: a spacer beside them
			// cost a long name the width that keeps it whole on a small phone.
			.frame(maxWidth: .infinity, alignment: .leading)
			.layoutPriority(1)
			// Watch is the verb on every row; a wallet already watched says so instead of
			// offering a control that would do nothing.
			if watching {
				Text(String(localized: "Following"))
					.dsText(.label15)
					.foregroundStyle(DS.textTertiary)
					// Wider than "Follow": held to its column it broke mid-word.
					.fixedSize()
					.frame(minWidth: 58, alignment: .trailing)
			} else {
				Button(action: { watch(entry) }) {
					Text(String(localized: "Follow"))
						.dsText(.label15)
						.foregroundStyle(DS.pickInk)
						// A full target: the row round it opens the card.
						.frame(width: 58, height: DS.Hit.min, alignment: .trailing)
						.contentShape(Rectangle())
				}
				.buttonStyle(RowPress())
			}
		}
		.padding(.vertical, DS.Space.s2)
		.contentShape(Rectangle())
		.onTapGesture { DSHaptic.tap(); opened = entry.id }
		.dsTapCard()
	}

	private var entries: [WalletbeatEntry] {
		let filtered = WalletbeatDirectory.wallets.filter { $0.hardware == (kind == .hardware) }
		switch order {
		case .name:
			return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
		case .reviewed:
			// By the SHARE judged, not the raw count: hardware wallets have 25 attributes
			// and software 29, so a raw count would rank a hardware wallet below a
			// software one that has been examined less thoroughly. Ties fall through to
			// the name, so the order is total and never reshuffles between opens.
			return filtered.sorted { a, b in
				let ax = share(a), bx = share(b)
				if ax != bx { return ax > bx }
				return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
			}
		}
	}

	private func share(_ entry: WalletbeatEntry) -> Double {
		let counts = entry.overall
		guard counts.applicable > 0 else { return 0 }
		return Double(counts.judged) / Double(counts.applicable)
	}

	private func load() {
		watchedIDs = Set(WalletbeatWatch.watchedIDs(context: modelContext))
		// From the BOOK, not from the rows' `authorHandle`: the row keeps only
		// `wallets.first` and an incident can name several, so a join on the row
		// would leave the second and third wallets unmarked. The book is also
		// where the STATUS lives, and a resolved incident must not mark anything
		// — a permanent warning on a wallet whose bug was fixed years ago is the
		// fake status pointing the other way.
		//
		// Landed incidents only, so this marks what the person's own corpus can
		// show. Someone who has never synced sees no markers rather than a claim
		// we cannot back — the same honesty the head's "Reading Walletbeat…"
		// keeps.
		openIncidents = Set(
			WalletbeatIncidentBook.all().values
				.filter { $0.status.isOpen }
				.flatMap(\.wallets))
		// Resolved on every load rather than stored resolved, so a wallet Walletbeat has
		// added since the sighting starts being marked with no migration — see
		// `WalletConnectApps`, which keeps the app's raw name for exactly this reason.
		connected = WalletbeatWatch.connectedIDs()
	}

	private func watch(_ entry: WalletbeatEntry) {
		DSHaptic.tap()
		guard WalletbeatWatch.add(entry, context: modelContext) != nil else { return }
		load()
		WalletbeatWatch.registerBridge(store: store, context: modelContext)
		Task { _ = await WalletbeatIngest.refresh(context: modelContext) }
	}
}
