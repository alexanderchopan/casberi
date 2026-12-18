import SwiftUI

// The three Walletbeat sheet heads (prd §419 amendment).
//
// Every view here is FLAT BY LAW — plain stacks, no generic `Widget`/`Row` mount (the
// first-frame render-depth lesson, paid three times).
//
// Each takes VALUES where it can. `WalletbeatIncidentHead` takes a `Thing` because the
// title and summary the row already carries are its content, and it guards its own body:
// SwiftUI re-evaluates a leaf on the model's own observation, with no involvement from the
// parent that built it (corollary 5).

/// A security incident — Walletbeat's prose, the facts they record, and their citations.
struct WalletbeatIncidentHead: View {
    /// Inside a sheet's stack the next step pushes (prd §1238).
    @Environment(\.dsInSheetStack) private var inSheetStack
	let thing: Thing
	/// In the room's frame (prd §1191): the box says the headline and the
	/// status, so the head keeps the summary, the facts and the sources.
	var inFrame = false

	@Environment(\.openURL) private var openURL
	/// The wallet whose report card is open over this sheet (prd §430).
	@State private var openedWallet: String?

	var body: some View {
		if thing.isLive { liveBody }
	}

	@ViewBuilder private var liveBody: some View {
		let facts = WalletbeatIncidentBook.facts(ref: thing.sourceRef)
		VStack(alignment: .leading, spacing: DS.Space.s4) {
			// THE CONTAINER'S OWN TITLE RULE (prd §560) — see
			// `L2beatSheetViews.liveBody`; the two registry heads shared the
			// stray `heading40` and are swept together.
			if !inFrame {
			Text(thing.title)
				.dsText(thing.title.count > 100 ? .heading24 : .heading40)
				.foregroundStyle(DS.textPrimary)
				.fixedSize(horizontal: false, vertical: true)
				.textSelection(.enabled)

			statusLine(facts)
			}

			if let summary = thing.summary, !summary.isEmpty {
				Text(summary)
					.dsText(.reading20)
					.foregroundStyle(DS.textSecondary)
					.fixedSize(horizontal: false, vertical: true)
					.textSelection(.enabled)
			}

			if let facts { factCard(facts) }
			if let facts, !facts.sources.isEmpty { sources(facts.sources) }

			stamp(facts)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		// ONE presentation on this view, and it lives here rather than on a row: the
		// head is itself inside a presented sheet, which is the one place this app
		// allows a nested `.sheet` (`ReplyingToLine`'s ruling). It hangs off `liveBody`
		// so a row deleted underneath takes the card down with it.
		.dsOneSheet(item: $openedWallet, pushes: { _ in inSheetStack }) { walletID in
			WalletbeatCardScreen(walletID: walletID)
		}
	}

	/// Kind, status, and Walletbeat's severity — attributed, never stated as ours.
	@ViewBuilder
	private func statusLine(_ facts: WalletbeatIncidentFacts?) -> some View {
		let open = thing.tags.contains(WalletbeatNewsParse.openTag)
		HStack(spacing: DS.Space.s2) {
			if let facts {
				// THE SHARED STAMP (prd §560, 2026-09-01) — see
				// `L2beatSheetViews.kindLine` for the full reasoning; these two
				// heads carried the same hand-rolled capsule and are swept
				// together. The KIND is `quiet` (a classification, not news);
				// the STATUS takes the two weights it already meant — `urgent`
				// while it is open, `good` once Walletbeat records it closed,
				// which is `DSStamp`'s own `confirm`/`attention` pair reached
				// by naming the meaning instead of picking the colour.
				DSStamp(word: facts.type.label, weight: .quiet)
				DSStamp(word: facts.status.label, weight: open ? .urgent : .good)
				if let severity = facts.severity {
					// "Walletbeat rates it …", never a bare severity word: the judgment is
					// theirs and every surface in this feature says so.
					Text(String(localized: "Walletbeat rates it \(severity.label)"))
						.dsText(.label15)
						.foregroundStyle(DS.textTertiary)
				}
			}
			Spacer(minLength: 0)
		}
	}

	/// What their record states, and nothing it doesn't.
	@ViewBuilder
	private func factCard(_ facts: WalletbeatIncidentFacts) -> some View {
		DSSpecTable {
			if !facts.wallets.isEmpty {
				affectedRows(facts.wallets)
			}
			if let funds = facts.fundsImpacted {
				// The two readings are genuinely different and both are worth saying: a
				// flaw that could reach funds is not the same as one that did.
				DSSpecRow(label: Text(String(localized: "Funds at risk")),
						  value: Text(funds ? String(localized: "Yes, by Walletbeat's reading")
											: String(localized: "No, by Walletbeat's reading")),
						  tint: funds ? DS.attentionInk : DS.textPrimary,
						  weight: .semibold, lineLimit: nil)
			}
			if let updated = facts.updatedAt, updated > facts.publishedAt {
				DSSpecRow(label: Text(String(localized: "Last revised")),
						  value: Text(Self.day.string(from: updated)),
						  weight: .semibold, lineLimit: nil)
			}
		}
		.padding(DS.Space.s4)
	}

	/// Who it affected — and a door to what Walletbeat says about each of them (prd §430).
	///
	/// This line was a joined string, which made the sheet a dead end at exactly the
	/// moment its reader has the next question: a rating is a standing judgment and an
	/// incident is an event, so reading about a breach is precisely when somebody wants
	/// the report card. The card already cross-links the other way ("On record"); this is
	/// the direction that was missing.
	///
	/// ONE WALLET PER ROW of the table rather than a wrapping row of chips: a name is a door here, and
	/// a door clipped by its neighbour is a door nobody finds. Three named wallets is
	/// three lines, which is the honest size of that fact.
	///
	/// A WALLET WE DO NOT CARRY IS STILL NAMED, and is deliberately NOT a door: Walletbeat
	/// files incidents against products they do not rate (their SafePal and Slope entries
	/// name no rated wallet at all), so the id falls back to itself — an incident naming a
	/// wallet we cannot name is still about that wallet — and offering a report card that
	/// does not exist would be the dead control §83 bans.
	@ViewBuilder
	private func affectedRows(_ ids: [String]) -> some View {
		ForEach(Array(ids.enumerated()), id: \.element) { index, id in
			// The label rides the first row only; the rest share its column.
			let label = Text(index == 0 ? String(localized: "Affects") : "")
			if let entry = WalletbeatDirectory.wallets.first(where: { $0.id == id }) {
				DSSpecRow(label: label, value: Text(entry.name),
						  tint: DS.textSecondary, weight: .semibold, lineLimit: nil,
						  glyph: "chevron.right",
						  action: {
							  DSHaptic.tap()
							  openedWallet = id
						  })
					.accessibilityLabel(Text(String(localized: "What Walletbeat says about \(entry.name)")))
			} else {
				DSSpecRow(label: label, value: Text(id), weight: .semibold, lineLimit: nil)
			}
		}
	}

	/// Walletbeat's own citations, each a door to the original disclosure.
	@ViewBuilder
	private func sources(_ sources: [WalletbeatSource]) -> some View {
		VStack(alignment: .leading, spacing: DS.Space.s2) {
			Text(String(localized: "Sources"))
				.dsText(.label15)
				.foregroundStyle(DS.textTertiary)
			ForEach(sources, id: \.url) { source in
				Button {
					DSHaptic.tap()
					if let url = URL(string: source.url) { openURL(url) }
				} label: {
					HStack(alignment: .top, spacing: DS.Space.s3) {
						VStack(alignment: .leading, spacing: 2) {
							Text(source.label)
								.dsText(.subhead15)
								.foregroundStyle(DS.textPrimary)
								.multilineTextAlignment(.leading)
								.fixedSize(horizontal: false, vertical: true)
							Text(WalletbeatNewsParse.host(of: source.url))
								.dsText(.label15)
								.foregroundStyle(DS.textTertiary)
						}
						Spacer(minLength: DS.Space.s2)
						Image(systemName: "arrow.up.right")
							.dsGlyph(.caption)
							.foregroundStyle(DS.textTertiary)
					}
					.padding(DS.Space.s3)
					.frame(maxWidth: .infinity, alignment: .leading)
					.contentShape(Rectangle())
				}
				.buttonStyle(RowPress())
				.dsHover()
			}
		}
	}

	/// Provenance said, never implied.
	@ViewBuilder
	private func stamp(_ facts: WalletbeatIncidentFacts?) -> some View {
		Text(String(localized: "Published \(Self.day.string(from: facts?.publishedAt ?? thing.capturedAt)) · From Walletbeat, an open registry of wallet practices"))
			.dsText(.label15)
			.foregroundStyle(DS.textTertiary)
			.fixedSize(horizontal: false, vertical: true)
	}

	private static let day: DateFormatter = {
		let f = DateFormatter()
		f.dateStyle = .medium
		f.timeStyle = .none
		return f
	}()
}

/// Walletbeat changing its mind — only meaningful as before-and-after.
struct WalletbeatRevisionHead: View {
	let thing: Thing
	let revision: WalletbeatSheet.Revision
	let attribute: WalletbeatAttribute?
	/// In the room's frame (prd §1191): the box says what changed.
	var inFrame = false

