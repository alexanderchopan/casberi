# Casberi design system

What to build with, and the few rules for using it. This is the current state only: why each ruling was made, when, and what was declined are in `docs/design-decisions.md`. Check there before bringing back something declined. What the product does is in `docs/product.md`.

A design decision changes this page in the same commit as the code, with the reason in the commit message. Keep it short: a rule goes in only if a screen would break it without being told.

**The one rule.** Build from the components below. If none fits, add one to `Design/` first, then use it. A screen never draws its own row, sheet, pill or button style (`ds-template-audit.py`). Raw font sizes, literal colours, curves, radii and paddings, and rows that compose no row component, are held to a shrinking count per file (`handrolled-audit.py`).

## Principles: Crafted, in practice

Casberi's four principles, in order, are Yours, Private, Posted and Crafted (`docs/product.md`). These rules are how Crafted is drawn.

**Calm.**
1. Use space, never lines or plates. Nothing draws a hairline, and content stands on no card.
2. Words are sentence case. No all-caps, no letter-spacing; size and weight carry hierarchy.
3. Allow at most one explaining sentence per screen. Every word earns its place: drop a line the title, chart or row already says. Money, signing and privacy facts get shortened, never dropped.
4. Glass goes on the floating layer only, never on content.
5. Nothing at the top edge. Pickers, scopes and back controls go in the content or the bottom band.

**Polished.**
6. Weight carries a fact (a state word, a figure), never a row's title.
7. No dead controls, no fake status. A figure never claims more than its data.
8. One component per thing.
9. Nothing is cut short with "…". Titles wrap: three lines in a row, two in a thread bubble. A body excerpt is a preview and may stop.

**Alive.**
10. Every button answers the hand. A row or word wears `RowPress`; a disc, chip, tile or slab wears `PressSpring`. Never `.plain`.
11. Change moves, it doesn't jump. Picks crossfade on `DS.Motion.standard`, changing glyphs morph (`dsSymbolSwap`), and indicators glide without bouncing.
12. Motion marks an event, once: money in, a goal reached, something read. Never a page opening for the hundredth time. During a refresh, motion is Core Animation, and deferred work waits for a still hand (`GestureGate`). Reduce Motion fades or draws still.
13. The keyboard covers the Move bar; it never lifts it.

## Tokens

All tokens live in `Design/DesignTokens.swift` and `Shared/Typography.swift`. A number written in a screen is a bug unless it is a drawing.

