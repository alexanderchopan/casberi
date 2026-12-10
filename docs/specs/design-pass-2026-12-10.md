# Design pass — 2026-12-10

A tightening pass over the real screens: build 1149 (3.0.56), demo poured, iPhone 17 Pro simulator (a private clone), dark theme throughout, light for Home, Send and Receive, and accessibility-medium Dynamic Type for Home and Send. Screenshots are in `design/design-pass/`.

The brief was to push what the app already is, not change it. Every finding is judged by three lenses:

- **Calm:** minimal, one loud thing.
- **Polished:** exact, consistent, on the scale.
- **Alive:** the hand is answered, waits are named.

Each finding is tagged with a verdict:

- **BUILD:** follows an existing ruling or the design system, or is plainly a defect.
- **CALL:** changes something the owner has not ruled on. When in doubt, a finding is a CALL.

Rulings in `docs/design-system.md` and the declined list were checked first. Nothing here reopens them.

Code locations come from grep on today's tree. Other sessions are editing it, so line numbers may drift.

Skipped:

- **The Wallet widget.** `-widgetProbe` only logs. No hook draws the widget inside the app.
- **The first-run cover itself.** `-fresh YES` on a wiped store lands on the empty Home with "Set up your wallet". The cover's page did not raise in 5 minutes, so 27 shows the empty Home instead.

---

## 1. Home — `01-home.png`, `02-home-light.png`, `03-home-ax.png`

**D1. "4 more" belongs to the head, not the first row.** CALL · Polished · S
- **What's wrong:** The amber "4 more" sits at the trailing end of the first Needs-you row (£200 → €235 · Deposit). It reads as that row's state.
- **Change:** Set it on the "Needs you" head's baseline, at the trailing edge.
- **Where:** `Screens/FeedScreen+Scroll.swift:620`.

**D2. Needs-you leads mix three shapes.** BUILD · Polished · S
- **What's wrong:** The wallet fallback lead is a bare amber glyph with no disc. Its neighbours are a 30pt app tile and a 30pt face. The first-run Needs-you row (27) has the same bare amber glyph.
- **Change:** Draw the glyph fallback in the row's 30pt lead disc, as `DSFeedRow` does for every other lead (§744).
- **Where:** `Design/DSFeedRow.swift` (lead fallback), via `Screens/FeedScreen+Scroll.swift` Needs-you rows.

**D3. At accessibility sizes the head's lines touch.** BUILD · Polished · S
- **What's wrong:** At AX-medium, the Private / Public / Linked lines run into each other.
- **Change:** `homeSideLinePitch` is a fixed 34pt. Make it a `@ScaledMetric`, or a minimum under the text's own height.
- **Where:** `Screens/FeedScreen+HomeHead.swift:673` (used at :182, :657, :716).

**D4. At accessibility sizes the rows wrap two ways.** CALL · Polished · M
- **What's wrong:** At AX-medium, Transactions, Statement and Round-ups stack their figure under the name. Watchlist and Following keep one line.
- **Change:** Pick one rule (stack all, or `ViewThatFits` per row consistently).
- **Where:** `Screens/FeedScreen+HomeHead.swift` door rows.

**D5. In light theme two category discs lose their edge.** CALL · Polished · S
- **What's wrong:** On the light panel, the Media (NerdWallet, pale) and Agents (grey) discs have no edge against the panel.
- **Change:** A faint `fillFaint` ground under brand marks whose own ground is near-white.
- **Where:** `Screens/FeedScreen+Scroll.swift:1307` (`SectionPanel.fill`) / the category door discs.

## 2. Holdings — `04-holdings-all.png`, `04-holdings-private.png`, `04-holdings-public.png`