	var body: some View {
		if thing.isLive { liveBody }
	}

	@ViewBuilder private var liveBody: some View {
		let name = WalletbeatDirectory.wallets.first { $0.id == revision.walletID }?.name
			?? revision.walletID
		VStack(alignment: .leading, spacing: DS.Space.s4) {
			if !inFrame {
			VStack(alignment: .leading, spacing: DS.Space.s2) {
				Text(String(localized: "Walletbeat revised its review"))
					.dsText(.label15)
					.foregroundStyle(DS.brandHue(for: "walletbeat") ?? DS.brandInk)
				Text(attribute?.name ?? thing.title)
					.dsText(.heading40)
					.foregroundStyle(DS.textPrimary)
					.fixedSize(horizontal: false, vertical: true)
				Text(String(localized: "\(name) · \(revision.after.isJudged ? String(localized: "now rated") : String(localized: "no longer rated"))"))
					.dsText(.label15)
					.foregroundStyle(DS.textTertiary)
			}
			}

			// BEFORE → AFTER where the ref records a before, and the verdict alone
			// where it does not (prd §430).
			//
			// This surface drew the landing verdict alone for as long as it existed, and
			// its own note said why: the ref recorded nothing else, and "painting an arrow
			// from a 'before' we never stored would be inventing the half of the story
			// that matters most". The before is stored now. It is still never INFERRED —
			// a row landed before that change has no before, and draws exactly what it
			// always drew rather than guessing one from the card as it stands today,
			// which would be a different reading of a different moment.
			HStack(spacing: DS.Space.s3) {
				if let before = revision.before {
					WalletbeatVerdictTag(verdict: before)
					Image(systemName: "arrow.right")
						.dsGlyph(.caption)
						.foregroundStyle(DS.textTertiary)
						.accessibilityHidden(true)
				}
				WalletbeatVerdictTag(verdict: revision.after)
				Spacer(minLength: 0)
			}
			.padding(DS.Space.s4)
			.frame(maxWidth: .infinity, alignment: .leading)
			.accessibilityElement(children: .combine)
			.accessibilityLabel(Text(revision.before.map {
				String(localized: "Walletbeat moved this from \(WalletbeatCopy.label($0)) to \(WalletbeatCopy.label(revision.after))")
			} ?? WalletbeatCopy.label(revision.after)))

			if let summary = thing.summary, !summary.isEmpty {
				Text(summary)
					.dsText(.reading20)
					.foregroundStyle(DS.textSecondary)
					.fixedSize(horizontal: false, vertical: true)
					.textSelection(.enabled)
			}

			Text(revision.day.map {
				String(localized: "Revised \($0) · their judgment, not ours")
			} ?? String(localized: "Their judgment, not ours"))
				.dsText(.label15)
				.foregroundStyle(DS.textTertiary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}
