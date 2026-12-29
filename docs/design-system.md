# Casberi design system

What to build with, and the few rules for using it. This page says only what stands today. Why each ruling was made, when, and what was declined are in `docs/design-decisions.md`; check there before bringing back something declined. What the product does is in `docs/product.md`.

A design decision changes this page in the same commit as the code, with the reason in the commit message. Keep it short: a rule goes in only if a screen would break it without being told, and it is written as what is true now, with no date and no "it was".

**The one rule.** Build from the components below. If none fits, add one to `Design/` first, then use it. A screen never draws its own row, sheet, pill or button style (`ds-template-audit.py`). Raw font sizes, literal colours, curves, radii and paddings, and rows that compose no row component, are held at zero (`handrolled-audit.py`).

## Principles: Crafted, in practice

Casberi's four principles, in order, are Yours, Private, Posted and Crafted (`docs/product.md`). These rules are how Crafted is drawn.

**Calm.**
1. Use space, never lines. Nothing draws a hairline.
2. Words are sentence case. No all-caps, no letter-spacing; size and weight carry hierarchy.
3. Allow at most one explaining sentence per screen. Every word earns its place: drop a line the title, chart or row already says. Money, signing and privacy facts get shortened, never dropped.
4. Glass goes on the floating layer only, never on content: what stands over a page that moves under it.
5. Nothing at the top edge. Pickers, scopes and back controls go in the content or the bottom band.

**Polished.**
6. Weight carries a fact (a state word, a figure), never a row's title.
7. No dead controls, no fake status. A figure never claims more than its data.
8. One component per thing.
9. Nothing is cut short with "…". Titles wrap: three lines in a row, two in a thread bubble. A body excerpt is a preview and may stop.

**Alive.**
10. Every button answers the hand. A row or word wears `RowPress`; a disc or a pick (a chip, a switch) wears `PressSpring`; every button that does something is a key (`PressKey`). Never `.plain`.
11. Change moves, it doesn't jump. Picks crossfade on `DS.Motion.standard`, changing glyphs morph (`dsSymbolSwap`), and indicators glide without bouncing.
12. Motion marks an event, once: money in, a goal reached, something read. Never a page opening for the hundredth time. During a refresh, motion is Core Animation, and deferred work waits for a still hand (`GestureGate`). Reduce Motion fades or draws still.
13. The keyboard covers the Move bar; it never lifts it.

## Materials

Every surface is one of four, and nothing stands between them.

| Material | What it is | How it is drawn | Where |
|---|---|---|---|
| **Card** | Yours, or what holds rows | A lit top edge one point wide (`cardEdge`), a black shade on the card behind it (`cardShade`), a flat face | What you hold on Home and Move, every one the same dark with its logo in colour, a page's head card (`DSOpening`), a section's rows (`SectionPanel`), Settings' plate, Account's lines, Receive's deck, the Notes pocket, the widget, a key |
| **Paper** | Handed to you | `DS.receiptPaper`, the amount first, a torn foot that lifts, a stamp; a lit top edge | Every money record (`MoveReceipt`, `MoneyMoveReceipt`). One piece a screen |
| **Bubble** | Said | Flat. Hugs its words, round with no tail (`DSBubble.says`), told on the left, yours on the right and a step lighter | Home's thread, the Add thread, Make private, Needs you, a page's reply. Move's From, To and Amount are your answers, so they are bubbles |
| **Glass** | Floats | The system's glass | The back disc, the bar that says what happened, the hold at Move's foot, Add something's list, a pick while it moves. Never content |

