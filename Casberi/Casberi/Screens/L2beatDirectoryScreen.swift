import SwiftData
import SwiftUI

extension L2beatDirectoryScreen.Layer: DSSectionScope {}

/// Every chain L2BEAT covers.
///
/// THE SORT IS THE WHOLE DESIGN PROBLEM, and the Walletbeat card solved it by refusing every
/// order but the alphabet and coverage — because Walletbeat publishes no composite and
/// offering one would put our weighting behind their name. HERE THE ANSWER IS DIFFERENT, and
/// the difference is the point: L2BEAT publishes its own ladder, so "by stage" is THEIR order
/// presented, not ours computed. Nothing on this screen adds five sentiments together.
///
/// The third order, "most flagged", is a count of L2BEAT's own calls — the same category of
/// fact as Walletbeat's "most reviewed", and equally not a verdict: a chain with four flags is one
/// L2BEAT has more to say about, not one that is four times worse.
///
/// Measured 2026-08-21: 76 of 105 are Stage 0 and 19 are not on the ladder at all, which is
/// exactly why the default is alphabetical — a stage sort over a list that is three-quarters
/// one value mostly reshuffles ties. AND IT IS ALSO WHY THAT SORT GROUPS rather than merely
/// sorting: this screen's own header said the reshuffle was near-meaningless and then offered
/// it as a plain list anyway, so choosing it changed the order of 105 rows and told the reader
/// nothing. Banded, it says how many are on each rung and WHAT THE RUNG MEANS — a sentence
/// that until now could only be reached by opening a card, one chain at a time.
///
/// SEARCH LEADS THE PAGE (the ruling, "make sure the search bar is at the top"). The
/// connect screen has had an instant offline search since this seat shipped while the
/// comparison table — the surface actually built for finding one chain among 105 — made you
/// scroll for it.
struct L2beatDirectoryScreen: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
	@Environment(\.modelContext) private var modelContext
	@Environment(BridgeStore.self) private var store

	enum Layer: String, CaseIterable, Identifiable {
		case layer2, layer3
		var id: String { rawValue }
		var label: String {
			switch self {
			case .layer2: return String(localized: "Layer 2")
			case .layer3: return String(localized: "Layer 3")
			}
		}
	}

	enum Order: String, CaseIterable, Identifiable {
		case name, stage, flagged
		var id: String { rawValue }
		var label: String {
			switch self {
			case .name: return String(localized: "A–Z")
			case .stage: return String(localized: "By stage")
			case .flagged: return String(localized: "Most flagged")
			}
		}
	}

	/// One run of rows under one heading.
	///
	/// DERIVED FROM `entries`, never sorted again: the bands are the consecutive runs of an
	/// already-ordered list, so a heading can never disagree with the order it heads.
	private struct Band: Identifiable {
		let id: String
		/// Nil for the ungrouped list and for search results — a band with no heading.
		let head: Head?
		let projects: [L2beatProject]

		struct Head {
			/// Nil covers BOTH "ETHBEAT says Not applicable" and a rung word this build does
			/// not know: neither is a place on the ladder, both sort last already, and
			/// splitting them would put a heading over a band of one unrecognised string.
			let stage: L2beatStage?
			let count: Int
		}
	}

	@State private var layer: Layer = .layer2
	@State private var order: Order = .name
	@State private var query = ""
	@State private var watchedIDs: Set<String> = []
	/// The DAY of the newest incident L2BEAT has recorded on each chain.
	///
	/// This screen is where somebody chooses which chain to trust, and the risk strip says
	/// what L2BEAT thinks of the design while this says what has actually gone wrong. Landed
	/// rows only, so it marks what the person's own corpus can show — someone who has never
	/// synced sees no markers rather than a claim we cannot back.
	///
	/// A DATE and not a flag, which is the fix: the row used to mark any incident ever
	/// recorded with one word in the attention colour, so a 2021 exploit and last month's halt
	/// were the same red on the screen where the difference decides everything. See
	/// `L2beatIncidentAge`, which draws the line using the ROOM HEAD'S OWN window.
	@State private var incidentLatest: [String: Date] = [:]
	@State private var opened: String?
	@FocusState private var searchFocused: Bool

	var body: some View {
		// Computed ONCE per render and handed down: `bands` walks the whole directory and
		// sorts it, and both the list and the empty-state test need the answer.
		let bands = self.bands
		return List {
			// The page's name is a row (2026-12-24): it stood in a system
			// title bar, the last pages that did. A sheet's stack keeps its bar.
			if !inSheetStack {
			    Section { DSRoomTitleRow(title: String(localized: "Every chain")).dsRoomTitleListRow() }
			}
			Section {
				VStack(alignment: .leading, spacing: DS.Space.s3) {
					searchField

					// The app's own scope control, not UIKit's gray segmented one
					// — the switcher every room's rail already wears.
					DSSectionSwitcher(sections: Layer.allCases, active: layer, scrolls: false) { picked in
						withAnimation(DS.Motion.standard) { layer = picked }
					}

					// Hidden while searching, the catalog's shape: an ordering is a statement about
					// a whole list, and three matches have no order worth choosing. Results
					// rank prefix-first instead, which is the only order a search wants.
					if !searching {
						DSRangeChips(ranges: Order.allCases, range: order, label: { $0.label }) { picked in
							withAnimation(DS.Motion.standard) { order = picked }
						}
					}
				}
			}
			.listRowSeparator(.hidden)
			.listRowBackground(Color.clear)
			.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.inset,
			                          bottom: DS.Space.s1, trailing: DSRoomChassis.inset))

			ForEach(bands) { band in
				if let head = band.head {
					bandHead(head)
						.listRowSeparator(.hidden)
						.listRowBackground(Color.clear)
						.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
						                          bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
				}
				ForEach(band.projects) { project in
					row(project)
						.listRowSeparator(.hidden)
						.listRowBackground(Color.clear)
						.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
						                          bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
				}
			}

			if searching, bands.allSatisfy({ $0.projects.isEmpty }) {
				emptySearchNote
					.listRowSeparator(.hidden)
					.listRowBackground(Color.clear)
					.listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
					                          bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
			}

			Section {
				DSFootnote(prose: String(localized: "\(L2beatCopy.attribution). No flag isn't a clean bill.\n\nAs of \(L2beatDirectory.generated); live once connected."))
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
		.navigationTitle(Text(verbatim: String(localized: "Every chain")))
		.toolbar(inSheetStack ? .automatic : .hidden, for: .navigationBar)
		.dsOneSheet(item: $opened, pushes: { _ in inSheetStack }) { chainID in
			L2beatCardScreen(chainID: chainID)
		}
		.onAppear(perform: load)
	}

	// MARK: - Search

	private var searchField: some View {
		DSSlabField(placeholder: String(localized: "Search chains"),
					text: $query, actionLabel: "",
					focus: $searchFocused,
					glyph: "magnifyingglass", clearable: true,
					size: .slab, submitLabel: .search, action: {})
	}

	private var trimmedQuery: String {
		query.trimmingCharacters(in: .whitespaces).lowercased()
	}

	private var searching: Bool { !trimmedQuery.isEmpty }

	/// A miss inside the chosen layer is not the same answer as a miss in the registry, and
	/// on a two-tab screen the difference is one tap away — so the note names it rather than
	/// leaving somebody to conclude L2BEAT doesn't cover their chain.
	@ViewBuilder
	private var emptySearchNote: some View {
		let other: Layer = layer == .layer3 ? .layer2 : .layer3
		let elsewhere = matches(in: other).count
		DSEmptyState(
			headline: Text(elsewhere > 0
				? String(localized: "Nothing under \(layer.label).")
				: String(localized: "ETHBEAT doesn't cover that one.")),
			words: Text(elsewhere == 0
				? String(localized: "They assess \(L2beatDirectory.projects.count) chains so far.")
				: elsewhere == 1
					? String(localized: "One match under \(other.label).")
					: String(localized: "\(elsewhere) matches under \(other.label).")),
			// The other tab's matches are the way out, so they stay on screen.
			note: elsewhere == 0 ? nil : Text(elsewhere == 1
				? String(localized: "One match under \(other.label).")
				: String(localized: "\(elsewhere) matches under \(other.label).")))
		.padding(.vertical, DS.Space.s3)
	}

	// MARK: - Rows

	@ViewBuilder
	private func bandHead(_ head: Band.Head) -> some View {
		VStack(alignment: .leading, spacing: DS.Space.s1) {
			HStack(spacing: DS.Space.s2) {
				L2beatStageChip(stage: head.stage)
				Text(head.count == 1
					? String(localized: "1 chain")
					: String(localized: "\(head.count) chains"))
					.dsText(.label15)
					.foregroundStyle(DS.textTertiary)
				Spacer(minLength: 0)
			}
			// THE RUNG'S MEANING, not its number. "Stage 0" is jargon from a methodology most
			// readers have not read, and until this heading existed the sentence explaining it
			// lived only inside a card — one chain at a time, on a screen whose whole job is
			// comparing them.
			Text(head.stage?.meaning
				?? String(localized: "ETHBEAT doesn't place these chains on its stage ladder."))
				.dsText(.subhead15)
				.foregroundStyle(DS.textSecondary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.padding(.top, DS.Space.s3)
		.padding(.bottom, DS.Space.s1)
	}

	@ViewBuilder
	private func row(_ project: L2beatProject) -> some View {
		let watching = watchedIDs.contains(project.id)
		let incident = incidentLatest[project.id].map {
			L2beatIncidentAge.mark(latest: $0, withinDays: L2beatRoomSource.recencyDays)
		}
		HStack(alignment: .center, spacing: DS.Space.s3) {
			L2beatMark(name: project.name, chainID: project.id)
			VStack(alignment: .leading, spacing: 2) {
				// The strip stands on the name's line, so the words under both
				// have the row's width.
				HStack(alignment: .center, spacing: DS.Space.s3) {
					Text(project.name)
						.dsText(.body20)
						.foregroundStyle(DS.textPrimary)
						.lineLimit(2)
						.fixedSize(horizontal: false, vertical: true)
						.frame(maxWidth: .infinity, alignment: .leading)
						.layoutPriority(1)
					L2beatStrip(risks: project.orderedRisks)
						.frame(width: 62)
				}
				// Side by side, but a fact that does not fit drops to the next line
				// whole: squeezed in one row they read "Not stag… State vali…".
				FlowLayout(spacing: DS.Space.s2, lineSpacing: 2, fitsWide: true) {
					// FIRST, and in words. It outranks the strip because the strip describes
					// what L2BEAT thinks of the design and this describes what has happened —
					// and it carries its YEAR once it is outside the room head's own recency
					// window, because an event with no date is half an event.
					if let incident {
						Text(incident.text)
							.dsText(.label15)
							.foregroundStyle(incident.recent ? DS.attentionInk : DS.textTertiary)
					}
					if project.underReview {
						Text(String(localized: "Under review"))
							.dsText(.label15)
							.foregroundStyle(DS.attentionInk)
					}
					L2beatStageChip(stage: project.stage, compact: true)
					// WHICH question L2BEAT leads with — never the tally this line used to
					// carry, which said in words exactly what the strip says in colour two
					// inches away. Skipped under review, where the chip beside it already says
					// the same word and L2BEAT is telling you not to lean on the readings.
					if !project.underReview {
						Text(project.lead.shortLabel)
							.dsText(.label15)
							.foregroundStyle(DS.textTertiary)
					}
				}
			}
			// The words take the row's slack themselves: a spacer beside them
			// cost a long name the width that keeps it whole on a small phone.
			.frame(maxWidth: .infinity, alignment: .leading)
			.layoutPriority(1)
			// Watch is the verb on every row; a chain already watched says so instead of
			// offering a control that would do nothing.
			if watching {
				Text(String(localized: "Following"))
					.dsText(.label15)
					.foregroundStyle(DS.textTertiary)
					// Wider than "Follow": held to its column it broke mid-word.
					.fixedSize()
					.frame(minWidth: 58, alignment: .trailing)
			} else {
				Button(action: { watch(project) }) {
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
		.onTapGesture { DSHaptic.tap(); opened = project.id }
		.dsTapCard()
	}

	// MARK: - What is shown

	/// The rows, banded.
	///
	/// Search and the two ungrouped orders are one headless band; "by stage" is the same
	/// ordered list cut into its consecutive runs. Cut from `entries` rather than regrouped
	/// from scratch, so a band's heading can never disagree with the order it sits in.
	private var bands: [Band] {
		let rows = entries
		guard !searching, order == .stage else {
			return [Band(id: "all", head: nil, projects: rows)]
		}
		var out: [Band] = []
		var run: [L2beatProject] = []
		// Doubly optional on purpose: the outer nil means "no run started yet", the inner one
		// means "this run is the chains L2BEAT does not place on the ladder". Collapsing them
		// would start the first band by comparing against a rung nobody has.
		var rung: Int?? = nil
		for project in rows {
			let here = project.stage?.rung
			if let rung, rung != here {
				out.append(band(run))
				run = []
			}
			rung = .some(here)
			run.append(project)
		}
		if !run.isEmpty { out.append(band(run)) }
		return out
	}

	private func band(_ run: [L2beatProject]) -> Band {
		// The band's own stage word comes from its FIRST member, so a run of unrecognised
		// stage strings is headed "Not staged" rather than by whichever string it holds.
		let stage = run.first?.stage?.rung != nil ? run.first?.stage : nil
		return Band(
			id: stage?.rawValue ?? "unstaged",
			head: Band.Head(stage: stage, count: run.count),
			projects: run)
	}

	private var entries: [L2beatProject] {
		let filtered = visible(layer)
		if searching { return rank(filtered) }
		switch order {
		case .name:
			return filtered.sorted { byName($0, $1) }
		case .stage:
			// Highest rung first, and a chain L2BEAT does not place on the ladder sorts LAST
			// rather than as a zero — "not staged" is not a worse Stage 0, and putting it
			// beneath the bottom rung would state a ranking L2BEAT declined to make. Ties
			// fall through to the name, so the order is total and never reshuffles.
			return filtered.sorted { a, b in
				let ar = a.stage?.rung, br = b.stage?.rung
				if ar != br {
					guard let ar else { return false }
					guard let br else { return true }
					return ar > br
				}
				return byName(a, b)
			}
		case .flagged:
			return filtered.sorted { a, b in
				if a.flagged != b.flagged { return a.flagged > b.flagged }
				return byName(a, b)
			}
		}
	}

	private func visible(_ layer: Layer) -> [L2beatProject] {
		L2beatState.directory().filter {
			!$0.archived && $0.layer == (layer == .layer3 ? .layer3 : .layer2)
		}
	}

	private func matches(in layer: Layer) -> [L2beatProject] {
		guard searching else { return [] }
		return rank(visible(layer))
	}

	/// Prefix first, then containment, alphabetical inside each band — the connect screen's
	/// own ranking, spelled the same way so typing "ba" offers Base before Abstract on both
	/// screens and neither reshuffles between keystrokes over one match set.
	private func rank(_ list: [L2beatProject]) -> [L2beatProject] {
		let needle = trimmedQuery
		guard !needle.isEmpty else { return list }
		return list
			.filter {
				$0.name.lowercased().contains(needle) || $0.id.contains(needle)
					|| $0.slug.contains(needle)
			}
			.sorted { a, b in
				let ap = a.name.lowercased().hasPrefix(needle)
				let bp = b.name.lowercased().hasPrefix(needle)
				if ap != bp { return ap }
				return byName(a, b)
			}
	}

	private func byName(_ a: L2beatProject, _ b: L2beatProject) -> Bool {
		a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
	}

	// MARK: - Data

	private func load() {
		watchedIDs = Set(L2beatWatch.watchedIDs(context: modelContext))
		// Newest incident per chain, by L2BEAT's own day string — lexical comparison is a real
		// date comparison for `YYYY-MM-DD` and needs no parse to find the max.
		var newest: [String: String] = [:]
		for facts in L2beatMilestoneBook.all().values where facts.kind.isIncident {
			if let seen = newest[facts.projectID], seen >= facts.day { continue }
			newest[facts.projectID] = facts.day
		}
		incidentLatest = newest.compactMapValues { L2beatNewsParse.date(fromISO: $0) }
	}

	private func watch(_ project: L2beatProject) {
		DSHaptic.tap()
		guard L2beatWatch.add(project, context: modelContext) != nil else { return }
		load()
		L2beatWatch.registerBridge(store: store, context: modelContext)
		Task { _ = await L2beatIngest.refresh(context: modelContext) }
	}
}