**D6. The Public lens leaves an empty hole.** BUILD · Calm · S
- **What's wrong:** Public draws a ~300pt empty slot where the chart would be, with no change line under the figure.
- **Change:** Draw the empty figure per §769 (`DSEmptyState` / the chart's flat line), or collapse the slot when there is no history.
- **Where:** `Screens/FeedScreen+WalletAssets.swift` (lens chart).

**D7. "Earned" is phrased two ways, with no unit.** CALL · Polished · S
- **What's wrong:** One TAC row says "Earned 2.1". The TAC/ETH row says "Farm, earned 3.42". Neither names the token.
- **Change:** One phrasing ("Earned 2.1 TAC" / "Farm · earned 3.42 TAC").
- **Where:** `Screens/FeedScreen+WalletPrivate.swift:327` and `:333`.

**D8. The same text switch sits on two edges.** CALL · Polished · S
- **What's wrong:** The lens switch (All · Private · Public) sits on the left. Transactions' Week · Month sits on the right.
- **Change:** One edge for every text switch.
- **Where:** `Screens/FeedScreen+WalletAssets.swift` lens row; `Screens/FeedScreen+Statement.swift` range row.

## 3. Transactions — `05-transactions.png`

**D9. In and Out carry different signs.** CALL · Polished · S
- **What's wrong:** In is "+$3,212" in green. Out is "$889" with no sign.
- **Change:** Out takes "−", or In drops "+".
- **Where:** `Screens/FeedScreen+Statement.swift` In/Out head.

**D10. A whole line in amber instead of one word.** BUILD · Calm · S
- **What's wrong:** The under-way row's whole second line is amber: "Sending · €141 arrives".
- **Change:** Per §1004 / `status-ink-audit`, only the status word ("Sending") takes `attentionInk`. The rest stays grey.
- **Where:** `Model/WalletRowWords.swift:365`, and where its line is inked; `Model/MoneyReceipt.swift:815`.

## 4. Statement — `06-statement.png`

**D11. "Earlier" is a size up from its siblings.** BUILD · Polished · S
- **What's wrong:** "Earlier" draws larger than its sibling section names.
- **Change:** Every section name is `heading24` (§1496).
- **Where:** `Screens/FeedScreen+Statement.swift:120` (`walletCard`), and the inline `heading20` "Earlier" at `:399`.

**D12. The month bar is the loudest thing on screen.** CALL · Calm · S
- **What's wrong:** The current month's bar is solid white and outshouts the statement's figure.
- **Change:** `DS.pourInk` or `textSecondary`, with the current month only slightly brighter.
- **Where:** `Screens/FeedScreen+Statement.swift` bar chart.

**D13. "Earlier" holds the current month.** CALL · Polished · S
- **What's wrong:** The month chart sits under "Earlier" but includes December, which is the current month.
- **Change:** Drop December from "Earlier", or rename the section.
- **Where:** `Screens/FeedScreen+Statement.swift:120`.

## 5. Move menu — `07-move-menu.png`

**D14. The blur carries colour.** CALL · Calm · S
- **What's wrong:** The blurred ground carries the green balance and the red Life tile as soft blobs. They read close to the no-auras rule.
- **Change:** Desaturate the scrim's backdrop, or raise the page dim from 0.4.
- **Where:** `Shell/MoveMenu.swift:95–113` (`MoveMenuDim`).

**D15. The verbs' trailing edge lines up with nothing.** BUILD · Polished · S
- **What's wrong:** The verbs end ~28pt from the screen edge. That matches neither the rows' column (~33) nor the Move button (~18).
- **Change:** End them on the Move button's trailing edge.
- **Where:** `Shell/MoveMenu.swift:~142` (`.padding(.trailing, DS.Space.s2)` in `MoveMenuVerbs`, :117).

## 6. Send — `08-send-empty.png`, `09-send-draft.png`, `09b-send-draft-light.png`, `09c-send-draft-ax.png`

**D16. On the paper, To's face is smaller than the marks around it.** BUILD · Polished · S
- **What's wrong:** On the paper, To's face draws at `DS.Face.row` (30). The From and Amount marks above it are 40.
- **Change:** 40pt for what you chose (Move ruling).
- **Where:** `Screens/MoveDeck.swift:177` (`face(_:)` uses `DS.Face.row`); compare `Design/MovePad.swift:13` `pillMark`.

**D17. "You have $248.40" is a rung too loud.** BUILD · Polished · S
- **What's wrong:** The figure is set `heading24` bold grey. The design system's `MovePadFact` is a grey label word over a `body17` figure.
- **Change:** `.body17`.
- **Where:** `Design/MovePad.swift:290`.
- **Caution:** the code comment says "the row's own two rungs, review item 6", so confirm the doc is the current word.

**D18. The foot's "+" is tiny and unlabelled.** BUILD · Alive · S
- **What's wrong:** The "+" between Back and Hold is much smaller than the back chevron, and has no word.
- **Change:** Give it the back chevron's `DSGlyph` rung and a 44pt hit area.
- **Where:** Send and Swap foot, `Screens/MoveDeck.swift` foot acts.

**D19. In light theme the paper disappears.** BUILD · Polished · S
- **What's wrong:** `DS.receiptPaper` light is `#ffffff`, the same as the sheet. The torn edge and plate vanish (09b).
- **Change:** A paper light value a step off white (e.g. `#f6f6f7`).
- **Where:** `Design/DesignTokens.swift:268`.

**D20. At accessibility sizes the paper's lines touch.** BUILD · Polished · S
- **What's wrong:** At AX-medium, "Fee on Base" and "Simulation" touch. The line pitch is fixed.
- **Change:** Scale the pitch with type.
- **Where:** `Design/MoveReceipt.swift` line pitch.

## 7. Swap — `10-swap-draft.png`

**D21. "You get ≈ 191.92" has no unit.** CALL · Polished · S
- **What's wrong:** "In dollars $192.50" carries its unit; "You get ≈ 191.92" does not.
- **Change:** Add the token: "≈ 191.92 USDC".
- **Where:** `Design/MovePad.swift` (`MovePadFact` value for Swap).
- **Also:** D18 applies here.

## 8. Buy — `11-buy.png`

**D22. The kind switch is title-sized and at the top.** CALL · Calm · M
- **What's wrong:** "Gift cards  Tokens" is a `heading34` switch in the title's place, at the top. The design system sets a switcher at `heading17`, and no controls sit at the top (§752). It may be read as the page's title, so this is a CALL.
- **Change:** One title and a `heading17` kind switch under it.
- **Where:** `Screens/MoveDeck.swift:628` (verb kinds).

## 9. Earn — `12-earn.png`

**D23. The USDC mark wears a network square.** BUILD · Polished · S
- **What's wrong:** Ruling 9 says a network is a word on the label, never a square on its mark. The code still passes a badge (comment cites §1972).
- **Change:** Drop the badge and put the network word in the line. If §1972 is newer, reconcile the doc.
- **Where:** `Screens/MoveLend.swift:886` (`badge: MoveSentence.networkMark`).

**D24. Group names are white headers.** BUILD · Polished · S
- **What's wrong:** "Earning" and "Ready to earn" are white `heading17`. Move lists name a group in the pad's grey word.
- **Change:** `MoveListHeader(quiet:)`.
- **Where:** `Screens/MoveLend.swift:823`, `:827`; `Screens/MoveDeck.swift:~1330`.

**D25. The head is a size and two lines too big.** CALL · Calm · S
- **What's wrong:** The head is `price52` over two body lines. `DSTypedHead` is `price40` and one grey line.
- **Change:** `DSTypedHead` (`price40`, one line), folding "Earned … so far" into the first line.
- **Where:** `Screens/MoveLend.swift:843–855`.

**D26. A verb and a count sit in the money column.** CALL · Polished · S
- **What's wrong:** "Swap for it" (a verb, grey) and "5 pools" (a count) sit where dollars go.
- **Change:** The verb takes `pickInk`; the count moves into the line.
- **Where:** `Screens/MoveLend.swift` `moreRows`.

## 10. Receive — `13-receive.png`, `13b-receive-light.png`

**D27. The open card's inset is uneven.** BUILD · Polished · S
- **What's wrong:** The open Public card's foot inset (~43pt) is larger than its head inset (~28pt).
- **Change:** Equal `s4` top and bottom on the open card.
- **Where:** `Design/ReceiveCard.swift:130–132` (`overlap` added to the open card's bottom).

**D28. Too much air between the title and the first group.** BUILD · Polished · S
- **What's wrong:** The gap from the title to "Private" is ~78pt. Other Move pages use ~35pt.
- **Change:** The deck's standard gap.
- **Where:** `Design/ReceiveCard.swift` stack / the Receive deck lines.

**D29. Only one shut card shows an address tail.** CALL · Polished · S
- **What's wrong:** Only Aztec's shut card shows its tail (...2b3c). The others show none.
- **Change:** All shut cards show their tail, or none do.
- **Where:** `Design/ReceiveCard.swift` `shutHead`.

**D30. In light theme the cards sit on white unchanged.** CALL · Polished · S
- **What's wrong:** Cards are forced dark or light per place, and the pale Privacy Pools card nearly merges with the white sheet.
- **Where:** `Design/ReceiveCard.swift:115`.

## 11. Account — `14-account.png`, `14b-account-app.png`

**D31. Private accounts are not A–Z.** BUILD · Polished · S
- **What's wrong:** They are listed Privacy Pools, Railgun, Aztec, Tacit. The design system says "Private first, A–Z, as Receive".
- **Change:** Aztec, Privacy Pools, Railgun, Tacit.
- **Where:** `Screens/FeedScreen+WalletAztec.swift:352–390` (`walletPrivatePlaces`).
- **Also:** the same fix applies to Export keys (D37).

**D32. One list of networks, spelled three ways.** BUILD · Polished · S
- **What's wrong:** Account says "On Base, Ethereum, and Robinhood". Receive says "Base, Ethereum, Robinhood". The guide says "Base, Ethereum or Robinhood".
- **Change:** One formatter for all three.
- **Where:** `Screens/AccountScreen.swift:51` (`AccountNetworks.on`), `Screens/MoveSecurity.swift:562`, the Receive and guide lines.

**D33. Privacy Pools' networks may contradict Send.** BUILD · Alive · S
- **What's wrong:** Account says Privacy Pools is on "Base, Ethereum, and Robinhood" (`ReceivePools.names`). Send's list shows it on Ethereum only.
- **Change:** Make the two read one source (honesty rule §83). Check which is true before changing either.
- **Where:** `Screens/FeedScreen+WalletAztec.swift:352`.

**D34. Account rows carry no marks.** CALL · Polished · M
- **What's wrong:** Receive and the guide name each account with its mark; Account names them with words only.
- **Change:** Add the marks.
- **Where:** `Screens/MoveSecurity.swift:287–315`.

**D35. The "You" hero takes a lot of centred air.** CALL · Calm · M
- **What's wrong:** The centred logo and "You" take ~270pt, while the rest of the page is left-aligned.
- **Where:** `Screens/MoveSecurity.swift` head.

**D36. The title capsule covers the version line.** BUILD · Polished · S
- **What's wrong:** At the end of the scroll, the "Home · Accounts" glass capsule covers "3.0.56 (1149)".
- **Change:** Bottom content inset equal to the band's height.
- **Where:** `Screens/AccountScreen.swift` colophon / list bottom inset.

**D37. "Support" opens a privacy address.** CALL · Polished · S
- **What's wrong:** The label says Support, but the address is privacy@casberi.app.
- **Where:** `Screens/AccountScreen.swift:347`.

## 12. How your accounts work — `15-accounts-guide.png`

**D38. The guide's words start left of every other page's words.** BUILD · Polished · S
- **What's wrong:** The tray's title and paragraph stand at ~18pt (the plate's edge). The plates' inner words, and every page, stand at ~33pt.
- **Change:** Inset the head to the plates' text column (`AccountPlate.bleed`).
- **Where:** `Screens/AccountsGuideTray.swift:119` vs its head (:40–46).

## 13. Export keys — `16-export-keys.png`

**D39. Export keys' column matches neither the guide nor pages.** BUILD · Polished · S
- **What's wrong:** The tray's column is at ~25pt: not the guide's 18, not the pages' 33. Also not A–Z (see D31).
- **Change:** One tray inset for every `DSTray` list of `AccountLine`s.
- **Where:** `Screens/ExportKeysTray.swift:32–52`.

## 14. Risks — `17-risks.png`

**D40. "Privacy" wears a glyph.** BUILD · Calm · S
- **What's wrong:** The "Privacy" section name wears the Nymis mark. §1496 says a section name has no glyph.
- **Where:** `Screens/FeedScreen+WalletPrivacy.swift:29` (`mark: "Nymis"`).

**D41. Section names at two sizes.** BUILD · Polished · S
- **What's wrong:** "What you rely on" draws larger than "Privacy" and "Ratings".
- **Change:** All `heading24`.
- **Where:** `Screens/FeedScreen+KnownRisks.swift:24`, `Screens/FeedScreen+WalletBeats.swift:15`, `Screens/FeedScreen+WalletRoom.swift:2480` (`walletCard`).

**D42. Six pink Scans and six amber sentences.** CALL · Calm · M
- **What's wrong:** The page is loud: six pink "Scan" verbs and six amber sentences.
- **Change:** One "Scan all", or the verb only on unscanned rows.
- **Where:** `Screens/FeedScreen+WalletBeats.swift`.

## 15. Who sees what — `18-who-sees-what.png`

**D43. The title is small and low.** BUILD · Polished · S
- **What's wrong:** The screen's name reads ~`heading20` and sits low. It has no "Home · …" title row like every other page.
- **Change:** Match the pages: `heading34` at the pages' top inset.
- **Where:** `Screens/NetworkReachScreen.swift:140–141` (`dsRoomTitleListRow(inSheet: true)` on a pushed page).

**D44. Section names are drawn very large.** BUILD · Polished · S
- **What's wrong:** "Not on the list" and "Refuse Tor" draw at ~`heading34`.
- **Change:** `heading24`.
- **Where:** `Screens/NetworkReachScreen.swift:151`, `:159` (`sectionName`).

**D45. Fallback leads are bare globes.** BUILD · Polished · S
- **What's wrong:** Leads without a brand are a bare grey globe glyph, beside 30pt brand discs.
- **Change:** Draw the globe in the 30pt disc.
- **Where:** `Screens/NetworkReachScreen.swift:335`.

**D46. "Refuses Tor" says the section name again.** CALL · Calm · S
- **What's wrong:** "Refuses Tor" repeats in amber on every row under a section already named "Refuse Tor".
- **Change:** Keep only the exception's words.
- **Where:** `Screens/NetworkReachScreen.swift:167`.

## 16. Apps — `19-apps.png`, `20-apps-search.png`

**D47. A recent search prints the whole address.** BUILD · Polished · S
- **What's wrong:** It shows "0xd8dA6BF26964aF9D7eEd9e03…".
- **Change:** `AddressTail.short` (§1553) when the words are an address.
- **Where:** `Shell/LibrarySearch.swift:1147–1151`.

**D48. "Clear" stops short of the column.** BUILD · Polished · S
- **What's wrong:** "Clear" ends ~7pt short of the rows' trailing column, likely `dsTapTarget` padding.
- **Where:** `Shell/LibrarySearch.swift:1137–1145`.

## 17. A category Feed page / Build — `21-category-feed.png`

**D49. Titles use two seams.** CALL · Polished · S
- **What's wrong:** "QM-204 · Write…" and "Payout paid · $4,120.00" use " · ". "Pick the grout colour — Kitchen" uses " — ". §915 makes " — " a title's one seam.
- **Change:** Make " · " row titles use " — ". This is a CALL: the " · " titles may be facts, not seams, and outside `title-seam-audit.py`'s scope.
- **Where:** Work row titles (`WorkStage.Row`), Stripe row titles.

## 18. Notes — `22-notes.png`, `23-note-page.png`

**D50. The Notes lede shows an age.** BUILD · Calm · S
- **What's wrong:** The lede reads "You 12m". No Notes row carries an age (§902; design-system Decided 6).
- **Where:** `Screens/FeedLedeCard.swift:602` (and :670, :948 for the other faces): drop `LiveTimeText` on the Notes room.

**D51. "New" reads as picked.** CALL · Polished · S
- **What's wrong:** The "New" verb tile's word is white bold like the picked "All".
- **Change:** Verb tiles take the unpicked ink.
- **Where:** `Design/DSScopeTiles.swift`.

**D52. Two typefaces in one list.** CALL · Polished · M
- **What's wrong:** Your notes are serif; Day One and Obsidian notes are sans.

**D53. The note page's link is the raw URL.** CALL · Polished · S
- **What's wrong:** The page prints the link as the raw URL in tint. The room's lede draws the same link as "en.wikipedia.org ›".
- **Change:** One short form.
- **Where:** `Shell/NoteEditor.swift`.

**D54. The note page has controls at the top.** CALL · Calm · S
- **What's wrong:** The date is centred at the top, with "All notes" top-right and a chevron disc top-left (§752 says no controls at the top). This may be ruled for the note page; check.

## 19. A thing sheet (link) — `24-thing-sheet-link.png`

**D55. Share stands alone as a tile.** CALL · Calm · S
- **What's wrong:** A single Share tile (glyph over word) sits in a ~150pt band between the title and the picture.
- **Change:** With one act, a row, or Share at the foot (as a note's page does).
- **Where:** `Screens/ThingSheet*.swift` acts.

**D56. Two greys in one eyebrow.** BUILD · Polished · S
- **What's wrong:** In "The Verge · Today 12:01 AM", "Today" is white while "12:01 AM" and the source are grey.
- **Change:** One quiet ink for the eyebrow's facts.
- **Where:** thing sheet eyebrow, the `Today` relative-day part.

## 20. Social — `25-social.png`

Nothing beyond D49's mixed seams ("nova live — Software and Game…" beside " · " rows). The lead badges and the rows hold.

## 21. First run — `27-first-run.png`

**D57. Two different cards on one page.** CALL · Calm · S
- **What's wrong:** "Set up your wallet" is a plated card (`SectionPanel`, radius 20) above a lone "Social" category disc. The single disc reads as a stray.
- **Change:** Hide the categories strip while one category has items, or let the plate hold the strip too.
- **Where:** `Screens/FeedScreen+HomeHead.swift` start box.

D2's bare amber glyph also shows here (Needs you, "Key rotation for EOA accounts").

## 22. Toast — `28-toast.png`, `28b-toast-failure.png`, `26b-arrival-slip.png`

**D58. The toast's torn edge is clipped by the row under it.** BUILD · Polished · S
- **What's wrong:** The tear's teeth show half-drawn over the feed row's lead.
- **Change:** Give the toast's paper its own opaque foot, or one more `s2` of paper under the words so the tear clears the words' baseline.
- **Where:** `Shell/ShellChrome` toast / `MoveSlip` paper.

**D59. The toast's words sit off its paper's centre.** BUILD · Polished · S
- **What's wrong:** "Saved to Notes" sits low on its paper: ~44pt above the words, ~20pt below before the tear.
- **Change:** Centre the words on the paper.
- **Where:** same.

---

## BUILD list, by file

- **`Screens/FeedScreen+HomeHead.swift`:** D3 (scaled side-line pitch).
- **`Design/DSFeedRow.swift`, `Screens/FeedScreen+Scroll.swift`:** D2 (fallback lead in a 30pt disc).
- **`Screens/FeedScreen+WalletAssets.swift`:** D6 (Public's empty figure).
- **`Model/WalletRowWords.swift`, `Model/MoneyReceipt.swift`:** D10 (amber on the status word only).
- **`Screens/FeedScreen+Statement.swift`:** D11 ("Earlier" at `heading24`).
- **`Shell/MoveMenu.swift`:** D15 (verbs' trailing edge).
- **`Screens/MoveDeck.swift`:** D16 (To face at 40pt), D18 (the foot's "+").
- **`Design/MovePad.swift`:** D17 (`MovePadFact` figure at `body17`).
- **`Design/DesignTokens.swift`:** D19 (light `receiptPaper`).
- **`Design/MoveReceipt.swift`:** D20 (scaled line pitch).
- **`Screens/MoveLend.swift`:** D23 (no network badge), D24 (quiet group names).
- **`Design/ReceiveCard.swift`:** D27 (open card insets), D28 (title gap).
- **`Screens/FeedScreen+WalletAztec.swift`:** D31 (A–Z), D33 (Privacy Pools' networks).
- **`Screens/AccountScreen.swift`, `Screens/MoveSecurity.swift`:** D32 (one network list formatter), D36 (colophon inset).
- **`Screens/AccountsGuideTray.swift`:** D38 (head inset).
- **`Screens/ExportKeysTray.swift`:** D39 (inset and A–Z).
- **`Screens/FeedScreen+WalletPrivacy.swift`, `+KnownRisks.swift`, `+WalletBeats.swift`, `+WalletRoom.swift`:** D40, D41.
- **`Screens/NetworkReachScreen.swift`:** D43, D44, D45.
- **`Shell/LibrarySearch.swift`:** D47, D48.
- **`Screens/FeedLedeCard.swift`:** D50.
- **Thing sheet:** D56.
- **Toast paper:** D58, D59.

## CALL list

- **D1:** "4 more" moves to the Needs-you head.
- **D4:** One AX wrap rule for Home's rows.
- **D5:** Edge for pale brand discs in light theme.
- **D7:** One "earned" phrasing with its unit.
- **D8:** One edge for text switches.
- **D9:** Sign symmetry on In / Out.
- **D12:** Quieter current-month bar.
- **D13:** "Earlier" holds December.
- **D14:** Desaturate the Move menu's blur.
- **D21:** Unit on "You get".
- **D22:** Buy's kind switch at the top.
- **D25:** Earn's head to `DSTypedHead`.
- **D26:** Verb and count in Earn's money column.
- **D29:** Address tails on every shut Receive card.
- **D30:** Receive cards on a light sheet.
- **D34:** Marks on Account's rows.
- **D35:** The centred "You" hero.
- **D37:** Support vs the privacy@ address.
- **D42:** Six Scans on Risks.
- **D46:** "Refuses Tor" said five times.
- **D49:** " · " vs " — " in titles.
- **D51:** "New" tile ink.
- **D52:** Serif and sans in Notes.
- **D53:** The note page's raw URL.
- **D54:** The note page's top controls.
- **D55:** The thing sheet's lone Share tile.
- **D57:** First run's lone category disc.

## The owner's calls (2026-12-10)

Ruled by the owner, one by one, on the canvas's CALL boards.

- **Build as recommended:** D1 ("4 more" on the head), D4 (every door row fits per row: one line while it fits), D5 (a faint ground under a near-white mark), D7 ("Earned 2.1 TAC", "Farm · earned 3.42 TAC"), D8 (every text switch at the left edge), D9 (Out takes "−"), D12 (bars in pour ink, this month slightly brighter), D13 ("Earlier" becomes "By month"), D14 (the Move menu's blur desaturated), D21 ("≈ 191.92 USDC"), D22 (one title, a `heading17` kind switch under it), D25 (Earn's head is `DSTypedHead`), D26 (the verb in pick ink, the count in the line), D29 (every shut card shows its tail), D30 (a pale card a shade darker on a light sheet; no line), D34 (Account's rows wear their Receive marks), D35 (the You head left, about half the height), D46 (no "Refuses Tor" on each row), D51 (verb tiles take the unpicked ink), D53 (a note's link in its short form), D54 (a note page's controls off the top), D55 (a lone Share at the sheet's foot), D57 (no categories strip while one category has items).
- **Leave as is:** D37 (Support opens privacy@), D42 (Ratings' Scans and amber lines), D49 (" · " in a row title is a fact, not a seam), D52 (serif is yours, imported notes sans).