- **A card has thickness, and that is all it has.** No texture, no gradient across a face, no embossed words. A lit edge is not a hairline, since it separates nothing, and a black shade on the card behind is not an aura. In the Notes pocket the foot is the pocket's lip over the last note (`CardPocketLip`).
- **One light.** Every lit edge is lit from the same place, and it follows the phone's lean along the edge (`CardLight`). A phone lying still redraws nothing. Reduce Motion, and a device with no motion sensor, light the edge evenly.
- **A feel for each material** (`DSHaptic`). A card coming forward is soft (`card()`), a key going down is small and crisp (`key()`), paper handed over is the heaviest (`paper()`), and glass says nothing.
- **What you press to do something is a key** (`PressKey`; `keyInside` where the target is larger than the key): Move's four verbs, a page's replies (`DSReplyActs`), a choice in the Add thread, an ask's answer, quick amounts, Copy, a note's Edit. One grey a step lighter than a bubble, one lit edge, one base you can see, four points of travel onto it. A flat one among bubbles is the same grey as a thing said, and nobody takes it for a button. Picked, a reply is a thing you said, and lies flat. Where one of a few is always picked (Home's views, Week and Month, a chart's ranges), it is a bar of keys, the picked one pushed in (`BarFace`). A filter that can be off, an Off | On switch, a row, a word link and a key on the number pad stay flat, and Move's hold is glass that fills, as the doors beside it at the foot are.
- **Bubbles stay flat.** A bubble alone on black has nothing behind it to shade, and depth painted onto one reads as clay. Bubbles never alternate greys, and three full-width bubbles are never stacked.
- **A key** (`PressKey`): has a lit edge and travels onto its base under the hand; one drawn on a card's colour (`keyInside`) is smaller and travels two points. **A bar of keys** (`PressBar`) is keys cut from one piece: Home's verbs and its three views, Earn's Deposit and Withdraw, 25%, 50% and Max, and every pick of one from a few. The picked key is pushed in, never lower down: it keeps its neighbours' top, foot and line of words, and a shade inside its top says it is in. Drawn lower it looked out of line. The Off | On switch stays flat, where depth could not be told at its size.
- **A pick is glass while it moves** (`GlassPick`): the white pick of a two-word switch (Off | On, Move's % | $) lifts to glass as it travels and is white again where it lands. The track stays solid. Reduce Motion and Reduce Transparency keep it white.
- **A tray is solid** (`DSTrayGround`, `DS.surfaceTray`): the grey of a card in front, never glass. A page's words blurred behind a tray's own, and nothing else you read in the app stands on glass. Move's pages are black to the top edge, a request to sign keeps its own ground, and a reading sheet opens full height.
- **Paste stands at the end of the field it fills** (`movePaste`), while it is empty; it is a row only where a name found nothing.
- **One arrow says a row opens** (`.tick` bold in grey), whatever page it is on, and one says back (`FootDisc.back`, `.body` bold).
- **A press lights whole** in `lifted` and fades slowly on a row; a disc or a pick dips to 96%; a key travels. Nothing dims.
- **No auras:** no glows, coloured shadows or halos.
- **A texture must be true to the real object.** Noise, grain and paper white have each been tried and turned down on the black page.

## Tokens

All tokens live in `Design/DesignTokens.swift`, `Design/Color+Hex.swift` and `Shared/Typography.swift`. A number written in a screen is a bug unless it is a drawing.

| Kind | Use | Meaning |
|---|---|---|
| Ink | `DS.textPrimary` · `textSecondary` · `textTertiary` | words, by importance |
| | `DS.pickInk`, words on it `DS.onPickInk` | the picked state and verbs: white on black, black on white |
| | `DS.overArtInk` | words over a picture, a video or a saturated fill; never `.white` by hand |
| | `DS.moveInk` · `DS.newInk` (pink) | the only two things pink says: Move, and what is new |
| | `DS.balanceInk` (white) | your balance: its size is what makes it loud; money in is `confirmInk` |
| | `DS.brandInk` | a glyph's colour; words stay white (`DS.headInk`) |
| | `DS.tint` | charts and in-text links only |
| | `DS.attentionInk` · `confirmInk` · `destructiveInk` | a status word; a glyph or fill keeps the hue |
| | `DS.pourInk` | every fill that isn't a status; colour never says where a thing came from |
| Fill | `DS.fillFaint` · `fillQuiet` · `fillStrong` | the floating layer and wells only |
| Type | `.dsText(.rung)`; glyphs `.dsGlyph(DSGlyph)` | never a raw size |
| Space | `DS.Space.s1` 4 … `s6` 24 · `s8` 32 | |
| Radius | `DS.Radius.card` 22 · `inner` 12 · `glass` 26 · `pill` | below |
| Size | `DS.Face.badge` 20 · `row` 30 · `seat` 46 · `profile` 76; `DS.Hit.min` 44 | a row is a 30pt lead in a 32pt head; an app's or a bank's mark is round at 30 and under, and keeps its own shape only on a sheet's head and a seat |
| Motion | `DS.Motion.standard` · `glide` · `press` · `folder` · `turn` · `slip` · `stamp` · `fade` · `draw` · `swap` · `pulse` · `breathe` · `progress(d)` · `follow` | never a literal curve (`design-motion-audit.py`) |

**Six greys, darkest first** (`DSGrey`, dark theme). A surface takes one of these and never a hex of its own.

| Step | Hex | For |
|---|---|---|
| `base` | `#0e0e10` | a key's base, the farthest strip of a pocket |
| `well` | `#121214` | a list's card, a card you hold on Home and Move, the farthest card of a stack |
| `behind` | `#18181b` | the card behind the one in front |
| `card` | `#1c1c1e` | a key's face, a page's opening, what is said to you, the field you're in, paper |
| `lifted` | `#2c2c2e` | your reply, a press, the picked key of a bar, a note in its pocket, a signer's card on its sheet |
| `key` | `#3a3a3c` | the grey that fills a hold as it is held |

A card you hold is `well`, the same grey as the plate a list stands on (owner: "darker is for sure better"). On `card` the cards were the brightest ground on Home; on `well` they and the lists under them are one material, and a card is told from a list by its lit edge and its shade, not by its grey. A page's opening, a bubble and a receipt keep `card`.

A key is `card`, one step up from the cards it stands by, on a `base` base, and the picked key of a bar is `lifted` (owner, shown both: the cards' own grey and one step up, and took the step up). At `key` the buttons were the brightest things on the page and led the eye before the balance did. In the cards' own grey Copy was lost on its card and the five verbs read as one more card. A key shares a bubble's grey, and its lit edge and its base are what say it is pressed, not read. Copy, a key on a card, comes out at the same grey.

The older named surfaces in `DesignTokens.swift` (`surfaceWell`, `surfaceListRow`, `surfaceRaised`, `gray200`, `gray300`) keep their own values until they move onto the ladder.

**Five pale greys, lightest first** (`DSPale`, light theme). The page is white, and every surface is a breath off it (owner: "all this light mode stuff really needs to be much closer to white that is what will make it special. all this gray makes it look stock").

| Step | Hex | For |
|---|---|---|
| `well` | `#f5f5f7` | a list's card, a card you hold, a page's opening, a field, paper |
| `card` | `#f0f0f3` | a key's face, what is said to you |
| `lifted` | `#e9e9ec` | your reply, the field you're in |
| `key` | `#e2e2e7` | the picked key of a bar |
| `base` | `#d6d6dc` | a key's base |

The order is the dark one's, turned over: page, then card and list, then key and what is said, then your reply. What has thickness is found by its shade and its base, so a card and a key stand nearest to white. A bubble is flat and has nothing else to be found by, so nothing flat is lighter than `card`. Home's page and Move's sheet are the same white, so a card, a list and a field are one grey on both.

**Corners.** What you hold or are told turns at 22 (`DS.Radius.card`, `DSBubble.radius`): a card, a bubble, a tile, a plate. What stands inside one turns at 12 (`inner`): a picture, a well, a small control. What you press is round: a disc, a pill, a bar. A floating glass panel is 26. A presented sheet takes the system's corner. The full-width cards (a page's head, the Notes pocket, a followed wallet's list) turn at 28 (`HomeSlipPaper.corner`), and a brand card at 18 (`HomePlaceBand.corner`).

A grey or a corner is written once, in these tokens, `Design/` included (`token-source-audit.py`). What stood before that check is listed in it by file, and the list only shrinks.

**The type ramp.** Every row in the app is 20 over 15. A new size is a decision: `design-ramp-audit.py` fails a rung not listed in `RAMP_SIZES`.

| Rung | For |
|---|---|
| `heading40` | a head's statement |
| `heading34` | a move's amount and Ready's two sides |
| `heading28` | a lead's large tier |
| `heading24` | a section, a card, and the figure beside it |
| `heading20` | a screen's name, a day, a switcher, a sheet's or tray's title, emphasis in a row |
| `sentence32` | Move's sentence |
| `price20` … `price104` | money, by size; a row's figure is `price20`, medium, every digit, never "$5K"; money in is semibold with its green |
| `body20` · `reading20` | a row's title; body text and reading |
| `subhead15` · `label15` | a row's second line; a fact, label, chip or a tile's word |
| `mono15` · `mono20` · `mono24` · `monoCode40` | addresses and codes |
| `dockCaption10` · `badgeInitial12` | a calendar day's number or a tile's caption; a fallback avatar's initial |

Widgets keep their own `widget*` rungs. A tile is a piece of Home: its ground is Home's page, black in dark, and what stands on it is Home's own material. Wallet is the bare balance over Home's cards, each the dark the app hands over with its logo in colour; what does not fit joins the grey "9 more" card, so the cards still come to the balance. Transactions and Watchlist are lists, so each row is a mark, a name and a figure, never a bubble, and Notes is the pocket, its slips running off the foot. A tile's name is white, since pink is Move and new, and Wallet has none, as Home's balance has none. On a tinted Home Screen a card's face is a thin wash, or it would swallow its words.

## Components

| You need | Use |
|---|---|
| A thing in a list | `DSFeedRow` (lead mark, title, trailing fact) |
| A row that goes somewhere | `DSPushRow` + `DSChevron` |
| A control at a row's end (a star) | `DSPushRowLabel`'s `trailing:` slot; a mark in the words is `Text(Image(systemName:))` |
| A verb, or a way out of a sheet | `DSDoorRow` (a verb is a row, never a pill) |
| A value to copy | `DSCopyRow` |
| A private key or its words | `DSHeldSecret`, clear only while held, with `DSKeyTile` for Copy, QR and Next |
| A setting | `DSToggleRow`: Off | On on the bar's white pick (`AccountSwitch`), never the system toggle |
| The rest of a long list | `DSMoreRow` |
| Money: a token, a move, a holding | `walletListRow()` + `TokenRowLabel`; a holding's line in a card `walletLedgerLabel` |
| A name and its money | `DSLineOrStack` (money never cut: it drops under the name) |
| A fact | `DSSpecTable` + `DSSpecRow` |
| A run of facts under a figure | `DSFactLines`: one line, else two, each a whole number of facts with no dot at a line's end |
| A fact with a sentence under it | `DSFactRow` |
| An item on a checklist | `DSCheckRow` (tap ticks, hold asks; `DSCheckRowTime` for when it rings) |
| Your one line about a thing | `DSNoteField` |
| A step in a process | `DSStepRow` + `DSStepMark` |
| A screen's name | `DSRoomTitleRow` |
| A section | `heading24` at the left edge, no glyph |
| A tray | `DSTray(title:height:)`; its title is a page's name, `heading20` |
| Your co-signer is asked | `SignerRequestSheet`, the one page for it, first ask or tenth: what is being signed, then the two who sign it as cards a step lighter than the sheet (you, signed; its wallet by its icon, waiting), so it is plain why another app opens. Your other wallets under them by their icons. Your card only where your key has signed. The wallet that last connected as your co-signer opens by itself, on every network; you choose one only the first time, or to change it |
| Reading a thing | `dsReadSheet(detent:)` |
| A web page | `DSWebSheet` |
| A filter that can be off, or a pick that may be empty | `Chip`, `DSBubbleChip` |
| One of a few, one always picked | the bar: `DSSectionSwitcher(scrolls: false)`, which `DSRangeChips` draws. Keys cut from one piece, the picked one pushed in, the width of the card it changes. Home's three views are the same bar a size larger. Notes' picks are cards behind one another instead (`NotePocket`) |
| A fact as a pill | `DSStamp` |
| A room's scopes | `DSScopeTiles` |
| Working; loading; empty | `DSSpinner`; `DSSkeleton`; `DSEmptyState`, whose list form is one line in the page's grey bubble, from the left |
| The one explaining sentence | `DSFootnote` |
| Something happened | `ShellChrome.flash()` |
| A Wallet page's answer | `DSOpening` around `DSTypedHead`, its windows on the bar under it. A bubble tapped on Home grows into it (`CardGrow`), one way only, off under Reduce Motion |
| The one verb an ask waits for | `DSReplyBubble`; on Home `DSAskButton`, a white pill |
| A note in the Notes list | A note in the pocket (`NotePocket`, `NoteSlipRow`; `NoteSlip` for a note on a thing). Beside the rail on iPad, notes on things stay bubbles (`.noteBubble()`) |
| What is said | `dsSaid(yours:run:)`: the thread's air, grey and shape, `DSBubble.says()` where only the shape is wanted; slabs, fields, chips and buttons are round at all four corners, `DSBubble.list()` |
| What you can do | `DSReplyActs`: one act is large, several about one thing stand in one line (`line: true`); a page's own pages `DSReplyDoors` |
| The card a list stands in | `SectionPanelGroup` in a `List`, `dsListCard()` outside one |
| A Move page | `MoveReceiptDeck`, `MovePad`, `MoveReceipt` |
| Marks by size; holdings by value | `DSCirclePack`; `HoldingsTreemap` |
| A price over time | `TokenChartView`: one plain white line, nothing under it |
| The iPad | `PadPhoneColumn`; sheets `padSheet()` |

There are three pills only: `Chip`, a choice; `DSStamp`, a fact; and `DSAskButton`, the act that answers an ask. A list row never presents its own sheet: one screen gets one `.sheet`. On the phone a page pushes and a thing rises as a sheet.

## The chat: Messages and WhatsApp are the bar

The test for any screen that speaks: hide the words, and it still reads as a conversation in Messages or WhatsApp. If it reads as a dashboard with odd corners, it fails.

1. **One bubble to a line.** Two bubbles never stand side by side. The empty half of the line is what says who is speaking.
2. **A bubble hugs its words** and stops at about three quarters of the width. Left is told, right is yours, and yours is visibly lighter.
3. **One bubble, one thought, in words:** "You spent $143 today", not a label over a figure. A second thought is a second bubble.
4. **Space shows who is speaking.** Bubbles in one run stand close (`DSThreadRun`, `HomeThread.close`), their shared corners tucked in. No bubble has a tail: side, grey and air already name the speaker. A change of speaker or subject gets `HomeThread.gap` (12). Those are the only two gaps.
5. **A face stands beside the bubble,** at the foot of its run. It says who the bubble is about. Each told bubble on Home is its own speaker.
6. **A tapback is one small mark** on the bubble's top corner, on the side away from its speaker. It covers no words and is never a row of logos.
7. **A centred grey line is a time or an event,** smaller than the bubbles.
8. **A reply stands under what it answers,** on your side: a white pill (`DSAskButton`), and beside it on the same line how many more wait ("8 more need you", amber) or a small grey "Not now".
9. **A bubble that opens a page and has no reply under it ends in an arrow.** What your money did is the one exception: it stands first on Home every day, in the same words, and a mark on it was one more thing beside the cards.
10. **Not everything is chat.** The balance is pinned above the thread. A list you pick from, and a page where you look something up, are lists, as they are in Messages.

## Pages

- **A page of rows has one foundation.** Its name (`DSRoomTitleRow`, never a system title bar), a head card when the page has a figure or something needs you, the page's one act as your reply right under it, then its rows in one card. A list that runs by date (the month's days) runs bare on the page.
- **Your things stand on a plate; what you scroll or search stands on the page.** A plate says these belong together: the wallets you follow, a Safe's keys, your notes. A list by date (the month, Round-ups) or a catalog (Link an account, Every wallet, Every chain) has no plate, because its end is not something to see. In the Add thread every list is an answer, so all of them have one. The name stands over the plate in `heading24`, its count beside it in grey (`plate-audit.py`).
- **Stop and Delete look different.** Stop following, watching or tracking wears `minus.circle`, since nothing is lost. The trash can means deleting.
- **A plate is one card everywhere:** `well`, 22 at all four corners, its top edge lit. The head's lighter grey and 28 corner belong to the head alone, and a tight corner only to the inside of a run of messages, so a list never looks like a second head or a long message.
- **Three gaps.** 18 (`DSRoomChassis.leadGap`) inside a group: head to reply, reply to list. 32 (`sectionGap`) over a named section. `s2` under a section's name, which reads as about 14 from the word to its card. Each part owns the air over itself and none under it, so two parts never add theirs together. The bar that changes a head's card stays 14 under it.
- **Every page off Home has the same foot:** the back disc on the left and Move on the right, both on glass, on Notes, Contacts and a linked account as on a Wallet page. Contacts' search stands between them. Move's own page has no Move, and Home, the root, floats nothing. Move's forms and the Add thread wear the same disc for back (`FootDisc`), never a bare arrow.
- **Every page swipes right to its parent.**
- **One act, one design.** A page's own reply for what Add something adds (Follow a wallet, Watch a token, Track a subscription, Link an account) raises the Add thread at that step.
- **A sheet closes by its grabber.** No "Done" at the top. A web sign-in alone keeps one: its page takes the drag, and leaving early is a cancel the caller has to hear.
- **Every sheet leads from the left.** The thing comes first, then your replies, then what stands around it. A sheet about one thing is the held token's sheet: mark and name on one line, the figure, the facts in `DSSpecTable`, and what you can do as `DSReplyActs` at the foot, the likeliest last. No centred art, no shadow, no door rows. A verb under a sheet's reading is a reply; a list of places or links stays rows.
- **A tray ends on the white pill,** drawn only while it can act.
- **One delete confirm.** Inside the Add thread a delete is confirmed by replies. Everywhere else it is the system's dialog: the title asks, one destructive button names the act, and Cancel.
- **Things arrive, they don't cut in.** Home's bubbles land one at a time, 0.12 s apart. Only as the app opens: back on Home, what you left is standing where you left it. Home's money and its bubbles come together, since a bubble that led the balance read as the page's subject. Add something's list grows from the foot. A verb's page comes in place and Home's cards travel into it (`CardTravel`): each slides to where the page has one and turns into it, the rest crossfades where it stands, and Back sends them home. The card you pick slides up into From or To. They travel because they are the same money: a list that cut in read as another place. Buy is the one page whose cards are not yours, so there the wallet steps aside (`WalletAside`): it slides down off Buy's cards and waits at the foot, its tops showing, and Back slides it up over them. A token Buy sells that you hold is the one card that stays up. Going from Tokens to Gift cards is the same move, one lot out of the wallet's way as the other comes. They never flip, which is Receive's own. Reduce Motion keeps the fades alone. The system zoom transition stays out.
- **A page leaves the way it came.** Contacts, Settings and Link an account open out of their row on Home's plate and close back onto it; the same thread from any other door rises as it fades in and sinks as it fades out, its words gone before Home shows. An app you have linked, picked in that thread, opens straight onto its page out of the row you picked: the thread left first, and Home's list flashed between them. A followed wallet, a linked account and a watched token open out of the row you tapped and close back onto it (`PageGrow`). All risks opens out of the card that held the first few. Back onto Home's list by any door, the page is held until Home stands where you left it (`holdForList`): the screen went black in between. Under Reduce Motion they cut.
- **Back is the question before** (`MoveStepTrail`), on every page a verb raises: Amount goes to To, To goes to From, and the first question goes Home. Only questions the page asked count, so one opened with its token chosen leaves from its first.
- **Fewer words.** A question is as short as it can be and still ask ("Which account?"). A menu line names things, not sentences. A list row has no line that only names its kind.

## Screens

- **Home.** One scroll, and no floating button: the views, the balance, your cards, the verbs, what needs you, then your list. The cards are what you use Home for, so they fill the screen's top and nothing you only look up stands beside them; the list starts under the verbs, in view, so nobody has to be told it is there. Nothing is shrunk to fit.
  - **Your money.** Three keys, the balance, the cards, all loose on the black: you choose, you read, you touch, and only what answers the hand has a surface. All, Private and Public are keys at the top right (`HomeLensKeys`), always in that order and place, Private before Public as in every list of places, the picked one pushed in, no amounts on them. The balance is white (`price104`), with no plate and nothing beside it: on a plate it read as one more card over the cards, and as something to press. Its dollar sign stands at about half the digits' size with its top at theirs (`DSMoneyText`): at their size it was the first and widest thing read and said nothing they did not. Once the balance has scrolled up under the clock it stands there small, at the page's margin (`HomeFigureFollows`), and leaves as the large one returns: on Home's second screen there was no saying what the lists came to. It is the same figure, rolls and hides as the large one does, and is not a door. "As of …" stands on a line of its own over it, only when the reading is over ten minutes old, and that line is there either way so nothing moves. Then what you hold in 44pt rows. Private's places are cards (`HomePlaceBand`), in balance order, the last one's foot round, right over the verbs. The cards of every view fill one height (`HomeStack`): fewer cards are taller ones, never a gap over the verbs, which stand at one point. A pick changes the cards where they stand; nothing slides. **Every card is one dark, and its logo is its colour** (`HomePlaceBand.face`): filled with their brands' and tokens' colours the cards were a lot of colour, All's hues had nothing to do with Private's, and the words went from black on lime to white on purple from one card to the next. On one dark every name and figure is white in the same place, the logo is what a card is known by, and the lit edge (`CardThickness.groupEdge`) and the shade keep each one a card; at a grey surface's fainter edge the top card was lost on the black and the stack seemed to start a card lower. On the light theme the same card is a light grey (`#e2e2e7`): white was the better card on Home's grey page and was lost on Move's white one, and a card is the same on both. A band of colour over a dark body was drawn and passed over: closed, a card is only its band, so nothing was quieter. One card keeps a colour in one list: Starfish where Tacit's row stands beside it in Make private, in Tacit's orange burnt nearly black. It wears Tacit's logo and those rows carry no names, so in the one dark the two were the same row twice; alone, it is dark as the rest are. All's biggest three are cards too (`homeAllCards`), as Private's and Public's are, Linked is a card that opens into its accounts, and "8 more" is a card that opens into rows, its name and figure in the quiet ink: a dozen tokens are never a dozen cards. They stand where Private's cards stand and as tall, so a pick changes only which cards they are. The balance is white on every view: a number that changed colour with the pick would seem to mean something, and green already means a gain. Public is Safe's card with its networks on it: they start shut and one opens at a time, so it stays a card. A card's words take the card's one ink (`cardInked`), quiet ones at 80%, and a status word keeps its own (amber for what waits on you, red for what was refused): on a place's colour it could not, and went white. What opens is uncovered by the rows moving off it (`homeHoldingOpens`), never faded in, and nothing above it moves. **A pick changes the words between the cards** (`HomeCardsPick`): the cards leaving lose their words first, the next cards come over them, then the next words, so two cards' names are never read through each other and nothing slides. **A payment lands on its card** (`HomeCardGives`, `HomeLanding`): the card gives 7pt and the one over its foot follows 3, its figure and the balance roll, and what was gained stands over the balance's first digits in green for two seconds, in the air beside the keys (under the figure the cards begin). **The stack has depth** (`CardDepth`): leaning the phone moves each card up to 4pt by how many lie in front of it, on Home only, where the cards rest; Reduce Motion holds them still. All keeps that height as its list opens. No chevrons on the cards. A chain that didn't answer is named over the balance ("Not counting Base"), because a total that quietly omits a chain is a false number.
  - **The verbs.** Buy, Earn, Receive, Send and Swap, one 56pt bar of five keys under the cards on their edges (`HomeMoveKeys`), round where the bar ends and nearly square at its seams, a white glyph over the word in `label15` semibold (pink there read as an error, most of all beside glyphs in a card's colour). Loose, in the bubbles' grey and shape, they read as things said; one lighter piece is one control. **Open a card** and the keys take it, in every view (`HomePick`): a token on All, a private place, a network of Safe's. A tap opens it in place, and that is picking it, so the glyph on each key that can start from it turns its colour (`HomePlaceBand.glyph`, a step brighter than the card's so it reads on grey; a cool grey for a token with none, a sand for Privacy Pools, whose cream is too near a resting key's white), and that key's page opens there. Closed, they are white again. A tall card pushes the keys down off the screen, so Home slides up as far as shows them, and back when it shuts. The keys stay grey, since five coloured ones read as five more cards, and a key that cannot start from it stays white: colour never promises what a key does not do. A token held in private places alone starts on the place's own pages, and what it earns in under Earn. Linked is other apps' money and "8 more" is several tokens, so those two cards colour nothing; each token in "8 more" does. **Make private** in pink comes under the keys with a token a private place takes, and opens with it answered; at rest it would be a sixth act on Home. **Press and hold is a menu on every row,** the same verbs its page lists; on All it was a second way to pick a card for a while, which few would find and which made one gesture mean two things. They stood behind a $ button on a screen of their own, a tap before anything moved. Four raise their page over Home and its back, from the first question, returns here. **Receive** opens no page: held down, it turns the cards over where they stand (`HomeReceive`, `HomeCardTurn`), each going edge-on and the next coming round, into where you can be paid in the view picked: Private's places, each where its money stood with Copy for its amount, or Public's Safe, open and as tall. Pressed on All, which lists tokens and no place, it goes to Private, and back to All when the key comes up. Safe was a fifth card under the private four, which packed them closer than on any other page and mixed public in with private. The balance, the views and the keys hold still; what needs you and the list step aside, because one thing speaks at a time. A card opens to what it takes, its network, time and fee, and its Copy opens it too; Home slides up to show it whole. **Make private** in pink stands under the keys while Receive is down, with the tokens it can take on Private, whose cards they are carried onto, and open in place as the keys' pages do. Private and Public change which places are shown; the key again or All turns the cards back; so does two minutes away from the app, since Home is your money. The cards never carry Copy at rest: their figures are what you came for. The cards turn one after another, 40ms apart, both faces of each mounted so the stack is never empty, and the balance rolls to the view's as they go. Under Reduce Motion they change with a fade.
  - **What needs you.** One bubble between the verbs and the list, with its speaker's face in the cards' marks' column and its words in their names' (`HomeThread.lead`): one ask, the white pill under it, and on that line how many more wait. That opens them all, each with its own "Not now"; a lone ask has "Not now" beside its pill. It is the only bubble on Home at rest, so a Home without one needs nothing. No title, no arrow and no reactions on it.
  - **The list.** Rows on two plates under the verbs (`HomeListPlate`, `HomeChat.Plate`, `FeedScreen+HomeChat.swift`), the cards' own line (`HomeHoldingLine`): a mark, a name and a figure in the cards' columns. The first plate is what your money did this month: the month, Rounded up, Earned. The second is what you keep an eye on: Following, Watchlist, Risks. On one, what a wallet you follow holds stood under what you spent as if both were yours. Neither has a name. Bare on the page, the rows ran on from the bubbles over them and nothing said where one stopped. **A plate parts under an open row:** the row rounds it off, its answer stands on the black page, and the next row starts the plate again. An answer is cards already, and inside the plate they would be cards in a card. No line parts anything: the plate's edge does. No second lines. **The month leads,** by its name, with what it came to: "December, $1,770". A Transactions row stood over it with today's figure, two rows and two sums for one story; a month's total says more than a day's, and its name reads as something done for you where Transactions was one more place to look. The figure is circled once as it changes. Its mark is its calendar page with today on it. **Watchlist's figure is grey:** you see it every time you open Home, and red every day says something is wrong when nothing is. Colour in the list is for Risks. A third plate, also with no name, holds what you keep: Contacts, Notes, Settings, and Add something in pink, which becomes two rows, Link an account and Follow a wallet, once those are the only things left to add: both bring in money you keep elsewhere, and "something" would promise a list. So white names open what you have and pink verbs bring something in. An open Following and a followed wallet's page carry no Follow a wallet of their own, since the row stands on the same Home. Linked is there only while no card shows it. A row stands only once it has something. A row opens in place onto its module, `HomeThread.gap` clear of the row over it and of the reply under it, twice that from the next row, and tapped again it shuts. It opens where you tapped it: Home moves only far enough to show all it holds, once the rows are still, and not at all when it fits. Opening another shuts it; if you had read past the open row's name, the rows stand as they first did and it opens from there, since a row seen to shut over you threw Home to its foot and then its top. A module is the page's own card and rows (`DSOpening`, `AccountLine`, `DSFeedRow`), never a second drawing of them: the first four, then "3 more" in place, then what it lets you do as a reply. What you scroll or search keeps its page: the month, a followed wallet, a token, a linked account, the whole of Risks; it grows out of its row and goes back onto it. Coming back to the app shuts what was open and shows the cards.
  - **The foot.** Nothing floats on Home. On every page off Home the way back stands on the left, and in the Add thread the ✕ does.
  - **A new account.** Steps, one at a time, each under a centred header: Add, then Make private. An empty account says one thing, "Add money to your public account", with the address's tail and Copy, and Buy with a card as the reply.
- **Add something.** The last row of Home's list. One glass panel over Home, dimmed behind it: each choice a row with its pink glyph on a quiet disc and its name, no second line, no heading and no field. Names are plural. Each leaves the list once it stands in Home's own, where its answer adds one more: the same door in two places is one too many. Linked accounts and Followed wallets stay, since nothing else on Home adds another. The row you tap travels to your side and is your reply; the page goes black there, because a thread needs its page. It opens under the last thing Home's chat said, and what it made lands in that chat as it is put away, so the two are one conversation. Every list a thread offers stands on Settings' plate (`threadPlate`), its group's name over it: some ran bare down the black, so one menu opened onto two kinds of page.
- **A thread** (Add, Make private, Settings). It reads down: what Casberi asks on the left, always a question; your answer on your side; the next step under it. What you already have stands under the question, ticked. What you type goes in one field at the foot (`DSFindSeat`), never in a form. Every list under a question stands `DSTrayFew.inset` inside the margin, and every row ends in the same + or tick. It ends on a white pill, then on the thing made, said with its own face.
- **Settings.** A row on the plate at the foot of Home's list, never a page. "Change what?", then one plate (`SettingsPlate`) of lines with no headers: the name on the left in `body20`, its state in grey and the chevron on the right. A line you tap becomes your reply and its step stands under it on the same plate. A two-way setting is a switch in its row; a choice of many is the next question. A good state is a green word, and only one that needs you keeps its attention ink. Tor is a status word, never a switch: it has no off.
- **The first run.** One screen that plays a twelve-second film, silent, with nothing to press, in three beats: links accounts, shows balances, moves money privately. A tap anywhere leaves early. Under Reduce Motion it is the still bubbles and the slogan.
- **The month** (`FeedScreen+Month.swift`). One card, then its transactions by day, bare. The card is up to six months as bars, each wearing its sum, the one on the page a step brighter; then its lines, Places, Subscriptions and Fees, each opening its page, and what came in, green with its plus, opening nothing. The bars say the total, so no figure is set over them; with one month, or at the accessibility sizes, there are no bars and the figure is said. A bar turns the whole page, title, card and list, to its month: a card about November over December's list would be two pages in one.
- **A transaction.** Each row is a 30pt round mark (who or what, never the card that paid), a name and its money. The grey line appears only when it adds a fact. A swap shows both sides. Money in is green and semibold, out is white. Under way is a thread of bubbles. A mark with no logo is a white letter on `fillStrong`.
- **Wallet pages.** Each opens on its answer in the wallet's card, with its windows on the bar under it and one plain line chart. Each section's rows stand in one card under its name. Risks is Watchlist's shape: the count, its one list, your one reply ("Mark all as seen"), then a named card a section; a reason is amber until seen, then grey. Needs you is Home's thread, whole.
- **Notes.** A wallet's pocket: Text, Voice and Folders are cards behind one another, each note one line at Home's row height, every one the same grey, parted by its lit edge (two greys turn about read as pinstripes), the foot closing the pocket with no act, since nothing writes a note any more. Dark greys, never paper. A note opens to be read, on its sheet.
- **The cards hold still** (`MoveDeck.topAir`). Home, Send's and Swap's lists, Make private and Receive start their cards at one height, From and To alike; the page changes around them. The private cards fill the same space there as on Home's Private. **Private and Public are two groups on every Move page,** Earn's included, each under its word, private first; they are never mixed in one stack by worth. The word stands in the air over the cards, so it moves nothing, and what changes the cards' lines (Earns, How soon, Cost, Limits) stands under them. Move's pages have no title: it pushed the cards down.
- **Move.** Its verbs are Home's keys, its only menu. Pages are a pad: From, To and Amount each a bubble (66pt, 40pt marks, `heading24` answers), a fact row under them in their column. Ready, the whole page is one receipt (`MoveReadyPaper`, its head `MoveSlipFigure`): the verb small, the two marks with an arrow between, the amount at `price40` with its dollars under it, then From and To in the heavier `MoveSlipLine`, each still a tap from changing, then the costs. The amount is the one large thing: as three rows of one size it was lost among them. A swap leads with what comes back. It comes up only when nothing is left to choose, and it comes from the foot, the keys leaving before it and its words printed once it is under them (`MovePaperFeed`); words on a bare page a paper then slid under read as two things. Changing an answer sends it back down whole. **The hold is a key that stays down** (`MoveHoldWord`): it sinks to 96% while the thumb holds and comes up when the move is let go. Between questions the foot says one word at a time, and a bubble with nothing answered is never shown. A line is a short name on the left and one answer on the right, about 32 characters in all, so it never drops to two rows; a cost is in dollars where there is a price, and its parts add up to it. The foot names the missing step. Private comes before Public, and a network before its tokens. Send's From, both of Swap's lists, what pays on Buy and Earn's places are Home's place cards on the page itself (`MovePlaceCards`), private places stacked under the word Private and Safe on its own under Public: no wallet round them, no chips over them, one place open at a time, standing on the same points as Home's, with Sweep small tokens a quiet line under them. Make private asks over the same Safe card, its biggest network open since a token is all it asks for, and the token picked stays alone on the card where it stood. Earn opens on a money card of its own where Move's stands, its places one stack with Private or Public beside each name and a second line on the front card, so a card alone is never a stripe, then Deposit and Withdraw as two of Move's squares, on the seats of its first two (`MoveKey`), their words smaller because "Withdraw" is wider than a square at Move's size; from extra-large type they share the width. Text stops growing at the first accessibility size. Buy's Tokens and Gift cards are a bar of keys like every pick of one from a few (`MoveKindBar`), and no line on a Move page is centred: Earn's pace reads from the left with the rest.
- **Buy's lists** (`BuyCards`). Cards too, where Home's stand: bare rows left Home's cards nothing to go to, and the page cut in and out. A gift card category wears the mark of a brand it is known by (`HomePlaceBand.goods`), since a grey glyph said less than the logo does. A token wears the card Home gives it, in Home's order, with the network and the seller where its balance was. While the wallet is at the foot, Back and the step's word stand on its front card, solid and a step lighter (`footOnCard`): glass there took the card's colour. Past the first list the wallet is put away.
- **A move's record.** A receipt is paper: the amount leads, then facts as 38pt lines with the name left and the answer right. A move stays on its receipt from Ready to the end, public or private: its steps tick under the lines, and a finished one wears a stamp in the text ink (Received in green). A move not seen yet wears none. A move behind its sheet shows a glass bar at the foot, one step at a time, and that bar is the one place that says a running move: Home wears no bubble for it. Finished, the bar goes down into the month's row, which takes the figure as it lands, because that is where the move is kept. **The paper is picked up** when a held move goes: Ready's receipt lifts off the page with a shade under it while the hand is down (`MovePaperHeld`), and the finished receipt gives 3pt under its stamp (`MovePaperGive`). A private move's paper goes into its card and is not lifted too. A private amount's digits turn to dots while its proof is made. Its torn foot is its only tear. A flagged transfer's evidence stands on the opening card, never on paper: a receipt says money moved.
- **Making money private** (`MakePrivateStage`). The receipt takes the place's colour, and only while the act is held and the money moves: the colour is the thing happening, so it is never a receipt's ground at rest, and since no card is coloured it is the one time a place's colour fills anything. The page round it stays as it was, because the receipt is what goes under; the whole page filled was a change of screen. It grows as a circle from the receipt's edge nearest the thumb, with the receipt's own words redrawn in the ink that reads on it, and ends in the place's card at Home's shape. The card comes up from the foot as the work starts, dark as it is on Home, and the colour pours down into it and is gone, so the colour is never a second card. The receipt then stands in the card's pocket, behind its lip, and goes down a notch each time a step is done: how far it has gone in is how far the money has. Sent, it wears its stamp; arrived, it goes in whole, the card gives 7pt and its balance counts up. Done carries that card home to its seat among Private's cards, with Home on Private, because the card you watched is the one you hold. The hold's own fill is grey there: a pink one fought the colour. A move that fails gives the receipt back and the card goes down. Reduce Motion fades each state and nothing travels.
- **Make private's places** (`MakePrivateChat`). A matrix, and nothing but: Hides, Ready, Cost and Earns under logos, with no question and no second line on a card. One thing is on screen at a time, so the question leaves before the cards come. The cards are dealt from the top, each over the last, and the last one landing is felt (`DSHaptic.card()`). A figure that arrives late rolls in where its dash stood. The card you tap is carried up into To (`CardTravel.carry`): it is the card that takes the money, then holds the receipt, then goes home. Under Reduce Motion the cards stand at once.
- **Receive.** Home's cards turned in place (The verbs, above). A few doors off Home open it as a page: the same cards under the words Private and Public. There Public stays open, and one private card opens at a time. No box holds a group of cards, here or on any page.

## Bans

- No hairlines, dividers or strokes as separators.
- No surface that is not one of the four materials.
- No `.kerning()`, no all-caps.
- No `.font(.system(size:))`, literal colours or literal animation curves.
- No `Button` styled `.plain`.
- No capsule drawn behind content outside `Design/`.
- No custom swipe `DragGesture` in scrolling content; use `swipeActions`.
- A list row's swipe actions only read; a write needs consent in its sheet. A setup list may swipe a row to Remove.
- No glows, coloured shadows or halos.
- No controls at the top of the screen.
- No drawn marks or torn edges on Home, except the grey marker loop drawn once round a figure that just changed (`HomeFigureCircle`).