| Kind | Use | Meaning |
|---|---|---|
| Ink | `DS.textPrimary` · `textSecondary` · `textTertiary` | words, by importance |
| | `DS.pickInk`, words on it `DS.onPickInk` | the picked state and verbs: white on black, black on white |
| | `DS.overArtInk` | words over a picture, a video or a saturated fill; never `.white` by hand (`handrolled-audit.py`) |
| | `DS.moveInk` · `DS.newInk` (pink) | the only two things pink says: Move, and what is new |
| | `DS.balanceInk` (white) | your balance: its size is what makes it loud (it was green until 2026-12-23); money in is `confirmInk` |
| | `DS.brandInk` | a glyph's colour; words stay white (`DS.headInk`) |
| | `DS.tint` | charts and in-text links only |
| | `DS.attentionInk` · `confirmInk` · `destructiveInk` | a status word; a glyph or fill keeps the hue |
| | `DS.pourInk` | every fill that isn't a status; colour never says where a thing came from |
| Fill | `DS.fillFaint` · `fillQuiet` · `fillStrong` | the floating layer and wells only |
| Type | `.dsText(.rung)`; glyphs `.dsGlyph(DSGlyph)` | never a raw size |
| Space | `DS.Space.s1` 4 … `s6` 24 · `s8` 32 | |
| Radius | `DS.Radius.card` 10 · `control` 12 · `sheet` 16 · `widget` 22 (the bubbles' corner) · `pill` | |
| Size | `DS.Face.badge` 20 · `row` 30 (every list's circle, Transactions' included since 2026-12-21; an app's or a bank's mark is round at this size and under since 2026-12-22, and keeps its own shape only on a sheet's head and a seat) · `seat` 46 · `profile` 76; `DS.Hit.min` 44 | a row is a 30pt lead in a 32pt head |
| Motion | `DS.Motion.standard` · `glide` (an indicator) · `press` · `folder` · `turn` · `slip` · `stamp` · `fade` · `draw` · `swap` · `scrub` · `breathe` · `progress(d)` · `follow` (a scroll-driven curve) | never a literal curve (`design-motion-audit.py`) |

**The type ramp.** Every row in the app is 20 over 15. A new size is a decision: `design-ramp-audit.py` fails a rung not listed in `RAMP_SIZES`.

| Rung | For |
|---|---|
| `heading40` | a head's statement |
| `heading34` | a screen's name |
| `heading28` | a lead's large tier |
| `heading24` | a section, a card, and the figure beside it |
| `heading20` | a day, a switcher, a sheet's title, emphasis in a row |
| `sentence32` | Move's sentence |
| `price20` … `price104` | money, by size; a row's figure is `price20`, every digit, never "$5K" |
| `body20` · `reading20` · `reading22` | a row's title, body text, reading |
| `subhead15` · `label15` · `tile15` | a row's second line; a fact, label or chip; a tile's word |
| `mono15` · `mono20` · `mono24` · `monoCode40` | addresses and codes |
| `dockCaption10` · `badgeInitial12` | the dock's caption; a fallback avatar's initial |

Widgets keep their own `widget*` rungs. Each tile heads with its name alone in pink, and an app's mark on a tile is round (2026-12-22). A tile's ground is the money card's grey, white in light, and the Wallet tile shows the tops of two cards behind it (2026-12-23; the tiles were black).

## Components

| You need | Use |
|---|---|
| A thing in a list | `DSFeedRow` (lead mark, title, trailing fact) |
| A row that goes somewhere | `DSPushRow` + `DSChevron` |
| A control at a row's end (a star) | `DSPushRowLabel`'s `trailing:` slot; a mark in the words is `Text(Image(systemName:))` |
| A verb, or a way out of a sheet | `DSDoorRow` (a verb is a row, never a pill) |
| A value to copy | `DSCopyRow` |
| A setting | `DSToggleRow` |
| The rest of a long list | `DSMoreRow` |
| Money: a token, a move, a holding | `walletListRow()` + `TokenRowLabel` |
| A name and its money | `DSLineOrStack` (money never cut: it drops under the name) |
| A fact | `DSSpecTable` + `DSSpecRow` |
| A run of facts under a figure ("0.29 ETH · Ethereum · 1.5% on Aave") | `DSFactLines`: one line, else two, each a whole number of facts with no dot at a line's end (2026-12-23) |
| A fact with a sentence under it | `DSFactRow` (name, trailing tag or `DSFactReading`, the source's sentence uncut) |
| An item on a checklist | `DSCheckRow` (tap ticks, hold asks; `DSCheckRowTime` for when it rings) |
| Your one line about a thing | `DSNoteField` ("Add a note", written in place) |
| A step in a process | `DSStepRow` + `DSStepMark` |
| A screen's name | `DSRoomTitleRow` |
| A section | `heading24` at the left edge, no glyph |
| A group not named by time | `DSGroupHeader` |
| A sheet's top | `DSSheetHead` |
| A tray | `DSTray(title:height:)` |
| Reading a thing | `dsReadSheet(detent:)` |
| A web page | `DSWebSheet` |
| A filter that can be off, or a pick that may be empty | `Chip`, `DSBubbleChip` |
| One of a few, one always picked (Week, Month; a chart's range; Month, Year; not Home's three views or Notes' picks, which are cards behind one another) | the bar: `DSSectionSwitcher(scrolls: false)`, which `DSRangeChips(bubbles: true)` draws. Ruled 2026-12-22, "one bar for every pick": one track, the white pick sliding, the width of the card it changes |
| A fact as a pill | `DSStamp` |
| A room's scopes | `DSScopeTiles` |
| Working; loading; empty | `DSSpinner`; `DSSkeleton`; `DSEmptyState` (draws what would fill it). An empty Wallet page says its short state in its opening bubble (`walletEmptySaid`, 2026-12-22), never grey rows with no word |
| The one explaining sentence | `DSFootnote` |
| Something happened | `ShellChrome.flash()` |
| A Wallet page's answer | `DSOpening` around `DSTypedHead`, its windows `DSRangeChips(bubbles: true)` under it. The opening is the wallet's card: full width, Home's money card's corners and grey (2026-12-23; it hugged its words and stood at six widths). A bubble tapped on Home grows into it (`CardGrow`, 2026-12-23): its grey lifts from where it stood and widens to the card, one way only, off under Reduce Motion |
| The one verb an ask waits for, in pink | `DSReplyBubble`; on Home `DSAskButton`, a white pill |
| A few scopes in content | `DSSectionSwitcher`, one solid bar, never glass (the same bar every pick wears) |
| A note in the Notes list, on the phone | A slip in the pocket (`NotePocket`, `NoteSlipRow`; `NoteSlip` for a note on a thing). Ruled 2026-12-23, canvas "Notes, aligned with the wallet and the thread": the page of bubbles under a bar "doesn't really look like anything", so Notes is Home's money card. Text, Voice and Folders are cards behind one another (`NotePocketHead`), the picked one in front; each note is one line at Home's row height on one of two greys, the slip over it in its corners; the foot is the card's grey and holds the act in pink (New note, Record). Dark greys, never paper: "the paper looks good but would be too bright in dark mode". No day and no age. The + shows your newest three in the same pocket, and its foot, All notes, opens the page. The open note keeps New York (`dsYourWords`). Beside the rail (iPad) notes on things stay bubbles (`.noteBubble()`) |
| What is said, with its tail | `DSBubble.says()`; slabs, fields and chips keep `told()` / `reply()` |
| What you can do | `DSReplyActs`; a page's own pages `DSReplyDoors` |
| A Move page | `MoveReceiptDeck`, `MovePad`, `MoveReceipt` |
| A room's head | `DSRoomChassis` |
| Marks by size; holdings by value | `DSCirclePack`; `HoldingsTreemap` |
| A price over time | `TokenChartView` |
| The iPad | `PadPhoneColumn`; sheets `padSheet()` |

There are three pills only: `Chip`, a choice; `DSStamp`, a fact; and `DSAskButton`, the act that answers an ask on Home. A feed row never presents its own sheet: one screen gets one `.sheet`. On the phone a page pushes and a thing rises as a sheet.

## The chat: Messages and WhatsApp are the bar

Owner, 2026-12-21: these pieces "were meant to look like chat features but are jammed in such a way you can't tell." The test for any screen that speaks: hide the words, and it still reads as a conversation in Messages or WhatsApp. If it reads as a dashboard with odd corners, it fails.

1. **One bubble to a line.** Two bubbles never stand side by side. The empty half of the line is what says who is speaking.
2. **A bubble hugs its words** and stops at about three quarters of the width. Left is told, right is yours, and yours is visibly lighter.
3. **One bubble, one thought, in words:** "You spent $143 today", not a label over a figure. A second thought is a second bubble.
4. **Space shows who is speaking.** Bubbles in one run stand close (`DSThreadRun`), with the tail on the last one only (`DSBubble.says`). The tail is Messages' own hook; only what is said has one. Cards, fields and chips keep the pointed corner. A change of speaker or subject gets clear air.
5. **A face stands beside the bubble,** at the foot of its run, as a group chat's does. It says who the bubble is about.
6. **A tapback is one small mark** on the bubble's top corner, on the side away from its speaker. It reacts to the bubble. It covers no words, touches nothing above it, and is never a row of logos.
7. **A centred grey line is a time or an event,** smaller than the bubbles. It may open its page when it carries an arrow ("December $1,380 ›").
8. **A reply stands under what it answers,** on your side. Where the other bubbles open pages, the verb is a white pill instead (`DSAskButton`), so nobody reads an act as one more page (owner, 2026-12-21), with a small grey "Not now" under it.
9. **What opens says so.** Every bubble on Home that opens a page ends in an arrow (owner, 2026-12-21, reversing 2026-12-16 under the card only). What acts has none.
10. **Not everything is chat.** The balance is pinned above the thread. A list you pick from, and a page where you look something up, are lists, as they are in Messages.

Home follows this since 2026-12-21. Add and Make private break 2: your answer wears the told grey. What stands under Surfaces and Screens below describes the app as it ships; where it disagrees with this section, new work follows this section.

## Surfaces

- **Bubbles, not cards.** A section stands in a bubble (`SectionPanel`, `DSBubble.radius`), with its name on the page above it. A list that runs by date (Transactions' days, Statement's months) runs bare on the page. Never stack three full-width bubbles.
- **Each told bubble is its own speaker.** Following, Linked, Watchlist and Risks each wear a face, so the speakers' gap (`HomeThread.gap`) stands between them; `close` is for one speaker's lines only (2026-12-23; at `close` the lower half read as jammed).
- **The left tells, the right acts.** A told bubble points left: a page's answer (`DSOpening`), what apps say, what needs you. What you can do, or what you wrote, stands on your side as grey replies, pointing right and a step lighter. Share and Open in come last and large.
- **Three greys, dark to light.** Lists and openings are `#121214` (`DSBubble.news`). What's said to you, the field you're in and paper are `#1c1c1e` (`quiet`, `step`, `DS.receiptPaper`). Your replies and a press are `#2c2c2e` (`lifted`). Nothing is lighter. In light mode the page is `#f2f2f7`, openings and lists are white, said is `#e3e3e8` and a reply `#dedee3`. Bubbles never alternate greys.
- **Plates are allowed in four places:** Account's lines, Receive's cards, Move's cards and bubbles, and paper (a move's receipt). The toast is glass since 2026-12-21, and since 2026-12-23 it is the + opened (`FootBar`, owner: "SOL -> ETH and eth is on second row it just looks like an error", then "ya do c"): on Home the +'s disc stretches from the page's margin to Move and closes back; elsewhere the bar comes up from the edge. It says one word large and its detail small ("Copied", "New address each time"; `flash(_:detail:)`), so a line breaks where the meaning does. A move's slip is that same bar (2026-12-22): under way it stands beside the +, its step large ("Swapping"), the money small ("SOL to ETH"); landed, it takes the +'s place with a tick and opens the paper receipt. A pair is two marks and "to", never an arrow that can end a line. Paper is something you're handed, one piece a screen.
- **A press lights whole** in `lifted` and fades slowly on a row (`RowPress`); a disc, chip, tile or slab dips to 96% (`PressSpring`), as iOS rows highlight and its buttons dip. Nothing dims.
- **No auras:** no glows, coloured shadows or halos.

## Screens

- **Home.** One screen at rest, a thread under one card (owner, 2026-12-21). It scrolls only for notices or a list you open; nothing is shrunk to fit.
  - **The card:** nothing stands beside the balance (2026-12-23; your face was there, and it competed with the balance and was a second door). The white balance (`price104`, no taller than `HomeArrivalBalance.tallest`), "as of …" only when the reading is over ten minutes old, then what you hold in 44pt rows. No day's change and no line under the balance (2026-12-23). Home and Move share one card (2026-12-23, `design/home-wallet-brief/final-bands.png`; `HomePlaceBand`): Private's places are Move's brand cards, whole cards in the brand's colour, 8pt in from the card's sides, in balance order, each rounded top over the one before; the last runs 16pt past its row and ends square, and 46pt of the card's own grey stands empty under it. Public is Safe's card with its networks on the grey under it. All's rows stand on the card's grey too, in the same place and as tall (a lighter card behind them was tried and "looks weird"). Railgun is one grey (`#62626c`, white words) on Home and in Move. All, Private and Public are three cards stacked straight, as in a wallet (`HomeLensStack`, ruled 2026-12-23, canvas "Home card, final three", 3; retires the bar inside the card): the picked view is the card in front with its name at its head, the other two show a 38pt strip with their names behind it, and a tap brings one forward. All three names are white: the card in front says which is picked. No amounts on a name: the balance follows the pick. No tilt, tear or paper: a fan read as cute, and a private wallet is calm. "7 more" wears the next four tokens' marks. No chevrons inside the card. It stands as tall as All; picking a side with more places grows it. Rows keep one spacing in every view: a side with fewer places leaves its air under them (2026-12-21).
  - **What needs you** comes first in the thread: a bubble ("Your account isn't backed up"), its amber on the words that ask, a white pill under it on your side, then "Not now". Up to two stand whole; past that, one and "3 more need you". **Since 2026-12-22 (owner: "make the changes", "make all these changes"):** the thread keeps two gaps and no others, `HomeThread.gap` (12) between speakers and `HomeThread.close` inside one speaker's group (they had run 7 to 30 points); the pill and "Not now" share one answer line, "Not now" first, stacked only where they will not fit; an ask with a pill wears no arrow, since the pill is the door; the month over the day's bubble and the round-ups under it hug that bubble as a chat's date and "Delivered" do; "Not now" stamps the ask's corner as a tapback and then the ask leaves; after a pull the told side leads with the typing dots until the sweep ends. Declined the same day: a balance card drawn as a bubble (cards are yours, bubbles are the feed), a receipt smaller than 15 (the scale's floor), and pull-left for times (a row's drag beats the scroll).
  - **Then the month** as a centred line, **what your money did** on your side ("Transactions" over "$143 spent today", with who it was with; every bubble that opens a page leads with that page's name as its first, small line: Following, Linked, Watchlist, Risks, owner 2026-12-22; an ask carries none), your round-ups as a line under it, and **what you are told** on the left: Following, Linked, Watchlist, Risks, a face beside each. Home's bubbles land one at a time, 0.12 s apart (`DSBubble.homeStep`): at Move's 0.06 s, with the thread arriving as one view, it read as everything at once (owner, 2026-12-22, on build 1227). In the + menu a reply sits 12pt under its question and the next question 24pt under that.
  - **The foot:** + on the left and Move on the right, both on glass. The + opens its list on glass (below); Settings is the last row of that list. It never leaves while Home stands. With a photo of yours the + is that photo, set 4pt inside the same glass disc: filled to the edge it measured Move's size and read larger (owner, 2026-12-23).
- **Under Move's cards, one column (2026-12-22).** A fact row under From, To and Amount stands in their column: its 30pt mark centred under their 40pt one, its words where theirs start (`MoveReceipt.padColumn`). Since the sides became bubbles the facts' marks stood at the page's edge and their words 30 points past the cards' (owner, of Earn: "the circles are all different and so is the text").
- **Things arrive, they don't cut in (2026-12-22).** Home's bubbles land one after another when Home first shows (the landing clock starts when the list is seen, not while it waits hidden). The + menu's list grows out of the +. Move comes in place and nothing travels (2026-12-23: its card stands where Home's does and is swapped in one frame, never faded; it grew from the $ corner before). What is under Move's card arrives as Home's thread does, one bubble after another, and when Move shuts Home's thread arrives again the same way (owner: "popping in"); Home's card never replays; Move's page colour still comes first, so nothing of Home shows through there; the + menu's list stands over Home dimmed. A Home figure rolls whoever changed it. Reduce Motion keeps the fades alone. The system zoom transition stays out (prd ruling 232).
- **The + stands on Home only (2026-12-22).** A page opened from Home (Statement, Watchlist, any Wallet page) shows Move and, since 2026-12-24, the back disc in the +'s seat, as every pushed page does (owner: "i want consistency in the app"); the + returns with Home. It had stayed up over every Wallet page, where what it adds has nothing to do with the page.
- **One act, one design (2026-12-24).** A page's own reply for what the + adds (Follow a wallet, Watch a token, Track a subscription, Link an account) raises the + thread at that step, as Savings' door does. Each had opened an older tray for the same act.
- **A page's name is a row and its head is the wallet's card (2026-12-24).** No pushed page wears a system title bar: Older transactions, an NFT collection, Every wallet, Every chain and Connection name themselves in `DSRoomTitleRow`, and a linked account's page opens on `DSOpening`, its words from the left. Inside a sheet's stack the bar stays, because it is the way back there.
- **One foundation for a page of rows (2026-12-24, owner: "All four").** Its name, a head card when the page has a figure or something needs you, the page's one act as your reply right under it, then its rows in one bubble. Following, Linked and Contacts are on it: Follow a wallet and Link an account lead their lists as Track a subscription does, Linked opens on "Needs you" only while a link is broken (that row says Reconnect), and Contacts' New left the faces to be the reply. A list that runs by date stays on the page, out of the bubble.
- **Recovery key, Nodes, Risks and Watchlist join it (2026-12-24, owner, the canvas "Aligning the pages off Home": "Build them").** Recovery key and Nodes open on a head card again (amends prd §1969 item 8: the box dropped there was a fixed height and mostly black; `DSOpening` hugs its words): Recovery key says Not checked, Checking, Works or Not working, with Check with Face ID as the reply and what each network said in one bubble; Nodes says how many networks read from your node, each network a row with its mark that opens in place onto its address, Check and Use public nodes. Mark all as seen and Watch a token lead their lists (Watch a token ended its list since 2026-12-07). Left as ruled: Statement's doors are your reply (2026-12-15), Following's figures are grey (§1969), Privacy wears Nymis's mark (2026-12-09).
- **A door is a circle at every size (2026-12-24).** `dsGlassDoor(_:side:)` halves the side it is given; the back seat had kept a 23pt radius from its 46pt days and drew a rounded square at 56. It springs under the hand as every disc does. A section bubble's corner is `DSBubble.radius` (22) everywhere; Settings' plates were 24.
- **A tray's name is a page's name (2026-12-24).** `DSTray`'s title draws at `DSRoomTitleRow.rung` (`heading20`); it was `heading40`, twice a page's own name one tap away. The statement under it (`DSSheetHead`, a figure) stays the large thing, as a page's opening is under its title.
- **One switch (2026-12-24).** `DSToggleRow` draws Off | On on the bar's white pick (`AccountSwitch`); the system toggle is gone from settings rows.
- **An empty list says so in a bubble (2026-12-24).** `DSEmptyState`'s list form is one line in the page's grey bubble, from the left, as a Wallet page's opening says it. The skeleton rows with a centred state were the app's second shape for the same fact. A room's figure skeleton stays.
- **Who sees what stands in plates (2026-12-24),** as Risks does: each section's name over its bubble, a folded section its name alone.
- **A sheet closes one way (2026-12-24).** Every sheet closes by its grabber. The "Done" at the top right of the reading sheets (`dsSheetDismiss`) is gone, the last control at the top of a screen. A web sign-in alone keeps it: its page takes the drag, and leaving early is a cancel the caller has to hear.
- **One delete confirm (2026-12-24).** Inside the + thread a delete is confirmed by replies. Everywhere else it is the system's dialog: the title asks ("Remove Sam from Contacts?"), one destructive button names the act, and Cancel. No hand-drawn confirm, and no delete without one.
- **Inside a note (2026-12-24).** A note written from the + opens on its page, typing: the first line is its title and the rest follows without a second tap. The tools bar (Format, Checklist, Attach, Link, and Done) is 56pt, the foot's disc height, and stands only while the keyboard is up, on an empty page (for Record) or during a recording. At rest the foot is the back disc, All notes and a More disc: Move to folder, Lock, Share, Delete. Share left the bar for it.
- **The + menu is a list on glass over Home (2026-12-22, evening).** One glass panel grows out of the +, Home dimmed behind it: each choice a row with its pink glyph on a quiet disc and its name, with no second line (2026-12-24: most of the grey lines under the names said the name again, "Watchlist" over "Prices"; a name that could not stand alone was lengthened instead). The owner, of a canvas of four: the grid of glass discs "feels like a launcher", a list reads as choices, and on glass it is "most like Messages". The list has no heading and no field (2026-12-23: a field there read as a search that did nothing). Names are plural, for what the row opens: Contacts, Followed wallets, Linked accounts, Subscriptions, Watchlist, Round-ups (the goal is asked there too; "Savings" read as a savings account), Notes, then Settings, last, wearing your face. The + stays white and Move's $ pink; each ✕ takes its own button's colour. The row you tap travels to your side and is your reply; the page goes black there, and as soon as you open Earlier, because a thread needs its page. This reverses the same day's two earlier rulings (glass discs on black; Home never behind it): those were about a grid and a blur, and the owner chose this knowing them. The answers under a question land one after another, 80 ms apart, and closing a thread shrinks it into the + at the left foot, the way the list came out of it.
- **One way through the + (2026-12-23).** Your reply is the menu's own word. What you already have wears the grey tick, never a word. A row has a second line only when it adds a fact. Every step types in the field at the foot, the co-signer's address included, and ends on a white pill.
- **Fewer words (2026-12-23, owner: "the more words we remove the better").** A question is as short as it can be and still ask ("Which account?", "Change what?", "How much?"). A menu line names things, not sentences ("Banks, cards, exchanges"). A list row has no line that only names its kind: Linked's rows are a mark and a name. The wallet field's one line says which names it takes (.eth, .base.eth, .sol, .wei; a zk.money tag is private, so there is nothing to follow).
- **Settings.** The last row of the +, and never a page (owner, 2026-12-23: "embedded not some separate world of a page you go to"). Your reply, "Change what?", then one plate (`SettingsPlate`) of five lines with no headers, at the card's pitch: the name on the left in `body20` white, its state in grey and the chevron on the right. A line you tap becomes your reply and its step (`SettingsAsk`, `SettingsStep`) stands under it on the same plate (`settingsPlate()`, `settingsLine()`). Two replies of yours with no question between stand close. A step whose rows say what they are asks nothing; Casberi speaks only to ask or to say a result ("Hello, accountless", "Backed up in iCloud Keychain"). A two-way setting is a switch in its row; a choice of many is the next question, its rows on the same plate with a check on what stands (2026-12-23: one container for choices); a delete is confirmed with two replies of yours, its act in red. A state is its shortest true form: a good one is a green word (Backed up, Tor On), and only one that needs you keeps its attention ink. A bubble a setting was tried 12-22 and turned down: nine bubbles of nine widths scattered the chevrons. Tor stays a status word, never a switch: it has no off.
- **The first run.** One screen that plays eight seconds of the reel's own film, silent, with nothing to press (2026-12-23, chosen over 10.5, with no phone shell anywhere; the whole reel ran thirty-two seconds before anyone could touch the app; the owner, of the story drawn in SwiftUI that stood here for an afternoon: "terrible", "i wanted it to be like the social reel"). A bubble from each linkable app runs under "Casberi Wallet links accounts,", Home itself plays for "shows balances", Linked opening in place, the app's own Make private thread sends USDC to Privacy Pools for "and moves money privately." and its card is stamped Private, then black, and it lifts. Buy, send and swap stay in the social reel. A tap anywhere leaves early. Settings › App › Intro plays it again. Under Reduce Motion it is the still bubbles and the slogan. Its words are baked in English (owner's call, 2026-12-22). When the reel is recut, its `?app&intro` render replaces `Resources/intro-film.mp4`. The problem sentence ("Your money is scattered…") is left unsaid here: whoever installed it needs no convincing.
- **A new account's Home.** Steps, one at a time, each under a centred header, as Settings' plates have them: Add, then Make private (2026-12-22). An empty account made on this phone says one thing: "Add money to your public account", with the address's tail and Copy in the bubble, "A Safe multisig. Add a co-signer any time." under it, and Buy with a card as the reply. The backup ask, the month, the quiet week and the risks wait until money has been here. What you follow, link or watch still shows, and so do Finish setup and an account found in iCloud. When money arrives on a network your public account is on, the existing ask to make it private stands under "Make private" (a token off Ethereum, or one no place takes, opens the thread asking, which already says how to get it there). Earn is the third step and is not on Home yet: Move's Earn lends public tokens, so the line waits until its reply opens private earning. Every reply raises a page Move already has; nothing here is a flow of its own. Linking an account is not a step: linked money is only read, so it starts nothing. The address is its tail, as everywhere: Copy is how it leaves.
- **A thread** (Make private, Add). It reads down: what Casberi asks on the left, your answer on your side, the next step under it. A tap on your answer brings the choices back. A choice is a large reply (`heading24`, `DSBubble.lifted`) and becomes a message (`body20`) once it is said; what acts at the end is `DSAskButton`. A list to search stands bare under its question. What you type goes in one field at the foot, beside the way out (`DSFindSeat`), never in a form. It ends on the thing made, said with its own face. Add's thread stands on the page's black, as Move does; only its first menu is glass over Home (owner, 2026-12-22, reversing 12-21 for the menu alone).
  - **Add, since 2026-12-22.** The choices are a list on glass over Home (see "The + menu is a list on glass"; it was faces, three to a line, until that evening); the sentence is only your reply ("A contact"), in the one bubble size. The thread stays: earlier adds fold to one grey word, "Earlier", and open above the question under a grey day line, and one that still has a page opens it (`HomeAddPast`, this phone only, newest 30). A choice says what you already have ("Change your goal, $500"), and one that cannot be answered yet is not offered: Co-signer stands while you have none; Tacit takes its place once you do. Your pick travels from the menu to its place as your reply, and the question arrives a beat after it with one tap. A sum is typed as a reply, never in a form: the savings goal asks "By when?" with days to tap. Put away on the thing it made, Home says it once under the card and it leaves by itself (`HomeJustAdded`). A list's + is pink, as what is new is. Rows thin out before the foot and under the clock. It ends with "Something else", back to the question. **Every face is one pattern (owner, 2026-12-22):** Casberi asks for the new thing, always a question ("Add who?", never "Here are your contacts"); what you already have of that kind stands under it, ticked, a tap from its page (contacts, linked accounts, wallets you follow, tokens you watch, plans you track, recent notes); the field at the foot makes a new one. In the accounts list "Don't see yours?" is the first row. **One grid (owner, 2026-12-22: "should tokens align centered with the plus button?"):** every list under a question stands `DSTrayFew.inset` inside the page margin, grouped or not, so a row's mark is centred over the ✕ at the foot and starts where a bubble's words start; every row ends in the same + or tick at the same edge; the faces are the ✕'s own size. Round-ups is two replies ("To the next $1", "To the next $5", and "Turn off" in grey), a co-signer is added in the thread by Security's own field (`MoveSecurity.Part.coSigner`), recent notes are slips in Notes' pocket with All notes at its foot (2026-12-23), and the ending's grey words share one line where they fit. A find list under eight rows drops its group names (`DSTrayFew`).
- **Transactions.** Each row is a 40pt round mark (who or what, never the card that paid), a name and its money. The grey line appears only when it adds a fact. A swap shows both sides. A day's repeats fold when they are one act, with one other side and one token. Money in is green and semibold, out is white. Under way is a thread of bubbles. The dotted line's name stands beside its ring and never on either line: it reads both as strokes, so a month that jumped in a day cannot run its riser through "November", and steps left along the line when no height by the ring is clear (2026-12-23). A mark with no logo is a white letter on `fillStrong`, so it stands as bright as the logos round it (it was grey on `fillFaint` and read as a hole).
- **Wallet pages.** Each opens on its answer in one told bubble, with the filter chips under it and one plain line chart. Each section has one gap. A list that does not run by date stands in a bubble, Linked's included (2026-12-22), and the page's one act is your reply under it ("Link an account", as "Follow a wallet").
- **Needs you.** The page is Home's thread, whole (2026-12-22): each ask is one told bubble that hugs its words, its round mark beside it as the speaker (`dsThread`). No section names and no plates; dated asks keep their day over them.
- **Risks.** Watchlist's shape all the way down (2026-12-23, over a Settings-style page, whose one line cut a risk's reason short): the count, its one list on a plate, your one reply ("Mark all as seen"), then a named plate a section. What you rely on was a thread with a warning triangle a bubble (2026-12-10, when its rows stood bare and read as a terms page); on a plate each service wears its own mark, up to three small ones where a risk names three, and its reason is amber until seen, then grey. What is new comes first, over the earlier order (privacy, permissions, threats), which the rest keeps.
- **A token's sheet.** Its figure, its facts whole to a line (`DSFactLines`), one plain white line with nothing under it (the sheet still drew the area until 2026-12-23; Watchlist's line is the same one) and the pill saying which way, then its verbs as your replies at the foot (`DSReplyActs`; they were two bare words until 2026-12-22).
- **Pages pushed from Settings.** A tray pushed as a page (Contacts, Data, Notifications) stands its name where a Wallet page's stands and its rows in the title's column. A two-word switch at a row's end (Off | On, Dark | Light, `AccountSwitch`) is the bar's white pick at that size. A linked app's own acts (Open, Website, Pause) are replies on your side, and the catalog is titled "Link an account". Round-ups rows wear who you paid (`SubscriptionFace`).
- **Move.** It opens as Home with its content swapped in place (2026-12-23, `design/home-wallet-brief/move-literal.png`; it was a stack of cards behind a black Move card, and the two "made the app feel like two apps"). Home's Private card stands where it stood, with its white balance and its four brand cards in balance order; only the amounts become Copy, and the two cards behind keep their shapes without their names. Opened from Public or All, the card turns to Private as Move opens. Under the card, Home's thread: "Public $1,256" as the centred note, Safe as a grey bubble on your side with its mark and Copy (never a green card there), "Make private" in pink with Public's tokens after it, then Buy, Earn, Send and Swap as one row of tiles. No "Receive" or "Move" titles. A token carried to the card is dropped in its empty foot, which says "Drop it here". A tap on a card still opens its lines, and Copy opens it. The tiles are Move's only verb menu: no word list of verbs anywhere (owner, 2026-12-23, it was an old build). A verb's bubble grows into its page (Core Animation). Pages are a pad: From, To and Amount as bare rows (66pt, 40pt marks, `heading24` answers, the fact at each row's end, the unit flipping on a tap), then Ready as paper. The foot names the missing step. Private comes before Public, and a network before its tokens. A chosen thing gets a 40pt mark, a choice a 30pt one. Text stops growing at the first accessibility size.
- **A move's record.** A receipt is paper: the amount leads, then facts as lines with the name left and the answer right. A line is 38pt and a fact that takes two lines keeps air round it, so a white answer never runs into the grey name under it; Ready's paper starts a row's gap under the rows above it (owner, 2026-12-22, of a swap's slip at 30pt and 4pt: "too busy", "practically touching the item above"). Torn paper lifts at its foot: a soft shade over the tear and the teeth a step lighter (`MoveReceiptFoot`, owner, 2026-12-23); no grain, fold or other texture. A finished move wears a stamp in the text ink (Received in green). A move behind its sheet shows a glass bar at the foot between the + and Move, one step at a time (it was a paper slip that tore off, until 2026-12-22); the stamp is the receipt's. One place says a running move: on Transactions and Home its Under way row does, so no slip stands there; on Home the slip comes up only to stamp the landing. A private amount's digits scramble while its proof is made.
- **Receive.** A deck of cards in each place's brand colour, the one place colour names a place. Public stays open, and one private card opens at a time.
- **Sheets.** The thing comes first, then your replies, then what stands around it.

## Bans

- No hairlines, dividers or strokes as separators.
- No plates under content outside the four listed above.
- No `.kerning()`, no all-caps.
- No `.font(.system(size:))`, literal colours or literal animation curves.
- No `Button` styled `.plain`.
- No capsule drawn behind content outside `Design/`.
- No custom swipe `DragGesture` in scrolling content; use `swipeActions`.
- A feed row's swipe actions only read; a write needs consent in its sheet. A setup list (your wallets, names, followed directories) may swipe a row to Remove, as every iOS list does.
- No glows, coloured shadows or halos.
- No controls at the top of the screen.
- No drawn marks or torn edges on Home. The one exception is the grey marker loop, drawn once round a figure that just changed (`HomeFigureCircle`).
