# Design decisions, the record

The design system as it stood on 2026-12-18, before it was cut to the rules in `docs/design-system.md`. Every dated decision, its words and what was declined are kept here word for word. Read the screen you are changing, and check here before bringing back something declined. When this record and `docs/design-system.md` disagree, the design system wins.

---


**Written 2026-12-05 from the code as it ships.** This is the component list
and the tokens: what to build with. A design decision changes this page in the
same commit as the code, and the reason goes in the commit message. What the
product does is `docs/product.md`.

**The one rule.** Build from the components below. If none fits, add one to
`Design/` first, then use it. A screen never draws its own row, sheet, pill or
button style.

## Principles: Crafted, in practice

The product's four principles (Yours, Private, Posted, Crafted) are in
`docs/product.md`. These are how Crafted is drawn, by its three parts.

**Calm** is minimal and smooth.

1. **Air, not lines or plates.** Blocks are separated by space. Nothing draws a
   hairline, and content stands on no card or plate.
2. **Words in sentence case.** No all-caps, no letter-spacing. Size and weight
   carry hierarchy.
3. **One explaining sentence per screen, at most.** If the controls already say
   it, the sentence goes.
4. **Glass on the floating layer only** (the Move bar, the composer),
   never on content. Toasts are paper, the Move slip's `DS.receiptPaper`.
5. **Nothing at the top edge.** Pickers, scopes and back controls sit in the
   content or the bottom band.

**Polished** is fast, exact and consistent.

6. **Weight carries a fact** (a state word, the next event, a figure), never a
   row's title.
7. **No dead controls, no fake status.** A disabled control looks disabled; a
   figure never claims more than its data.
8. **One component per thing.** Nothing is hand-drawn that `Design/` already
   draws (`ds-template-audit.py`).

**Alive** is responsive and never in the way.

9. **Every button answers the hand.** A row or a word wears `RowPress`; a
   disc, chip, tile or slab wears `PressSpring` (`ds-template-audit.py` D).
10. **Change moves, it does not jump.** Becoming the pick is a crossfade on
    `DS.Motion.standard`, inside the template; a glyph that changes morphs
    (`dsSymbolSwap`); an indicator glides and never bounces.
11. **Motion never waits on work.** Motion during a refresh is CoreAnimation,
    and deferred work waits for a still hand (`GestureGate`).
12. **Nothing moves out of the way of the keyboard.** It covers the Move bar
    and never lifts it.

## Tokens

All in `Design/DesignTokens.swift` and `Shared/Typography.swift`. A number
written in a screen is a bug unless it is a drawing (a chart, a waveform).

| Kind | Use | Meaning |
|---|---|---|
| Ink | `DS.textPrimary` · `textSecondary` · `textTertiary` | words, by importance |
| | `DS.pickInk` (the page's ink: white on black) | the picked state and verbs; words on it take `DS.onPickInk` |
| | `DS.moveInk` · `DS.newInk` (pink) | Move, and what is new: the two things pink says |
| | `DS.brandInk` | a glyph's colour; words stay white (`DS.headInk`) |
| | `DS.tint` (theme blue) | charts and in-text links only |
| | `DS.attentionInk` · `confirmInk` · `destructiveInk` | a status **word**; a glyph or fill keeps the hue (`attention`, `confirm`, `destructive`) |
| | `DS.pourInk` | every fill that is not a status; colour never says where a thing came from |
| Fill | `DS.fillFaint` · `fillQuiet` · `fillStrong` | the floating layer and wells only |
| Type | `.dsText(.rung)` | see the ramp below; glyphs take `.dsGlyph(DSGlyph)`, never a size |
| Space | `DS.Space.s1` 4 · `s2` · `s3` · `s4` · `s6` 24 · `s8` 32 | the Mac's middle three differ; read the token |
| Radius | `DS.Radius.card` 10 · `control` 12 · `sheet` 16 · `widget` 20 · `pill` | |
| Size | `DS.Face.badge` 20 · `row` 30 · `seat` 46 · `profile` 76; `DS.Hit.min` 44 | a row is a 30pt lead in a 32pt head (`DSFeed.headHeight`); 46 is a page head's lead and a face |
| Motion | `DS.Motion.standard` (almost everything) · `glide` (an indicator that names a position) · `press` · `folder` · `turn` · `slip` (paper feeding a line) · `stamp` · `fade` (a highlight letting go) | never a literal curve: one that repeats a token's numbers fails `design-motion-audit.py` |
| Press | `RowPress` (a row or a word) · `PressSpring` (a disc, chip, face, tile) | never `.plain` |

**The type ramp.** One row size, app-wide: a row is **20 over 15** (owner,
2026-12-16, "20/15"). It was 17/12 on most pages and 20/15 on Home and the
Wallet's pages, so a token read at two sizes a page apart; the ramp had said
"five sizes" while it grew to fourteen. `design-ramp-audit.py` check 6 fails
a rung at a size `RAMP_SIZES` does not list, so a new size is a decision,
not a drift.

| Rung | For |
|---|---|
| `heading40` | a head's statement |
| `heading34` | a screen's name |
| `heading28` | a lead's large tier |
| `heading24` | a section, a card, and the figure beside it |
| `heading20` | a day, a switcher, a sheet's title, emphasis in a row |
| `sentence32` | Move's sentence (words, regular weight) |
| `price20` · `price28` · `price40` · `price52` · `price64` · `price104` | money, by size; a row's figure is `price20`; Transactions sizes a row by its share on 20 and 28, the half-or-more row at `heading34` for both name and figure |
| `body20` · `reading20` · `reading22` | a row's title, body text, reading |
| `subhead15` · `label15` · `tile15` | a row's second line; a fact, label or chip; a tile's word |
| `mono15` · `mono20` · `mono24` · `monoCode40` | addresses and codes |
| `dockCaption10` · `badgeInitial12` | the dock tile's caption; a fallback avatar's initial |

Widgets keep their own `widget*` rungs: a tile sizes its text.

## Components

### Rows

| You need | Use | Notes |
|---|---|---|
| A thing in a list (feed item, app, person, account) | `DSFeedRow` | lead mark, a title of up to three lines, a fact trailing |
| A row that takes you somewhere | `DSPushRow` (+ `DSChevron`) | |
| A way out of a sheet, or a verb | `DSDoorRow` | a verb is a row, never a pill |
| A value you can copy | `DSCopyRow` | |
| A setting | `DSToggleRow` | the switch with what it costs |
| The rest of a long list | `DSMoreRow` | |
| Money: a token, a move, a holding | `walletListRow()` with `TokenRowLabel` | one pitch for every Wallet list |
| A line on Account | `AccountLine` | an exception to "no plates" |
| A place on Receive | `ReceiveCard` | a card in the place's colour; the other exception to "no plates" |
| A label and its value (a fact) | `DSSpecTable` + `DSSpecRow` | grey label, white value trailing, 44pt |
| A step in a process | `DSStepRow` with a `DSStepMark` | done, now, next, failed or numbered |
| A name and its money, on one line or the money under it | `DSLineOrStack` | money is never cut: where both do not fit (an SE, the largest text, a long language) the figure stands under the name; `DSFeedRow` and `AccountLine` do this themselves |

A text style scales from the view's own size (`dsText` reads the environment), so `.dynamicTypeSize(_:)` holds where a drawing is sized by something else, such as Round-ups' coins.

### Headers

| You need | Use |
|---|---|
| A screen's name | `DSRoomTitleRow` (`heading34`) |
| A section | `heading24` at the left edge, no glyph |
| A group named by something other than time | `DSGroupHeader` |
| A day | the feed's day divider (`DS.headInk`) |
| A sheet's top | `DSSheetHead` |

### Sheets and trays

| You need | Use |
|---|---|
| A bottom sheet or tray | `DSTray(title:height:)` |
| Reading a thing | `dsReadSheet(detent:)` |
| A web page inside the app | `DSWebSheet` |
| Only one sheet at a time | `DSOneSheet` |

A feed row never presents its own sheet: one screen, one `.sheet`.

A tray at a height detent floats over the system's own dim; the page reading
through at half under its edge is the system's, not a defect (measured
2026-12-10: a title at 255 reads 133 under the Safe key tray, #624).

### Choices, states, feedback

| You need | Use |
|---|---|
| A choice | `Chip`; a time range is `DSRangeChips` |
| A fact as a pill | `DSStamp` |
| A room's scopes | `DSScopeTiles`: one row of bubbles, Home's filter chips' shape (the word in a lifted grey bubble, the pick filled in the page's ink, a verb such as New last; 2026-12-17, owner: "elsewhere aren't these buttons in bubbles"). The glyph-over-word grid is retired; only the dock-style category strip (`strip: true`) keeps glyph over word |
| Working | `DSSpinner` |
| Empty | `DSEmptyState` (draws what would fill it); `DSSkeleton` while loading |
| The one explaining sentence | `DSFootnote` |
| Something happened | `ShellChrome.flash()` (a toast) |
| A screen's main act | `DSActVerb` |

Two pills only: `Chip` (a choice) and `DSStamp` (a fact).

**The design pass's calls (2026-12-10):** every text switch (Transactions' and Fees' Week · Month) stands at the left edge; a section's
count ("4 more") stands on its head, never its first row; In takes "+" and
Out "−"; Statement's month bars are pour ink, this month a step brighter
(`fillStrong`); on a light ground a near-white app mark
multiplies onto `fillLine`; Home draws no category strip for one category.

**Move and Account's calls (2026-12-10):** a verb with two kinds keeps one
title, its kinds a `heading20` switch under it (`MoveDeckKinds`); a door word
in a money column is a verb in `DS.pickInk`, and a count goes on the line;
Earn's head is `DSTypedHead`; every shut Receive card shows its tail where its
address is known (Tacit's none: its three stand on its lines), and a pale card stands a shade darker on a light page, never
edged; Account's accounts wear their Receive mark (`AccountCopyRow(mark:)`);
the Move menu stands on the page's own colour, no blur (2026-12-15).

**Move is one stack of cards (2026-12-15, owner: "its definitely the way to
go"; retires the thread of 2026-12-10).** Under the word Receive, every place
you can be paid is a card in its brand's own color, Private first, then
Public; in front stands the black Move card with Buy, Earn, Send and Swap, A–Z,
one size and one grey. **Black is yours, a color is a place:** Private, Public
and Move are the same black card with the same head, a name and what is there
in grey at the end, so the first two add up to the third. **The balance is
never large here** (owner, same day: between Move and the verbs it read like
"a keypad entry"). Copy is the verbs' own bubble shape (`DSBubble.reply`) in
the card's ink. The Move card never moves: the stack sits on it, a card opens
upward, and a stack taller than the screen scrolls behind it. Once a launch the
cards are drawn up from behind it, never under Reduce Motion. The screen rises
after the page's colour and sinks on ✕, a verb's page rises over it, and the
Move card keeps a small gap of the page round it so it never merges with Public. These bubbles and
cards are the written exception to "two pills only" and "no plates"
(`MoveMenuDeck`, `MoveMenuCard`, `ReceivePlaces`).

**Move's pages speak in bubbles too (2026-12-10, the canvas's B1):** From and
To are each a bubble, as wide as what they say (one with a fact at its end
takes the width), grey at rest and a step lighter while open; each list
section is one round bubble with its head inside (`DSBubbleStack` reads the
heads, `bubbleHead`; a verb row like Paste or Sweep stands loose,
`bubbleLoose`). Bubbles stand inside the page's column, never past it. Move
only: Home, Activity and the rooms keep their bare rows.

**B1's polish (2026-12-10):** a section's name starts on its marks' edge
(`DSBubble.markEdge`); a row that draws nothing never makes a bubble
(`bubbleHidden`); Paste and Swap's slip keep the bubbles' column; light
mode's resting grey is `#ebebf0` (`DSBubble.field`; its sheet is white). The foot's act is a reply bubble, round but
the thumb's corner, as the menu's Send and Swap are. A page's bubbles land
in turn on the folder spring in its first 0.7s (`DSBubbleClock`,
`bubbleArrives`), a field that takes an answer presses once
(`bubbleAnswers`), and each bubble is one VoiceOver container. Reduce
Motion lands and answers still. No zoom from the menu into a page (prd
§232's device crash), and Earn keeps its typed head (D25).

**The chat look, across the app (2026-12-10, canvas "The chat look, across
the app"; user picked A1, B1, C2, D1).** Bubbles speak in Move and in what
the app tells you; everywhere else shares their corner and a larger voice.
- **A1, the paper's shoulders:** every paper (Move's slip, Ready's paper,
  Transactions' and Statement's heads, the toast) has `DSBubble.radius` top
  corners (`MoveReceiptTornEdge.shoulders`); the torn end stays square.
- **B1, larger rows:** every Wallet page but Home stands at the airier row
  pitch (`dsAiryRows`). Its words took a rung up (12→15, 17→20) until
  2026-12-16, when every row in the app went to 20/15 and the bump went.
- **C2, told on Home** (superseded the same day, below): each ask in Needs
  you stood in its own `lifted` told bubble on the plate.
- **D1, your colour, is gone (owner, 2026-12-16: "remove 'color' as a
  setting").** One ink: picks and glyphs are white on black, black on white.
  **Pink says two things, Move and new** (`DS.moveInk`, `DS.newInk`), and the
  Reconnect reply. Nobody chooses a hue.
- **One corner:** `DS.Radius.widget` is 22, the bubbles' own, so Receive's
  cards, Account's plates and every tile turn as the bubbles do.

**One bubble per section (2026-12-10, owner: "home w/o bubbles doesn't
necessarily look cohesive"; canvas "Home: plate or bubbles", B).** The
section's name stands on the page over its bubble, never in it, on every page
as on Home (2026-12-15); a list its page names has no name and still its bubble. Amends prd
§1382's bare panels and §782's no plates. Every Feed and Home section, every
Wallet card stands on one `SectionPanel` bubble (a Transactions day does not, see below)
(`SectionPanel.bubbled`, `#121214`, `DSBubble.radius`), rows bare inside, an
s3 gap between two bubbles. **Three greys, one order (2026-12-15): your
replies `#2c2c2e` (`DSBubble.lifted`), what is said and a page's answer
`#1c1c1e` (`DSBubble.quiet`, `SectionPanel.said`), a list `#121214`
(`SectionPanel.fill`; white in light).** **A page starts at the darkest
(owner, 2026-12-15, later that day):** a page's answer (`DSOpening`), Move's
fields and its lists are `#121214` (`DSBubble.news`), as Home's money is; the
field you are in and Statement's doors are one step up, `#1c1c1e`
(`DSBubble.step`). A slip stays `#1c1c1e`, or its torn edge is lost on black.
**Light has the same steps (2026-12-15):** on the page's `#f2f2f7` an
opening and a list are white, what is said to you `#e3e3e8`, a reply
`#dedee3`. At `#ebebf0` the openings and Home's news could not be seen.
No bubble or card is lighter than `#2c2c2e`. Where it sits takes the darker two, Private
`#1c1c1e` and Public `#121214`. Every Wallet page opens on its own
answer: Positions on what you put in and what you borrowed, two facts and
never a net worth; NFTs on its count over the pieces. A borrow near its line
is amber on Home and on its row, and its row says "Borrowed". A list's
money is `price20`, every digit, never "$5K", and stands on the name's line,
never centred on the row (2026-12-15). A two-line row is 52pt on every page. A balance is whole dollars
(`MoneyClause.whole`); cents are a payment's or a charge's. One section gap under an opening too:
a page whose first list is named takes the head's own foot away. Apps' lists and Account's plates reach
the same edge, their words in the page's column, and every door's chevron is `tick`, bold. Home has no plate under its feed. Needs you is
ONE bubble in the same grey, never one per ask and never a lighter grey.
Wallet pages' rows take `rowAirLarger`. Earn's Deposit and Withdraw stand
under its title as Buy's kinds do. The launch screen and the app's window are
black from the first frame unless your theme is Light.

**Home is a thread (2026-12-10, owner: "the bubbles on the home feed don't
really look like bubbles they just look like cards"; canvas "Home: bubbles,
not cards", A: "lets go with A").** Amends "One bubble per section" for Home
and Activity: a section draws no panel. Each row is its own told bubble that
hugs its words (`DSThreadBubble`, `dsThread`, read by `DSFeedRow` and
`DSPushRow`), the app's mark beside it as the speaker; the section's name is
a small grey label over its bubbles (amber for Needs you). The category
icons stay under the balance. Wallet pages keep their panels: a named set is
a bubble, time and a page's own list run on the ground.

**White on Home is your money and what needs you (2026-12-15, owner, over four
real screens: "it's a bit jarring and competes w/ the stuff in the balance
area").** What apps say is in `DS.newsInk`, a step under white, seen or not;
nothing in the feed is bold, amounts and names included. Declined beside it:
`textSecondary` (the app's name is that grey, and a row reads as read) and
smaller words.

**New is never grey (2026-12-11, owner: "ones that have been seen
are sort of grayed out which makes them hard to read"; "should the most
recent of each item stay on the feed, i kinda think so").** On Home a seen
row keeps the feed's ink; a new row wears a dot and leads its section
(`ActivitySeen.isNew`, `homePerApp`; a dot since 2026-12-14, "Home is a
chat", was semibold words). The thread is Home's
alone: app pages stay lists, so Home reads as notifications.

**Every Wallet bubble is said to you (2026-12-10, owner: "the bubbles on the
wallet pages should have that tear drop kind of pointy edge … so they look
like a chat thing and not just a card").** `walletCard` and Transactions'
Under way's bubbles set the told corner (the foot's leading side; the trailing one is
your reply's, Move). Statement's month bars stand in its opening bubble
(2026-12-15), greys, this month a step brighter, never white.

**Home's thread, polished (2026-12-12, owner: "how do we enhance the
threads on home"; canvas "Home threads polish"; press-to-lift declined: "it
opens the page when you tap").** (Its times, a stamp at the thread's head and
one on each label, left on 2026-12-14.) Rows carry no age (§902). An
ask that is one verb (Reconnect, Finish setup) is answered by a reply bubble
under it, Move's reply shape in the page's ink, doing what the row does
(`ThreadAsk`, `DSReplyBubble`); a state or a count stays the row's amber
fact. Money that came in is green inside its bubble. The bubbles land in
turn on the folder spring in Home's first moments, as Move's pages do
(`DSBubbleClock` on the feed's list, `bubbleArrives`). After a pull, a
section whose apps are still being read leads with the typing bubble, said
by the app asked (`SweepAsking`, ended by the sweep's last slot, 12 s at
most); a new newest landing under it gives one light tap.

**A thread's words take two lines (2026-12-10, owner: "should feed items be
allowed to be two lines long so there isn't so much truncation").** A
message that wraps is a chat's normal, and the mark and padding cost a
thread about 60pt, so one line cut most titles mid-thought
(`DSThreadBubble.lines`). Three would let one bubble grow into a wall.
Ledgers keep one line (§902). The bubble's row ends in a margin, never a
`Spacer`, which wrapped titles that fit.

**Nothing is cut (2026-12-16, owner: "we CANNOT have truncation").** At 20/15 a
row's title and its grey line wrap instead of ending in "…": three lines in
`DSFeedRow` and `BandRow`'s looks, a push row's title and fact two, a
wallet row's name two, a picture's caption whole. A
name beside a word moves the word under the name when both do not fit
(`MoveDeck.placeRow`, `TokenRowLabel`). An excerpt of a body (a note, a
chat) is a preview and still stops. `scripts/truncation-shots.swift` reads
a folder of screenshots and lists every line holding an ellipsis.

**Home's bubble is a notification (2026-12-14, owner, canvas "Home feed
improvements", C: "putting the icon inside the chat bubble ... makes it
read more like a notification and actually is an easier way to read
it").** On Home the speaker stands inside its bubble, as Send's fields hold
their mark: the app's mark at the bubble's leading edge, its name in grey
`label15` over the words, the words still two lines at most
(`DSThreadSpeaking`, `dsThreadInside`, `dsThreadSpeaker`). The mark is 36pt, the bubble's padding around it even (`DSThreadBubble.markPad`). Each bubble opens
on its own colour and name, so the thread no longer reads as one grey
column beside a column of marks. A row whose words already name the app
(Reconnect's app, Account) draws no name. Risks and Transactions keep the
mark beside the bubble. Declined the same day: older rows as a row of
icons, news as a list with only Needs you in bubbles (bubbles stay, for
cohesion with Move), and a time on every bubble (Home shows each app's
newest, so it says little).

**Home is a chat (2026-12-14, owner: "everything left aligned make it seem
not like a chat"; canvas "Home as a chat", E, then H and I: "i think its better").** Nine rules:
- **The balance leads the page, in no bubble** (2026-12-16, "Home is three cards").
  The day's move stands under the figure, quieter: the balance is the one
  green thing on Home.
- **Sections stand 48pt apart (2026-12-15), and Needs you under the doors.**
- **Runs.** A section's bubbles stand 4pt apart, shared corners tucked to 12,
  the point on the last alone (`DSThreadRun`). All share the balance's edge.
- **Your own words stand on your side** (later the same day, over "the
  sections take turns"): what you asked an agent, and what you wrote or saved
  in Life, trailing, a step lighter (`DSBubble.lifted`), no app's name. All
  else leads. The side means something, so it needs no counting
  (`FeedScreen.sides`).
- **Full-width cards are yours, bubbles are the feed (2026-12-16, over "the
  five places answer the balance").** The balance, what you hold, Transactions
  and Needs you share both edges, one grey, one corner.
- **A reply is pink.** Reconnect and Finish setup stand under the bubble that
  asks, the page's one pink bubble (`DSReplyBubble`), and end its run: grey,
  they would read as one more message on that side. (Not on the phone's Home
  since 2026-12-16: Needs you is a card there, its rows open.)
- **A category is a line in the thread (2026-12-17, owner, idea 1: "do it";
  over "a section's name is large and leads").** Centred, grey, how many are
  new in white beside it, as December's line stands over your money, so the
  thread runs on from the wallet into the feed (`ActivityWord.titled`). No
  chevron: a category has no page. Needs you is a card above them.
- **One row shape (2026-12-15, over "one line, not two").** Who, small and
  grey, then the words below (`DSThreadName`), for every app, person, sale
  and picture; an ask's small line is what it asks, in amber. Two shapes side
  by side read as two kinds of thing. A separator never opens or ends a line
  alone (`String.seamBound`).
- **Chips filter the feed (2026-12-16, owner: "i'm not sure the glass pill
  really works, and think the chips may be better … maybe it should filter
  instead of jump"; `homeChips`).** Feed, lit at rest with the whole feed under
  it, then the categories with something in them, one line (`DSBubbleChip`
  `small`; it scrolls sideways where they do not fit). A pick shows that
  category alone, its heading gone because the white chip is its name; Feed, or
  the pick again, brings the rest back. The rows change in place: the old ones
  stand until the new ones are built, then fade off them, never through a blank
  page, and neither the chips nor the page moves (`HomeChipsSwap`; owner,
  2026-12-16: "it jerks around a bit not smoothly", "the screen bounces around").
  **They are not in the page (2026-12-17, idea 1):** where their row stood is
  a section's air under your money; as the feed reaches the clock they drop in
  under it (`HomePinnedChips`, `DS.Motion.glide`; a fade under Reduce Motion)
  and stay, picked or not, rising away when you go back up to your money.
  They retired the section pill, so the bar is Move alone. The first is "Feed",
  never "All": your money's chips lead with All (owner, 2026-12-16).
- **Bubbles are dealt.** In the page's first moments
  each grows out of its corner in turn, as Move's verbs do
  (`bubbleArrives(_:from:)`); never on a scroll, still under Reduce Motion.
- **With only a wallet Home is one screen:** the money, then Latest, three
  transactions at a sale's size (`HomeMessage.move`).
- **A message looks like what it is (`HomeMessage`).** A sale is its amount at
  the words' own size over who paid (money in only: never a refund or a dispute;
  `heading28` only with no feed, 2026-12-15); a
  post, a story or a video with a picture is the picture, one a section, its
  newest; a person is named before their app ("Uma · Slack"). A picture that
  cannot be had takes no room.
- **New is a dot; read is nothing.** A thing you have not seen has one brand
  dot after its name; it goes when you open the thing or leave Home. A
  section that is all new draws none, its count says so (2026-12-15). No ring
  (the circles are gone), no check on what you have read.
- No chevrons on Home ("Home is three cards"), but for the places at rest
  under the money card (2b, 2026-12-17): a line there is a door and says so.

Marks stay inside the bubble: a group chat puts faces outside because few
people speak often, and on Home nearly every bubble is another app. The
category icons never stand above the balance ("no matter what"). Declined:
a time over the balance, the feed sorted by time, your own moves as bubbles on
the right with Move as a message field (Transactions says them already), and
sides by whose item it is (everything connected is yours).

**Home reads like Messages (2026-12-15, owner, canvas "Home feed, more
native": "i like all your changes").** Every row stays in a bubble. Declined
the same day: one width for all ("like a list of notifications"), and people in
bubbles with apps bare ("it looks like it is unintentional").
- **What apps say is a step darker** (`DSBubble.news`, `#121214` in dark), the
  lists' own grey: still bubbles, and the words lead. What needs you keeps
  `quiet`, your own words `lifted` (the balance took the feed's later that day).
- **Say what happened** (`HomeMessage.news`, `happenings`): a thing you watch
  gives way to its app's news, and alone it says its state ("Linea is at Stage
  0", "signed_up · 52 today" only when read today). A chat is who and the last
  message. Never a fact the row does not hold.
- **Plans say when**, beside the app's name: "Calendar · 10:00", "Todoist ·
  Friday". A due date with no hour never shows one. News still has no time.
- **One large picture a section;** every other pictured thing said to you has a
  54pt one at its bubble's trailing edge (`dsThreadThumb`).
- **Two lines in a bubble stand at 22pt,** not the ramp's 25
  (`DSThreadBubble.leading`).
- **An agent still working types:** a Claude Code session Claude says is
  running, heard from within the hour, is told on the left with three dots.

**Home's money leads with its numbers (2026-12-15, owner, canvas "Home
balance", 5d: "lets do it").** The shapes stay; three things changed.
- **Both bubbles take the feed's grey** (`DSBubble.news`). Light grey
  (`lifted`) on Home is what you press, the chips and Move, and your own words;
  `quiet` is what needs you. Amends "the balance keeps `quiet`" and the places'
  `lifted` reply.
- **The balance fills its bubble:** `price104`, stepping down whole as its
  digits grow, in a bubble as wide as the holdings' (`moneyShort` is 0) where a
  message stops 42 short. Its chevron stays.
- **Transactions leads the places:** its name small and grey, its figure
  `price40` in white, semibold (2026-12-15: the balance is Home's one heavy
  number; grey read as switched off), with the day beside it, then the others as lines. The
  marker loop goes round that figure. With no money moved in a week it is a
  line like the rest.
- **Who the day's money was with stands across from it (2026-12-15, owner:
  "yes, three logos").** `HomeDayFaces`: the newest three places and people in
  that figure, `DS.Face.row`, as Transactions draws them, logos before letters.
  Someone with no picture wears the letter or initials Transactions draws
  (2026-12-16: "with the three logos"; a day with no logo left a hole). None
  while balances are hidden, or where the figure needs the room (it keeps two, then none: one of several would read as
  the whole sum's).

Drawn and declined the same day, do not bring back: a chart on either card
(the balance's line or month, days of spending as bars: beside "today" they
read as one day), a thumbtack, a perforated board, the two bubbles stacked
(they are a message and its reply), and a lighter or lit balance card.

Declined the same day: a torn or printed receipt, a cathode tube, a
magazine-cover balance over two lines, and the places as pills (they read as
the filter chips) or as a grid (most people have no Linked or Following, and it
leaves a hole).

**One edge, and what stands in a bubble (2026-12-14).** Every bubble on every
Wallet page stands at Home's margin (`HomeSlipPaper.margin`), so its words
stand in the page's column under the figure. What you hold or watch is in a
bubble (Home's holdings; Watchlist; Fees); what
runs by date is on the page (Transactions' days, Statement's months,
Round-ups, Places' History).

**The left tells, the right is what you can do (2026-12-15, owner, canvas
"Casberi, pushed further": "Yes, build both").** Two halves of one rule, the
one Move's menu already speaks:
- **Every Wallet page opens with its answer in one told bubble**
  (`DSOpening`, at `dsOpeningEdge()`): a small grey label, the figure, one
  fact, the chart. It hugs its words; a chart makes it wide. Retires
  Statement's torn slip and its tear, and Transactions' head on the page.
  Permissions opens on what apps can spend, "Apps can spend",
  and who has no limit in amber.
- **What you can do is on your side** (`DSReplyActs`): grey replies,
  trailing, the likeliest last and largest, as Move's. Permissions' Review
  and Revoke all (a row keeps its own Revoke word), Watch a token, Follow an
  account, Track a subscription, a watched token's Swap and Stop watching, and a post's acts, where
  Share and Open in are the two big ones at the foot, as Send and Swap. Statement's
  Places, Subscriptions and Fees answer its figure in one reply bubble, as
  Home's places answer the balance (`DSReplyDoors`, the one template).
- **One gap under every opening** (`DSBubble.gap`), whatever stands there.
- **Two figures side by side are one size** (2026-12-15): In and Out step
  down the ramp together, then stack. Neither shrinks alone.
- **An app's page answers as the Wallet's do** (2026-12-15): To you, Coming
  up and Following in one reply bubble (`pageDoors`), Share this week as a
  reply. No bare rows over bubbles.
- **A view waiting on its line starts one** (2026-12-15): dots across the box
  and one solid dot at now, never a hole between two views that have theirs.
- **Nothing to count is the figure** (2026-12-15): "No sends yet" over an
  empty Fees, no "$0.00" and no grey rows (§769's shapes are for a list that
  is coming).
- **An ask's money is in the words' ink** (2026-12-15); the small line over
  it is amber. The Wallet's ask says the one that waits, never "4 more in
  Wallet": the row opens them all.
- **The bar's title keeps the page's name** (2026-12-15): a path too long
  for it drops its first names, and the last is cut only when it stands alone.
- **One filter:** a page's windows are `DSBubbleChip`s under its opening
  (`DSRangeChips(bubbles: true)`), never inside it.
- **One line:** a Wallet page's chart is one plain line in the words' ink,
  no wash, a dot at its end; what it is compared with is grey. The
  Watchlist's is white for the token its head names, grey for the rest.
- **The Watchlist says one window (owner, 2026-12-16: "these just don't add
  up").** It opens on today, Home's own figure; 1H, 1W or 1M turns its figure,
  lines and rows together. A row is ticker, change, price: no holding, no small
  line, and the lines' labels are names alone, so each change is said once.
- **A Round-ups row is who or what pair, the day, the change (owner,
  2026-12-16: "you can't even see the whole sentence").** Never the order's
  own sentence or its amount; a send whose change has gone private stays listed
  under its month.
- **A post is one told bubble** (who, words, pictures, its counts in one
  grey line), what it answers on your side over it when the words are yours.

- **Your balance is green wherever it opens a page**, so it
  keeps its colour on the trip; the change under it is grey.
- **What you wrote is never new:** no dot on a trailing bubble, and it counts
  in no section's "N new".
- **A dark logo stands on a lighter tile** than the bubbles' greys
  (`BridgeIconArt.hasDarkEdge`: near black, or a charcoal with no colour).

**The rest of the app answers the same way (2026-12-15, owner, on the
critique's fourteen: "do all").**
- **Every sheet is the thing, then your replies, then what stands around
  it.** Share and Open in are last and large. A thing you read keeps its
  replies in one line under its head (`DSReplyActs(line: true)`). A sheet's
  words, facts and state share the title's column, nothing in the gutter.
- **The figure you tap makes the trip (`FigureFlight`).** It leaves its row
  on Home, grows and lands in the page's opening; going back by the title it
  shrinks home. Only where both ends say the same figure; never under Reduce
  Motion, at accessibility sizes or with balances hidden, and a swipe has its
  own motion.
- **Drag a chart and the opening answers:** Home's balance and the Watchlist's
  figure, change and day turn to the point under the finger, a tick a day,
  and settle back when you let go.
- **Waiting is the page it becomes:** its bubble from the first frame, the
  figure you tapped standing in it (`DSOpeningWaiting`); rows wait in the
  bubble they will fill. Never grey bars loose on the page.
- **Statement's bars are its list, in its opening bubble, untitled:** each month's sum stands on its bar and
  the bar is the door; the months are rows at accessibility sizes only.
- **What is under way is one told bubble,** its amount inside, and it settles
  into its day when it lands.
- **Notes opens as the rest do:** the newest note, Record and New note as your
  replies, All · Folders · Voice as chips.

**Every word earns its place (2026-12-16, owner: "supremely minimal").** The
cut-down Watchlist is the bar. A line goes when the title, the chart or the
row's name already says it ("On Aztec" under Aztec), and a full sentence
waits behind a tap. Money, signing and privacy facts are shortened, never
dropped.

**No walls (2026-12-10, owner: "we don't want cards or pages to look like a
wall. the mix of bubbles and no bubbles is good").** A page never stacks
three full-width bubbles. Its own main list runs on the page
(`walletCard(bubbled: false)`). Risks' What you
rely on is a thread (2026-12-10, owner: "a total eyesore … I want it to be
a joy"): a small grey label, then each risk its own told bubble, the warning
outside as the speaker, its name over its amber reason inside
(`dsThreadLine`), in the panels' grey (`dsThreadFill`). Home's bubbles stay
titles in `DSBubble.quiet`. A ledger row is one line unless its line says a state, the
words' own clause or a non-dollar quantity, never an account name alone.
Places draws its sizes once, over the list (`PlacesHead`): Most money is
the names on the ramp's rungs (17 to 40) by the square root of their
dollars, baselines shared; Most transactions is a list in one bubble, each with its count (no dots);
a tap focuses the head and dims the rest to 28%. History's rows (each
charge) are plain `DSFeedRow`s, and a place that is only an address takes its book name and
`WalletFace` (`PlaceFace`). Subscriptions keeps its five weeks of calendar
(a crowded day is one face with a white count on its corner), drawn at the
rows' scale: a day's face is a row's 30pt face, its number the rows' 15pt
line (2026-12-14). Under it is ONE list of plain rows, no bubble: the next
renewal is a row like the rest, its line saying "Renews in 14 days" in place
of the date, and what the monthly total leaves out is a plain named group
(2026-12-14, retiring 12-11's next-renewal card: two cards with bare rows
between them read as broken). The line under the figure never repeats it. Accounts' one tall plate is a heading and a door on the page,
then a short bubble each for Private, Public, Safes and Following
(`AccountBubble`). The plates are the lists' grey and the bubbles' corner since 2026-12-15
(`SectionPanel.fill`, `DSBubble.told()`), as Apps' are: two pages of lists
side by side had two greys and two corners. It was `#1c1c1e` (four tones compared on screen:
darker lost the bubble's edge, lighter read heavier). A row with its own
look (`BandRow.lookRow`, GitHub's) draws as a thread bubble on Home too.

**Receive's cards stack like a wallet's (2026-12-10, owner: "the receive
cards should be like actual credit cards so you shouldn't see these curves at
their bottoms"; "that makes it look like they are short cards").** Each card
lies over the one above by twice the corner plus 4pt, so only top corners
show and a card reads full size, partly covered; the deck's last card keeps
its round foot. Names take `heading20` and the padding grew, so the stack
fills the sheet. **Receive is ONE deck (owner, same day: "the public and
private section titles could be cards themselves"):** Private and Public are
slim `#1c1c1e` cards in it (`ReceiveTitleCard`, `heading24`), and a card is
one view open or shut, its lines revealed in place (`ReceiveReveal`), so
opening one grows it and everything under it slides as one, at once under
Reduce Motion. **A card has weight (2026-12-11, owner: "the movement could be
better"; "the public Safe one should be taller"):** it opens and deals on
`ReceiveDeck.open` (0.42 s, never `glide`'s snap, and no bounce since
2026-12-14: a reveal stops at its full height, so an overshoot halts dead), a dealt
card rises its last 24pt as it lands, the WHOLE card dips under the finger
(never its words inside a still card), an opened card comes into view in step
with its own growth (`ReceiveDeckScroll`), a tap on an open card shuts it
(only Copy copies), and Public, which never shuts, is one Copy: a tap anywhere
on it dips the card and says Copied, with no hint over the deck,
and Public is at least a credit card's height (`cardShaped`, 216pt). **A card at rest is
its mark, its name and Copy (2026-12-15, owner: "that's what opening the card
is for"):** who can pay it, or what it takes (`ReceiveWords.line`), is on the
open card, and **Copy opens the card** (same day, "copy could open the
cards"), its line led by the address's end while Copied stands. Tacit's Copy is its ETH address any wallet can pay;
its other two are lines in the open card. On Move's screen Public opens and
shuts like the rest, and its card is named Safe. Earn's Withdraw opens as Deposit does: From reads "Choose"
over the places you have money in (`positionRows`), never straight to the
keys.

**Refining the bubbles (2026-12-10, canvas "Bubbles: refine and delight";
owner: "do not do unread dots, you can do the rest"; dots since 2026-12-14).**
- **One grey:** bubbles never alternate greys; the shape and what is inside
  say the difference.
- **Told corner:** a bubble that speaks to you (Needs you) keeps a received
  message's small foot corner (`feedSectionTold`); lists stay round.
- **Press pill:** inside a bubble `RowPress` lights a `lifted` pill inset from
  the bubble's edge instead of dimming (`rowPressReach` for a lead drawn
  outside the button).
- **Every row stands (owner, same day: "i don't want it to fold and say 3
  more. that is work a user has to do"):** a Home section never folds; it is
  one row an app. The peek-then-grow foot is deleted.
- **A day is not a message (owner, same day: "a bubble for a whole day makes
  a long day look weird", "transactions page feels like a regression"):** on
  Transactions only Under way and Needs you are bubbles; the days run on the
  ground as a ledger, each under its name and net. Under way is a thread, not
  a panel (Transactions pass, same day): a small grey label, then each move
  its own told bubble, name and money over the line with its amber state word,
  so no full-width grey stands under the slip's torn edge.
- **Transactions says it once (owner, 2026-12-15, canvas "Transactions
  list", A; over "this is a hot mess"; replaces the quiet ledger and steady
  rows of 2026-12-10):** a row is one 40pt round mark (`DS.Face.ledger`), a
  name and its money, centred on the mark.
  - **The mark is who or what**, always a circle: a shop's own mark or its
    letter, a person's picture or initials, a place, a token. Never the bank
    or card it was paid with, which the sheet says.
  - **The grey line stands only where it adds a fact**: Pending, Private,
    "3 sends", "on Aerodrome", Minted, Approved and what it opens. Never
    Sent or Received (the sign says it), an account's name, a quantity beside
    its dollars, or "No price": a row with no dollars shows its quantity.
  - **A swap says both sides and never folds**: what went behind what came as
    the mark, "+1,240 USDC" over "−0.5 ETH" on the right, in white, because
    the money stayed yours. Two swaps are two trades at two prices.
  - **A day's repeats still fold** when they are one act, one other side and
    one token ("accountless.eth / 3 sends", "3 NFTs / Minted"), the sum on
    the right, opened in place by a tap.
  - Money in is green and semibold, money out white and medium. The day says
    its name and its net alone; small transactions are one grey line of words.
  - A leg of a swap with no money of its own leaves the list, and an approval
    given for it becomes its "on <venue>" line (one with no swap stands). A
    stranger's zero-quantity arrival joins the small transactions; a zero you
    sent stands. Folding never moves a figure: the day's net is read over
    every row first.
  - Transactions only (`WalletRowFold`, `walletSteadyLayout`,
    `walletSteadyRow`); Home, the Mac pane and a followed wallet keep their
    rows, and Under way stays a thread.
- **One pitch on Wallet pages:** the larger air is room a row grows into
  (`WalletRowPitch`), never padding around it, so a name alone and a name
  over its line end at the same pitch on every Wallet page.
- **Status line:** Home's "as of …" stamp ends the change's own line, across
  from "−4.2% today", at the amounts' edge (owner, 2026-12-16, retiring the
  centred line at the card's foot; `HomeArrivalBalance.stamp`). Nothing on
  Home's cards is centred. A live balance prints none.
- **Typing:** a Statement list on its first read is a told bubble with three
  breathing dots (`DSTypingBubble`, CoreAnimation, still under Reduce
  Motion); a list that read and is empty keeps its skeleton rows (§769).
- **A day's net:** a Transactions day that came out ahead says so in
  `confirmInk`; out stays grey.
- **Declined:** unread dots (until 2026-12-14); an arrival "pop" (the row
  already lands with its lead cycle, one motion per moment).

**Notes and sheets, the same day's calls (2026-12-10):** a verb tile's word
takes the unpicked ink, so "New" never reads as the pick; a note's page has
nothing at the top, its date under the title and its way back the dock's
leading seat with All notes beside it, and a bare address on it reads as its
site; a sheet whose one act is Share stands it at the foot, as a note's page
does; a row under a section that already names its state (Refuse Tor) says
only its exception.

**Paper (2026-12-07).** Paper is something you are handed: a receipt for one
move, a notice at the foot. It records what
happened. Charts, comparisons and breakdowns are drawn on the page. One piece
of paper a screen, and only where its lines add up (2026-12-11). On paper:
a transaction's sheet, the slip a move prints, the toast, and
Home's money.
Not on paper: Transactions' head (In, Out, the comparison and its line, off the slip since
2026-12-11), Statement (its slip until 2026-12-15), Places, Fees, Round-ups, Watchlist, Following, Linked.

**Your money is one card, and nothing stands over it (2026-12-17, owner, canvas
"Casberi Home alternatives", A5: "ok on a5"; amends "Home is three cards").**
The doors over the balance "crowd the balance and make it look like we just
stuck them up there". One card (`homeMoneyWidget`, `HomeSlipPaper.fill`) holds
the green balance, its day and "as of", its line, then All · Private · Public
with **Apps and Settings as two bare marks after them** (46pt each, no words;
Settings takes the attention hue while setup waits), then
what you hold. The chips carry **no amounts, for anyone**: the balance over them
is the picked side's, and the marks need the room. **Accounts is called
Settings** (owner: "more conceptually familiar"); the page is the same.
**Risks is a widget** (amber "N new" while unseen, "Nothing new" otherwise)
between Statement and Watchlist; no Apps or Settings widget. The start (no
account, setup pending) keeps its doors row and the figure on the page.
Supersedes below: the balance in no card, the doors as bubbles, the chips'
amounts, and the declined "one card for balance and holdings".
- **The finish (2026-12-17, owner, canvas "One card": "you could build the six
  now").** The marks stand bare, no capsule: in black they read as two more
  filters. The last glyph ends on the amounts' edge, so the card has one edge
  each side. **Apps stays with the money**, not at the head of the feed's
  chips: those draw only while an app has something new, and Apps also
  connects the money apps (Tacit, Wise, Coinbase) that land in this card.
  **A fresh balance is not dated:** "as of" only once the reading is older
  than the holdings window (ten minutes, `homeDated`). **The line has air**
  (12pt over it, 20pt under it to the chips). **One app says its name:**
  Linked held by one app is that app's name over its mark; two or more keep
  "Linked" and the marks two by two.
- **Home as a chat (2026-12-17, owner, canvas "Home as a chat", 3: "ok
  that's fine").** The widgets keep their pointed corner, each one ("the
  widgets look better w/ the pointy corner"); fully round ones were drawn and
  declined. **A widget about one thing wears its mark:** Watchlist the token
  it names, the mark in place of its name ("+2.1%"; a token with no logo
  keeps its name and no mark), Following the faces of the first two wallets you follow (a third cut its name).
  Round-ups wears none: it is a habit, not a token, and a USDC mark there
  reads as a second USDC balance. **Nothing takes a whole row** (2026-12-17,
  over the same day's ticker: the short one is "more appealing"; a full-width
  bar is the least bubble-like shape and ended the thread on a slab): the
  Watchlist stands short, its biggest mover alone. **One ask is answered on your
  side:** with one thing in Needs you and a verb for it ("Open Wise"), the
  verb stands under the card as a grey reply (`DSReplyActs`) and the row's
  line goes; two or more keep their lines. **What is still moving stands
  under your money:** Transactions' own Under way bubble, the same rows in
  the same thread (`homeUnderWay`), while a move runs or a send waits; the
  card's grey "After your send" line gives way to it.
- **A widget's point says whose it is (2026-12-17, owner: "the point could be
  on the right side on one or two of them").** Round-ups, Statement and
  Following are what you did or chose and point right, as your words do;
  Transactions, Risks and Watchlist are told to you and point left. By what it
  is, never by its column (`homeWidgetYours`). Yours also stand a step
  lighter (`DSBubble.step`), as your words do in a thread: white against grey
  in light, two greys in dark (owner: "consider if they should be slightly
  different grays like we do elsewhere", "its your call").
- **Needs you is a run of bubbles (2026-12-17, owner: "needs you items
  should come in like chat bubbles spanning length of content not width of
  screen"; retires 2026-12-16's one full-width card).** The amber label, then
  each ask its own bubble hugging its words, a run with the point on the last,
  "N more" the last bubble when it folds, your reply under them.
- **Apps is a plus, Settings a gear (2026-12-17, owner, canvas "Apps and
  Settings marks").** Beside the chips a grid read as a view switch and
  sliders as a filter for the list under them. The plus adds an app, and what
  you add lands in Linked. Declined: your face for Settings (Move wears it;
  one mark, one meaning) and Casberi's mark (Home is Casberi).
- **A place with news is a bubble; one at rest is a line (2026-12-17, owner,
  canvas "Home wallet, three redesigns", 2b: "the chevrons make it clear it is
  tappable"; "i agree on size follow the news"; checked on a quiet, a normal
  and a busy day, "Three days").** Under the money card, then any ask (Needs
  you now stands directly under your money, `homeWidgetsSection`): the month's
  statement centred, "December $1,262 ›", a line with its arrow
  (`homeDoorLine`, `body20`, 44pt to press). Then two columns
  (`HomeColumns`, the wide one 58%): Transactions leads the wide one, tall
  with today's money (`price40`, 118pt) and slim with an earlier day's
  (`price20`), the day's logos riding its top corner as a tapback does
  (`homeTapback`, 40pt, a third larger than a row's face, two thirds of it
  above the edge so the name under it stays clear, overlapping,
  ringed in the page's ground; owner: "we should also build the tap backs
  bigger … we have room for it"). "Rounded up
  $6.20 ›" is a line under it. Following leads the narrow one, its faces on
  its corner too; without Following the Watchlist takes that place, otherwise
  it stands short under Round-ups (`HomeWidgetShape.columns`; owner chose the
  short one as "more appealing" over the full-width ticker). Risks ends the narrow
  one: amber "N new" in a bubble while something is unseen, a rung larger from
  five, and "Risks ›" at rest. The narrow column starts 24pt lower beside a
  tall Transactions, so no two tops line up. Plus and gear stay in the card,
  never tapbacks: a tapback says whom a bubble is about, those two are verbs.
  Someone you just paid lands on Transactions' corner as a reaction does: a
  beat after the figure turns it pops up from the edge (`DS.Motion.stamp`),
  a fade under Reduce Motion (owner: "2 is good").
  A send of yours still under way stands on your side, pointing right.
  The day stays under Transactions' figure ("today"): without it the figure
  reads as the newest transaction (owner, declining its removal).
  Large text stacks it all in one column. Supersedes Transactions' square,
  its logos at the foot, the widgets in pairs, the Watchlist across a whole
  row and Statement and Round-ups as widgets.

**Home is three cards, and Needs you when something waits (2026-12-16, owner: "these are just superb!"; "i don't
think we want to put holdings on home and then also on a second page, that just
means we failed at it on home").** Balance, what you hold, Transactions, with
Needs you starting under them. Accounts, Risks and Apps stay above.
- **The balance stands on the page, in no card (owner, same day, canvas
  "Casberi, pushed further", B: "ok lets do B").** Green figure, its day, its
  line, in the rows' column on the page's own ground. A card on Home is
  something you press; the balance is a number. Retires the slip, and the whole
  green card of build 1189 ("i kind of feel like that green top part is
  overkill"): never fill a card with that green.
- **Transactions is a square, and its places are widgets (owner, same day: "i
  love this … now its more apparent they are tappable"; retires the one card
  with three columns in it, whose figure stood on its own places).** The square:
  the name, the figure at `price40`, the day under it, the day's
  logos on a row of their own at the foot. Two widgets beside it, the rest under
  it in pairs, an odd one across the whole row (`HomeWidgetShape.rows`), so two,
  three or four places leave no hole. 12pt apart; each presses whole
  (`PressSpring`). Watchlist with the whole row names the next movers too, as
  many as fit; a lone token says its price. Round-ups, Statement, Risks, Following, Watchlist, in that order (Watchlist last since 2026-12-17);
  large text gives each the row. Needs you is a list under them, never a square.
- **More air between two things than inside one (owner, same day: "i want more
  space between elements on the screen so it doesn't feel jammed").** Cards stand
  20pt apart (`HomeSlipPaper.gap`), the holdings' chips 20pt under the balance
  and 12pt over their card (`near`), and a card's words 18pt from its top as from its side (`pad`).
  Every gap was 10pt. The three cards still stand whole on one 402×874 screen
  with three places; Needs you and the feed start under it ("it's just reality
  that the app feeds have to be below the fold"). Judge it on a real phone's
  Home (three places, no Linked), not the demo's alone.
- **One even size.** Every token and place is a 30pt mark, a `body20`-and-up
  medium name and its amount at one pitch (40pt); order says which is bigger,
  never type size (retires §2055's size-is-worth here).
- **One height.** All, Private and Public draw the same card height: a shorter
  list takes the room in its own rows (`HoldingsAssets.placePitch`), so a pick
  moves nothing under it. The card stays and its rows change: one list goes
  before the next comes, and a place opens downward, nothing above it moving.
- **The balance's line** is one plain white 34pt line ending in a dot, drawn
  once a launch. No chart anywhere else on Home.
- **No chevrons (owner, 2026-12-16: "take all chevrons off"; then of the last
  one: "now that transactions is a widget i don't think it needs a chevron").**
  A card opens, and nothing has to say it; a press answers the hand. One
  exception is a state: an OPEN token or place wears a chevron up after its
  name, the way to shut it. A token opens on the places it sits in; the rows
  inside open sheets. Every amount ends on one edge.
- **The doors are bubbles (owner, same day: "i just worry that they seem like
  things to read").** Accounts, Risks and Apps share the row in the widgets'
  card (`DSHomeDoor`): white words, Risks amber while a finding is unseen. Dark
  cards open, the lighter chips filter. Retires the bare grey words.
- **The press says it opens (owner, 2026-12-16: "do all").** What is touched on
  the cards and the doors lights whole in `DSBubble.lifted`, at once, and fades
  slowly, so a quick tap is seen (`rowPressGlows`). One light for a row, a
  figure and a word; nothing shrinks or dims.
- **One chip size.** All · Private · Public and the feed's chips are both
  `DSBubbleChip` `small`. The doors stand close under the clock.
- **Shared edges.** All four cards are full width, words at one left pad.
- **The balance's date is one a pull can clear (owner, 2026-12-16: "i just
  pulled to refresh … but then says 'as of 10h ago'").** Tacit is read only when
  your co-signer opens it, so its date stands on its own row under Private and
  never on the balance; every place a pull reads still dates the whole.
- **Under the balance, the day's percent and nothing else (owner, 2026-12-16:
  "it should just say plus or minus like for the day percent change"; retires
  "−$136 since Dec 3").** "−4.2% today", grey, over the same tokens the card
  lists, Tacit's included; Private and Public say their own.
- **The balance follows the pick (owner, same day: "should the balance line
  change if user taps priate or public or all?").** Private and Public roll the
  figure to their side with its own day and line, at the size the
  whole balance sets, so nothing under it moves; the lit chip drops its amount
  and the others wear theirs. Back on All when you leave Home.
- **Linked leads All:** it is most people's largest line, its four apps' marks
  two by two in the mark column.
- **The places stand side by side** (owner, same day: "make the transactions
  card like the balance one eg the items horizontal", then "need to be bigger somehow"): a `label15` grey name
  over a `price20` figure, the size of the holdings' amounts, three on one line, four as two pairs
  (`HomeAbreast`); none is "$0". A figure says what it counts in small grey
  words after it, as Transactions says "today": Statement "$1,252 Dec",
  Round-ups "$3.22 Dec": what you rounded up this month, back to $0 on the
  1st as Statement is, lowered by neither a move nor spending; what is set
  aside and when it goes private is one line on its page, with no bar (owner,
  same day: "is it clear that 1252$ is in
  Dec"). Never "/Dec", which reads as a rate.
- **(Retired 2026-12-17: now a run of bubbles, above.) Needs you was a card of yours, under Transactions (owner, same day: "in a
  way its odd that needs you looks like feed but isnt part of the feed";
  `homeNeedsCard`).** A small amber label, then a row an ask: the app's mark, a
  `heading20` medium title saying what waits ("Wise is holding £200"), a grey
  line saying whose or what ends it. Past four, three and "N more", opening in
  place. A loan near its line is one. What stands there stands nowhere in the
  feed; with nothing waiting there is no card.
- The balance card's foot speaks only while your own send is being checked.
- **WETH is ETH's mark inside a grey disc** (`AssetMark`), everywhere, so it
  never reads as ETH twice.
Declined the same day: a map of the money on Home, one card for balance and
holdings, "Tokens" for the first chip, sizes by worth, and percentages, small
charts or sorting on the rows.

**Home's five places were an index (2026-12-14 to 2026-12-16, owner, canvas "Home as a
collage", 1: "lets ship 1 … but make the values gray").** Transactions,
Statement, Round-ups, Watchlist and Following stand under the balance, above
the category icons: a `body20` medium name, the figure grey.
Later that day they moved into a reply bubble and the dots went ("Home is a
chat"). One line while it fits; at the largest sizes the
figure goes under its name. Declined the same day, each built or drawn: the
places on cards in a wallet (every colourway "unpolished"), a collage of
objects (a till receipt, a calendar page, a punch card, a ticker tape, a
photo strip; seen on the simulator, "too cute and doesn't really help"),
tear-off tabs, rows led by small objects (they compete with the category
icons), the index in a dotted ticket outline, and two slips.

**No tear, no loop (2026-12-14, owner: "people will laugh if we ship this
version. lets do as you say, no torn marks and no sharpie").** The slip is a
card with rounded corners. Tried and
pulled the same hour: a grey hand-drawn marker loop round the places, in
white, grey and chalk, and a clean line on the sides and foot. Do not bring
back a drawn mark or a torn edge on Home.

**The marker loop is a moment, not a fixture (2026-12-14, owner: "literally
around the transactions line when there is a new transaction and the amount
changes", in the same release).** `HomeFigureCircle`: when Transactions'
figure on Home differs from the last one you were shown, a grey loop
(systemGray2, 2.5pt, a fixed wander) draws itself round it in 0.7s, holds,
and fades; under Reduce Motion it fades in whole. At rest nothing is drawn,
so the rule above stands. It is the only drawn mark in the app, on two
figures: that one, and Round-ups' the once its money turns private
(2026-12-15, below); a masked figure is never circled.

**Round-ups says it went private (2026-12-15, user: "i do think it is
confusing").** A move emptied the row to "$0.00 of $10", which read as money
gone. It says "$10.40 now private" instead, circled once by the marker, until
you open Round-ups or the next change lands.

**It prints when money changes, never on open (2026-12-12).** Money in, and
your own send once its slip has torn off, bring the new figure up in one
pull; "After your send of $20 · checking" prints at the slip's foot until a
read shows it. One piece of paper for one event. Reduce Motion fades.

**The toast is a notice on paper.** On the phone it stands at the foot's
left, clear of Move, on `DS.receiptPaper` with the torn edge; a failure's
words take `DS.attentionInk`; one with an action holds five seconds.

**The slip.** A move behind its sheet prints a slip (`MoveSlip`): its name
keeps its own line, the stamp lands where the last step stood, it holds four
seconds, a pull down puts it away, and no tiles rain over it. With Home in
front it stays only 1.2 seconds past the stamp: Home's slip takes the result.
On Transactions there is no slip (2026-12-15): Under way's row is the move, and
only a failure comes back as one. Its last line stands just over the home
indicator, no empty line under it, and its head is the pair or the amount,
never "Swap" or "Send".

**Motion marks an event, once (2026-12-07).** Money in, a goal reached, a
month changing, a price moving, something read. Never a page opening for the
hundredth time: no count-up on a figure you open daily, no confetti. A
lookup page (Places, Fees, Linked, Subscriptions) has none.

### Figures and pages

| You need | Use |
|---|---|
| A room's head and its geometry | `DSRoomChassis` |
| Marks by size | `DSCirclePack` |
| Holdings by value | `HoldingsTreemap` (grey tiles, a stronger grey when pressed; the day is its corner arrow, never the fill, 2026-12-14); words by count `UnitTreemap` |
| What you hold, on Home | `homeHoldingRows` (`HomeHoldingsCard`, `HomeHoldingLine`), its rules `HoldingsAssets`; the balance's line is `HomeBalanceLine` |
| A page's own pages, or any list of doors under an opening | `DSReplyDoors`: one reply bubble, name, grey figure, chevron |
| A price over time | `TokenChartView` |
| A Move page | `MoveReceipt`; amounts and sides `MovePad` |
| A Wallet page's head | `DSOpening` around `DSTypedHead`, its windows `DSRangeChips(bubbles: true)` under it |
| What you can do on a page or a post | `DSReplyActs` (`walletReplies` on a Wallet page) |
| The iPad | the phone's shell scaled by `PadPhoneColumn`; sheets `padSheet()` |
| Home on the Mac (not shipped) | `DSHomeCard`, `DSHomeDoor` |

## Bans

- No hairlines, dividers or strokes as separators.
- No plates, cards or elevated surfaces under content (except Account's lines and Receive's cards).
- No `.kerning()`, no all-caps.
- No `.font(.system(size:))`, no literal colours, no literal animation curves.
- No `Button` styled `.plain`.
- No capsule drawn behind content outside `Design/`.
- No custom swipe `DragGesture` in scrolling content; use `swipeActions`.
- No glows, coloured shadows or halos.
- No controls at the top of the screen.

## Built by hand today

A count on 2026-12-05 of Screens, Shell and GenUI, corrected the same day:
row views that lay out their own row instead of using a row above. Several
that first looked hand-built already compose a component (`AccountFactRow` is
a `DSPushRowLabel`, `FactRows` a `DSSpecTable`, `MoveCostRow` a
`MoveReceiptRow`) and are off the list. Where the rest go:

| Becomes | Hand-built today |
|---|---|
| `DSSpecRow`, or decide | `MoveFactRow` (Move's own facts), `CheckReadingRow` and `WalletbeatAttributeRow` (a fact with a sentence under it) |
| `DSStepRow` | `BridgeSyncStatusRows`, `AgentActiveStatusRow` |
| `DSFeedRow` | `AccountRow`, `AccountRosterRow`, `PlainAccountRow`, `AddressBookRow`, `FollowingRow`, `ConnectWalletRow`, `SourcesCategoryRow`, `NoteTaskRow`, `NoteTagRow`, `NoteFolderRowChrome`, `ReplyingToRow` |
| `DSPushRow` | `MoveChoiceRowLabel`, `MoveDeckRowLabel`, `ImportPickRow`, `BridgeSearchResultRow`, `SourcesQuickRow`, `FeedStartRow` |
| `walletListRow` + `TokenRowLabel` | `WalletHistoryRow`, `WalletTokenRowLabel`, `WalletTokenFoldRow`, `WalletSubscriptionRow`, `RoomHoldingsRows`, `WalletRowValue`, `AgentSpendRow` |
| Decide (agent output) | `GenRow`, `GenTxRow`, `GenStatRow`, `GenAgendaRow`, `GenMailRow`, `GenPostRow`, `GenSkeletonRow`, `SoloRowTile` |
| Stay (dock chrome) | `DockFolderRow`, `DockSpringRow` |

Also drawn by hand outside `Design/`: 11 system font sizes, 37 literal colours,
48 literal opacities, 45 literal animation curves, 20 literal corner radii,
42 numeric paddings, and 48 `.sheet(` calls in 27 files.

**Deleted 2026-12-05 as unused:** `DSDayHeader`, `DSBarList`, `DSBarFigure`,
`DSPathStack`, `DSBackdropBlur`, `MoneyPlateRows`, and the dead rows in Move,
GenUI, Settings and the Wallet; `DSScreenHead`, folded into
`DSRoomTitleRow`. `PrivateStepRows`, `MoveStageRows` and `AztecWayInRows` now
draw through `DSStepRow`/`DSStepMark`.

## Decided

1. **Row size (§2081):** a row is a 30pt lead in a 32pt head; 46pt is a page
   head's lead and the faces.
2. **Type ramp (§2083, 2026-12-16):** rows are 20/15 everywhere; six headings; `heading52`, `heading44` and `stat24`
   are deleted.
3. **Plates:** two exceptions, Account's lines and Receive's cards (2026-12-09); `MoneyPlateRows` is deleted.
   Receipt paper is not a plate: Move's receipts and slips. A Wallet page's
   opening bubble is not one either (`DSOpening`, 2026-12-15).
   **One piece of paper a screen (2026-12-07):** paper is the page's
   document, the record of your money, never its list. Transactions' days
   are off the paper (`DaySlip` is deleted); Linked's head is type alone,
   no map; Home's one surface is the feed's panel.
   **A typed head is `DSTypedHead` (2026-12-07):** a grey caption, the
   figure at `price40`, one grey line, any but the figure optional.
   Linked's, the Watchlist's, Following's and a followed wallet's compose
   it; none is drawn by hand.
   **Home's eight lines (2026-12-07):** Public, Private, Linked and the five
   doors are one flush block, `heading20` medium at `homeSideLinePitch`
   (34pt); a balance's figure is medium white, a door's `body20` grey. The
   places row over the balance is `DSHomeDoor`, a bubble each since 2026-12-16.
   **The balance is the one loud thing (2026-12-09, user: it "doesn't feel
   special. everything around it is white and bold"):** green
   (`DS.balanceInk`), everything around it quieter. Nothing beside it wears
   green: the Watchlist line's change is grey on Home, its sign saying up or
   down; the Watchlist page keeps green and red.
4. **Push or sheet (§1321):** on the phone a page pushes and a thing rises as a
   sheet.
5. **Lists and lines in Move (2026-12-05):** every row in a Move token list is
   one row (2026-12-08): a 30pt mark, the name, its grey word on the same
   line, dollars trailing in white at `price20`; a place (a network, a
   private place) wears it as its tokens do, starts open and never dims, and
   a tap folds it away. Private stands before Public in every list that has
   both. **Each place is its own bubble** (2026-12-12), pointed as a told
   bubble is, with Private and Public as words on the page over them. Two mark sizes in Move, never a third: 40pt for what you chose
   (the fields), 30pt for a choice (a row). One axis under the fields:
   a row's mark is centred under the fields' mark and its words start
   where theirs do (`moveListLead()`); a place's tokens start at the
   place's name; the amount always wears a lead, so its word keeps that
   column. Two row shapes: a token or a place is one line (name, grey
   word beside); a person, a merchant or a category is the name over its
   grey line. Send's app tiles wear the fields' 40pt. Sweep's slip stands alone: its
   tokens are Under's list, and under the page only when there is no slip.
   A Move list row's words stand one
   gap after its mark (`MoveReceipt.listColumn`); an open place's tokens indent
   under its name. A receipt row's words stand where the words above them do:
   under chip lines (a grey word in the label column, its answer a pill) at
   `MoveReceipt.wordsColumn`, and under the pad's two sides at the same
   column, where the sides' words and a pad line's answer (When's Now) stand. A chip line says so itself (`MoveChipLinesKey`), so
   every Move page follows (`MoveReceiptDeck`, Send's own deck). A send to a
   payment app (Peer, §2034) is a pad too: From is USDC (Base on its badge),
   To the handle on its app's mark; a handle left unpicked on Send's own pad
   says Next, which carries it and its dollars to that page. No receipt row
   stands without a lead: a fact with no token, network or app mark takes its
   glyph (`MoveFactLead.glyph(forFact:)`: This iPhone signs, the route, the
   time, the cost), and Shield wears its own mark (`brand-shield`). Every receipt
   row is one size (`heading20`): none leads larger. A receipt row's mark stands centred
   under the pad's marks, and a side's open list stands in its pill's edges
   (`chipInset` either side): its marks under From's word, its figures under
   the pills' marks. Search types at the pill's answer size (`heading20`).
6. **The pad's sides are one well (2026-12-05):** From over To as two rows of
   `MovePadWell`, each its grey word, its answer and its mark at the end; a
   thin gap between them (never a line) with an arrow on it. The open row is
   the search: its word turns the pick's ink and the field types where the
   answer stood (`MovePadFieldRow`); a tap on the word shuts it. A choice
   alone (When, Category) is the same row by itself. Send, Swap, Buy, Earn
   and every `MoveReceiptDeck` page draw it. Once the sides are said (the
   review), When stops asking as From and To do: it is the first fact row, a
   clock, its answer in white with "When" under it, no chevron, at the facts'
   pitch; a tap opens it (user, 2026-12-05: "stick with white"). Opened,
   When keeps its word in its well as From and To do (`MovePadFieldRow`, no
   magnifier); its figure carries no %, the % | $ switch says the unit once.
   The amount's note says "You have" before a digit and after it. A warning
   of one sentence is a row and ends without a stop. The check's row is its
   verdict over "Simulation".
   **A move's receipt is a strip of paper (`MoveReceiptPaper`; user,
   2026-12-05, of the canvas "Review turns into a receipt": "i like the
   receipt with dark paper"):** one plate (`DS.receiptPaper`) with a torn end,
   a degree off straight, the amount leading, its facts as lines, name at the
   left and answer at the right, set close (30pt; "collapse the lines so
   there is no space"). A move that is over wears a stamp, its past word
   ("Swapped") in the status green inside its own outline, and then the line
   under the amount does not say the word again; a move still waiting or not
   seen wears none. The explorer's door is a line of the paper, never a
   barcode. When a move lands in Move the paper feeds up out of the foot in a
   printer's steps, a tick as it comes, tears off, and the stamp lands with
   one thump; what comes next (Name, Send again, See in your activity) shows
   under it after. Opened later from Activity it is the same paper, still.
   The paper and the stamp's outline are the two exceptions to "no plates"
   and "no lines", here only. A receipt's ends join with an arrow, as the
   review's sides do.
   **A move behind its sheet is a slip of paper (`MoveSlip`,
   `MoveStepCapsule`; user, 2026-12-06: "you will never see the receipt b/c
   we made it so transactions finish in the background", then of the mock
   "the toast is paper from the start": "that is great!").** No glass toast:
   the receipt's paper comes up out of the bottom edge of the screen, left of
   Move. Its head is its mark, what moves and to whom ("120 USDC", "To
   ana.eth · Base"; a swap its pair), never the word "Move" (user,
   2026-12-06: "nobody knows what that means"; the subject is kept for the
   run once Move's sheet closes), then ONE line: the step under way, the
   pick's dot before it and its seconds after; one waiting on you is pink,
   a failure amber with its reason and Try again (user, 2026-12-06: "only
   one thing should show at a time eg when checked is done it is replaced
   with signing"). Each new step pushes the last out of its place with a
   tick.
   The top is a clean rounded edge. Landed, the stamp lands beside the
   amount and the paper gives under it; when it began and "Details" print
   under; then it lifts off its roll (the roll drops away, teeth showing
   where it left), rests two seconds and falls. A tap opens that move's
   receipt once the wallet has read it, Activity until then and while it
   runs; a failed slip stays and its tap tries again. Under Move's open
   sheet the toast's words say it instead.
   **Ready is the same paper (user, 2026-12-06, of the canvas "Ready as the
   slip"; `paperOn`, `\.movePaper`).** Once Send, Swap or a gift card is
   answered (and Sweep, 2026-12-07: "Yes, paper"), the page under its title
   is the paper, come up from the foot:
   the two sides as the pad says them (mark, word over answer, `heading34`),
   then every fact a printed line, name grey at the left and answer at the
   right, no marks down the left ("i do prefer how it doesn't have all those
   icons"); a warning is a line in its ink; the steps keep their ticks. The
   hold is at its foot. The paper is as tall as its lines and ends in the
   slip's torn teeth (user, 2026-12-06, of the canvas "Ready page as a
   receipt": "i like A"; run to the floor it read as "a big slab").
   **A money record's sheet is who, the paper, what you can do, your
   history with them (user, 2026-12-07, of the canvas "Activity and its sub
   pages"; `MoneyMoveReceipt`).** The head is the other side, its mark and
   name on one `heading24` line (a door to its address card when it is an
   address), then when. The paper is the amount at `price40`, what it was
   worth or for under it in grey ("$1,590.00", "for 1,240 USDC", "€141
   arrives"), and only lines the head and figure have not said; no
   "Amount" label. A Wallet move prints as the sheet opens; a charge, a
   bank row or a bill (`moneyPlainReceipt`) lies as handed over. A balance
   reading keeps its head.
   **The stamp is the paper's ink; green is money in (user, 2026-12-07,
   reversing 2026-12-05's green for every success: "yes change move's
   too").** Sent, Swapped, Paid and Moved are `DS.textPrimary`; Received,
   with its figure, is `DS.confirmInk`. Move's own receipt and slip take
   the same default. A move not over wears no stamp: its state word, in its
   ink, stands where the stamp will land.
   **Verbs stand under the head's alignment (user, 2026-12-07).** A
   receipt's head is left, so its verbs are; only the centred
   `MoneySheetHead` centres them (`moneyHeadCentred`, the one answer).
   **A sheet's history is named for the other side:** "At Whole Foods" with
   the month's total ("$84.20 in December") over the last visits, any
   month; "With Savings" and how many moves; "ETH trades".
   **Every Move page is the template (user, 2026-12-07: "make sure nothing
   is handrolled").** The private pages (Privacy Pools, Railgun, Aztec)
   take Ready's paper through `MoveReceiptDeck(paper:)`, one shape
   (`MoveReadyPaper`); a move into a private place is the pad's two sides,
   what leaves From and the place To; the amount leads with its unit's disc
   under From's mark. Every field on Move is one bar (`moveFieldBar`) and
   Paste an address one row (`MovePasteRow`).
   Paper, the slip, the toasts and Account's plates are
   one colour in dark (`DS.receiptPaper` = `SectionPanel.said`, `#1c1c1e`).
   **The pad's rows are taller, the word over its answer, the mark leading
   (user, 2026-12-06, of pad D: "D for sure").** 66pt rows (a choice alone 56, so the keys keep their room), 40pt marks,
   `heading24` answers; the open row's magnifier stands where the mark
   does. The list under it speaks the pad's language: a group's word
   ("Public", "Private") is grey `label15` as From and To are, a place is its
   40pt mark, its name (`heading20`) over its grey word, its total plain at
   the right.
   **The amount is a row of the pad, as When is (user, 2026-12-06: "like
   how 'when' is?", "yes"; retiring §2076's large figure).** "Amount" over
   its figure, `heading24`, the last row of the From and To well (user,
   2026-12-06: "yes do that"; When stays apart, under it); open, the word turns the
   pick's ink, the caret stands in the figure, the figure in the other
   unit at the row's end. The keys stand on the foot. Send,
   Swap, Buy, Earn and every private page draw it (`MovePadAmount`).
   **The pad's rows stand on nothing (user, 2026-12-06, of the canvas "A2,
   four looks": "lets do bare"; retiring the well's fill).** One column of
   leads, every word starting together (`MovePad.leadColumn`): a side's
   mark, a faint disc with a glyph where there is none (When's clock, the
   open search's magnifier), the amount's unit small in its disc. Only the
   open row takes a fill, `fillFaint`, rounded whole. The arrow stands
   between From's and To's marks. Each row's fact is at its end
   (`MovePadFact`: a grey `label15` word over a `heading24` figure, amber when
   it stops the move): "You have" on From, "You get" on a swap's To, and on
   the amount the figure in the other unit, a tap flipping to it (retiring
   the $ | token switch on Send and Swap, and since 2026-12-08 on Buy, the
   private pages, Earn and Tacit: `MoveUnitFlip`, one control on every
   Amount row; a dollar token shows none, by `MoveSentence.isDollar(symbol:)`
   alone).
   **Every Move page keeps public Send's manners (2026-12-08).** The foot
   names the step still missing, grey ("Choose an amount", "Choose an
   address"), never a grey Hold that says nothing. An act that spends is
   held, gas and fee top-ups included. Ready, working, done and failed
   cross over on `DS.Motion.standard`. A failed move fires
   `DSHaptic.failure()`. Back is off while a move is working. Confirm with
   Face ID wears its glyph. A typed figure is grouped. A group's name in a
   list under the pad is the pad's grey word (`MoveListHeader(quiet:)`). On
   the paper, "Checked with" is a name over one source a line, and a line
   that wraps keeps the lines' air. A warned act stands alone in the foot. Done folds the page into Activity on
   every page (`MoveDone.fold`); Share stays public Send's alone, since a
   private move's words would name what was kept private. A foot word that
   is too long wraps to a second line at the right; it never cuts.
   **A limit order, answered, is the paper too (user, 2026-12-08: "please
   fix"; amending "a limit order keeps its lines").** What leaves and at
   least what comes back stand large, as a market swap's sides; its price
   ("ETH at $4,042", a door to When), today's price, Until (a door) and
   CoW's fee are the paper's lines; Hold to place is the foot's. Its lines
   stay while something is still being chosen. A batch keeps its lines. No caption under the well.
   **A private move's amount goes to dots, then back
   (`MovePrivateCover`, `MovePrivateDots`; user, 2026-12-20: the spinning
   digits "look like an error", "turning them into the hidden dots and back
   to the numbers"; retires 2026-12-08's scramble).** While its proof is
   made, the figure's digits turn to dots one at a time from the left, a
   tick each; a pair of digits then surfaces and sweeps along the dots and
   back until the proof is made; then the dots turn back into the figure
   left to right, a tick each. Points and the unit stay put, and a dot
   takes its digit's width, so nothing moves. The dots stand for the proof
   being made: the deposit itself can still be read on the network, so no
   word says it is hidden. Privacy Pools, Railgun, Aztec, Tacit and
   Starfish; Reduce Motion draws the figure.
   **A side that goes to an address wears that address's face, yours when
   it is you (2026-12-08):** Send's To, and the private decks' To
   (`MoveDeckStep.face`).
   **Money that arrives prints on Home's balance (`MoneyArrival`,
   `HomeArrivalBalance`; 2026-12-12, over the falling mark).** Once per
   arrival, the next time Home is in front: the figure it had leaves upward
   and the new one comes up in one pull, with a tick, and "+$120" stands in
   the day pill's place in the status green for two seconds. No slip of its
   own. Several arrivals play as one; dust, flagged and unpriced money never
   play (the notifier's own rule). The first money an account ever gets
   leaves "Your first money, $120 from ana.eth" under the balance.
   Receive reads as Home's balances: Private and Public are grey pockets the
   places stand up out of, the pocket's front its name and total over the
   last place's foot (`ReceivePocket`, 2026-12-17, over 12-10's title cards
   that headed them: as words the last place read as a capsule, as a front
   card Private read as Tacit's), a gap between the two pockets,
   and on Move's screen the Move card stands apart from Public's. A move
   from Public into Private rolls both totals once, Private saying "+$120 ·
   just now" in the confirm ink, grey after 8 s (`PocketMove`). A verb's
   bubble on Move's screen GROWS INTO ITS PAGE (owner, 2026-12-17): it fills
   the screen in 0.36 s, its grey going to the page's black and its word
   rising to the title, and the page is put in under it with no slide;
   Back shrinks it into the bubble (`MoveGrow`). Core Animation, never
   SwiftUI: the page's first frame holds the main thread ~0.3 s. Never
   Apple's zoom transition on a sheet (prd §232). Reduce Motion, a short
   sheet or a door off Move's screen open and close as before. Each place's
   lines at Home's place pitch (`FeedScreen.homePlacePitch`, 26pt), `label15`,
   the word grey at the leading edge and its value at the trailing.
   **Receive is a wallet of cards (user, 2026-12-09: "A! i LOVE IT"):** each
   place is a `ReceiveCard` in its brand's own colour (`ReceiveCardTint`: Aztec's
   lime is its brand page's, never the purple it wore until 2026-12-15), the one
   page where a colour names a place, because the place is what you choose
   there. The cards overlap as one stack: one open with every line, the
   others their name and rule (who can pay it, else what it takes), a tap
   bringing one up. Public always stands open, the deck's last card, because
   shut it read as a sliver over empty black (owner, 2026-12-10); one private
   card opens at a time, none at rest. A
   pale card sets the light theme's inks for its words; on a card Copy takes
   the card's own ink, never the pick's pink. How your accounts work keeps
   its plates on the panel fill and names each account with its Receive mark,
   Private first A–Z as Receive (user, 2026-12-10, option C over tinted
   plates: long paragraphs read on the plate, and the colour stays
   Receive's).
6. **Apps and Notes (2026-12-05):** Apps' Feed categories follow the product's
   order (`CategoryOrder`), not A–Z; the Wallet's line under the Wallet's word
   reads Money (2026-12-12). A row's three icons are yours by who posted
   last, then the rest A–Z; the open folder stays A–Z. A category with
   nothing of yours prints no count, never "0 of". Wallet and Feed are each
   one grey bubble, their lines bare inside (`DSBubble.quiet`, user,
   2026-12-12, "make the bubbles per section", over a bubble per category). No row in the Notes page carries an age (§902 everywhere).
   Steam's pictures are store headers, drawn whole one to a row
   (`PhotoCell.Shape.header`); a plan with no mark letters its art at the
   art's size.
7. **A black icon stands on a tile (2026-12-05):** app art whose border is
   near-black (Grok's, X's) fills a lifted grey tile edge to edge, its art
   lightened onto it so the black takes the grey (`BridgeIconArt.hasDarkEdge`);
   never inset, which drew a ring. Claude Code wears Claude's spark in orange on a
   dark tile, apart from Claude's.
8. **Move's text stops at the first accessibility size (2026-12-09):** past
   it every deck cut its words; capped, each fits whole. One modifier on
   `MoveScreen` (`.dynamicTypeSize(...accessibility1)`), every Move page and
   the tray. Rows that grow instead were drawn and declined: more work on 17
   decks for the few who read past that size, and longer pages that scroll.
9. **Move, Fable's review ruled (user, 2026-12-09):** From and To keep one
   shape from the first tap through Ready (`MovePadSide`); the receipt paper
   starts under them and holds the receipt's lines alone. Every other choice
   on a Move page (Note, Name, And, a kept payment with its ×) is a
   `MovePadSide` bubble too, never a label beside a small chip (user,
   2026-12-11: "isn't same as our chat bubble style"). Sweep and a
   ready limit order still draw `MovePadSides`' large sides on the paper:
   Sweep has no From and To rows to keep, and the limit order is next. A token's network is a word on the
   label ("From · Base"), never a square on its mark. Amount's lead is the
   switch between dollars and the token where the figure has both; the other
   unit stays at the row's end as a fact. A Move list's row is 48pt
   (`MoveDeck.listPitch`); Home keeps 37. Declined: token-first
   lists (the place sets the rules, and private stays first), Sweep moved to
   the end of Swap's list (you choose to sweep before you choose a token),
   payment apps as rows (the tiles stay).

**Settings, Linked and the + (2026-12-20 and 21).** Moved here word for word from
`docs/product.md`'s Open questions, in the order they were ruled; a later line
replaces an earlier one. What stands is in `docs/product.md`.

- Linked rows match Track a subscription rows (2026-12-20): mark, name, a grey category line, a + to add and a grey check once linked; the word "Linked" is retired. The search stays at the top, because it is the app-wide search.
- Settings is one list (2026-12-20): one card of rows, each a name, an optional grey line, its state at the trailing edge and a chevron; a state keeps its ink. Home keeps its offset bubbles, because it is the chat. A sheet owns its keyboard: the shell's band does not fold away while one is up (Wallet and Savings goal froze from + otherwise).
- The + is a thread like Make private (2026-12-20): a tap answers with its noun on your side and the next step stands under it. A savings goal is asked in the thread (amount, "By a date", then the pink reply "Save $500"); the other nouns still open their page. The tray is full height, because a field under a short sheet moves it.
- Settings is told and answered (2026-12-20, owner: "E w/ F"): each setting is its name told on the left and its state answered on the right a step lower, tapbacks on the answer (marks of what it holds). An account that is not backed up is said first, with "Back up" as the reply.
- Round-ups is asked in the + thread too (2026-12-20): your answer, "Round up every buy, send and swap, and earn on the change?" (2026-12-23; it named Aave and Privacy Pools before the person knew what it does), Next $1 or Next $5, and the reply Turn on (Save and Turn off when it is on). Wallet, Account, Subscription, Watchlist token and Tacit stay pages: each is a long list, a search or a setup.
- The + thread holds the searches too (2026-12-20, owner: "it could be in the page instead of leaving to a new page"): Wallet, Watchlist token and Subscription stand under your answer with their search and list, the same views the sheets used (`inThread()`). Account stands as the Linked list with its search (a tap opens that app's own setup); Tacit asks and answers Connect in the thread. Nothing in + opens a second sheet now, except what a pick itself needs.
- Settings, revised (2026-12-20, owner: "their reply bubbles are all jammed" / "the statement and fact can be in one bubble"): one bubble per setting, name left and state right with a chevron, tapbacks on its corner, and air between bubbles equal to the tapback's rise. It replaces the told-and-answered pairs.
- Settings, C (2026-12-20, owner picked mock C): one bubble per setting, name (and its grey line) left, the marks of what it holds inline before its state, a chevron closing it. No tapback hangs over the bubble above. This replaces the hanging-tapback version above.
- Settings, D and E (2026-12-21): three groups with air between them (yours, safety, the app); no glyph circles, only real marks; an account not backed up moves Security to the top with "Back up" inside it, replacing the separate warning bubble. Privacy, App and Linked accounts stand on the same bubbles, so the look holds past the first tap.
- Cohesion pass (2026-12-22, owner, of the page walk's suggestions: "do all the things you suggest", then "the other suggestions you make seem fine to change w/o showing me"): Needs you's page is Home's thread, whole (told bubbles, no Signatures plate, no Cards header); Linked stands in a bubble with "Link an account" as your reply; every list's mark is round at the row's size and under (over §1122 and §2020: apps were squircles on Needs you and under way, circles on Linked and Transactions); a token's sheet draws one plain line and its verbs as replies (over the bare words of 12-04); a tray pushed as a page takes a Wallet page's title line and column; an account's row leads with a 30pt mark; Round-ups rows wear who you paid; the two-word switch (Off | On, Dark | Light) is the bar's white pick at a row's size; a linked app's Open, Website and Pause are replies on your side; the catalog is titled "Link an account". Kept: Risks' Privacy header wears Nymis's mark, the only place the page says who scans; the catalog's search stays in the content, which the top-edge rule allows. Waiting on the Home files: the + on Home only.
- Empty pages and tiles (2026-12-22, owner: "we need to make sure we assess widgets, share extension, empty loading and error states"). Walked on a new account: Fees, Places, Statement and Subscriptions drew their short state over a skeleton figure squashed to one line, which read as struck-through words; Needs you, Permissions and Following drew grey rows and no word; Following drew an empty bubble under them. Now every empty Wallet page says its short state in its opening bubble, and nobody followed draws no card. Widgets: Notes and Feed lost the glyph beside their name (Wallet and Watchlist never had one) and the Feed tile's marks are round. The + stands on Home only since ab7245b37, so it no longer waits. Left for the owner: the Feed tile and the share sheet's "Saved to Media" in a money-only app, the Quick Note control product.md says is gone, and Home counting asks its Needs you page does not list.
