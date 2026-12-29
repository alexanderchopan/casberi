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

**The design pass's calls (2026-12-10):** every text switch (Transactions' and Fees' Week · Month) stands at the left edge; a section's
count ("4 more") stands on its head, never its first row; In takes "+" and
Out "−"; Statement's month bars are pour ink, this month a step brighter
(`fillStrong`); on a light ground a near-white app mark
multiplies onto `fillLine`; Home draws no category strip for one category.

**Move and Account's calls (2026-12-10):** a verb with two kinds keeps one
title, its kinds a `heading20` switch under it (`MoveDeckKinds`); a door word
in a money column is a verb in `DS.pickInk`, and a count goes on the line;
every shut Receive card shows its tail where its
address is known (Tacit's none: its three stand on its lines), and a pale card stands a shade darker on a light page, never
edged; Account's accounts wear their Receive mark (`AccountCopyRow(mark:)`);
the Move menu stands on the page's own colour, no blur (2026-12-15).

**Move's pages speak in bubbles too (2026-12-10, the canvas's B1):** From and
To are each a bubble, as wide as what they say (one with a fact at its end
takes the width), grey at rest and a step lighter while open; each list
section is one round bubble with its head inside (`DSBubbleStack` reads the
heads, `bubbleHead`; a verb row like Paste or Sweep stands loose,
`bubbleLoose`). Bubbles stand inside the page's column, never past it. Move
only: Home, Activity and the rooms keep their bare rows.

**B1's polish (2026-12-10):** a section's name starts on its marks' edge
(`DSBubble.markEdge`); a row that draws nothing never makes a bubble
(`bubbleHidden`); Paste and Swap's receipt keep the bubbles' column; light
mode's resting grey is `#ebebf0` (`DSBubble.field`; its sheet is white). The foot's act is a reply bubble, round but
the thumb's corner, as the menu's Send and Swap are. A page's bubbles land
in turn on the folder spring in its first 0.7s (`DSBubbleClock`,
`bubbleArrives`), a field that takes an answer presses once
(`bubbleAnswers`), and each bubble is one VoiceOver container. Reduce
Motion lands and answers still. No zoom from the menu into a page
(a device-only crash).

**The chat look, across the app (2026-12-10, canvas "The chat look, across
the app"; user picked A1, B1, C2, D1).** Bubbles speak in Move and in what
the app tells you; everywhere else shares their corner and a larger voice.
- **A1, the paper's shoulders:** every paper (Move's receipt, Ready's paper,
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
as on Home (2026-12-15); a list its page names has no name and still its bubble. Amends
the bare panels and no plates. Every Feed and Home section, every
Wallet card stands on one `SectionPanel` bubble (a Transactions day does not, see below)
(`SectionPanel.bubbled`, `#121214`, `DSBubble.radius`), rows bare inside, an
s3 gap between two bubbles. **Three greys, one order (2026-12-15): your
replies `#2c2c2e` (`DSBubble.lifted`), what is said and a page's answer
`#1c1c1e` (`DSBubble.quiet`, `SectionPanel.said`), a list `#121214`
(`SectionPanel.fill`; white in light).** **A page starts at the darkest
(owner, 2026-12-15, later that day):** a page's answer (`DSOpening`), Move's
fields and its lists are `#121214` (`DSBubble.news`), as Home's money is; the
field you are in and Statement's doors are one step up, `#1c1c1e`
(`DSBubble.step`). A receipt stays `#1c1c1e`, or its torn edge is lost on black.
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
the same edge, their words in the page's column, and every door's chevron is `tick`, bold. Home has no plate under its feed.
Wallet pages' rows take `rowAirLarger`. The launch screen and the app's window are
black from the first frame unless your theme is Light.

**A thread's words take two lines (2026-12-10, owner: "should feed items be
allowed to be two lines long so there isn't so much truncation").** A
message that wraps is a chat's normal, and the mark and padding cost a
thread about 60pt, so one line cut most titles mid-thought
(`DSThreadBubble.lines`). Three would let one bubble grow into a wall.
Ledgers keep one line. The bubble's row ends in a margin, never a
`Spacer`, which wrapped titles that fit.

**Nothing is cut (2026-12-16, owner: "we CANNOT have truncation").** At 20/15 a
row's title and its grey line wrap instead of ending in "…": three lines in
`DSFeedRow` and `BandRow`'s looks, a push row's title and fact two, a
wallet row's name two, a picture's caption whole. A
name beside a word moves the word under the name when both do not fit
(`MoveDeck.placeRow`, `TokenRowLabel`). An excerpt of a body (a note, a
chat) is a preview and still stops. `scripts/truncation-shots.swift` reads
a folder of screenshots and lists every line holding an ellipsis.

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
  Statement's torn receipt and its tear, and Transactions' head on the page.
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
  empty Fees, no "$0.00" and no grey rows (skeleton shapes are for a list that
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
the names on the ramp's rungs by the square root of their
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
between them read as broken). The line under the figure never repeats it. A row with its own
look (`BandRow.lookRow`, GitHub's) draws as a thread bubble on Home too.

**Receive's cards stack like a wallet's (2026-12-10, owner: "the receive
cards should be like actual credit cards so you shouldn't see these curves at
their bottoms"; "that makes it look like they are short cards").** Each card
lies over the one above by twice the corner plus 4pt, so only top corners
show and a card reads full size, partly covered; the deck's last card keeps
its round foot. Names take `heading20` and the padding grew, so the stack
fills the sheet. A card is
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
- **A day is not a message (owner, same day: "a bubble for a whole day makes
  a long day look weird", "transactions page feels like a regression"):** on
  Transactions only Under way and Needs you are bubbles; the days run on the
  ground as a ledger, each under its name and net. Under way is a thread, not
  a panel (Transactions pass, same day): a small grey label, then each move
  its own told bubble, name and money over the line with its amber state word,
  so no full-width grey stands under the receipt's torn edge.
- **Transactions says it once (owner, 2026-12-15, canvas "Transactions
  list", A; over "this is a hot mess"; replaces the quiet ledger and steady
  rows of 2026-12-10):** a row is one 30pt round mark (`DS.Face.ledger`), a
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
- **Status line:** Home's "as of …" stamp stands at the amounts' edge (owner, 2026-12-16, retiring the
  centred line at the card's foot; `HomeArrivalBalance.stamp`). Nothing on
  Home's cards is centred. A live balance prints none.
- **Typing:** a Statement list on its first read is a told bubble with three
  breathing dots (`DSTypingBubble`, CoreAnimation, still under Reduce
  Motion); a list that read and is empty keeps its skeleton rows.
- **A day's net:** a Transactions day that came out ahead says so in
  `confirmInk`; out stays grey.
- **Declined:** unread dots (until 2026-12-14); an arrival "pop" (the row
  already lands with its lead cycle, one motion per moment).

**Notes and sheets, the same day's calls (2026-12-10):** a verb tile's word
takes the unpicked ink, so "New" never reads as the pick; a note's page has
nothing at the top, its date under the title, and a bare address on it reads as its
site; a sheet whose one act is Share stands it at the foot, as a note's page
does; a row under a section that already names its state (Refuse Tor) says
only its exception.

**Paper (2026-12-07).** Paper is something you are handed: a receipt for one
move, a notice at the foot. It records what
happened. Charts, comparisons and breakdowns are drawn on the page. One piece
of paper a screen, and only where its lines add up (2026-12-11). On paper:
a transaction's sheet and the receipt a move prints.
Not on paper: Transactions' head (In, Out, the comparison and its line, off the receipt since
2026-12-11), Statement (its receipt until 2026-12-15), Places, Fees, Round-ups, Watchlist, Following, Linked.

**No tear, no loop (2026-12-14, owner: "people will laugh if we ship this
version. lets do as you say, no torn marks and no sharpie").** The receipt is a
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

**Motion marks an event, once (2026-12-07).** Money in, a goal reached, a
month changing, a price moving, something read. Never a page opening for the
hundredth time: no count-up on a figure you open daily, no confetti. A
lookup page (Places, Fees, Linked, Subscriptions) has none.

## Decided

1. **Row size:** a row is a 30pt lead in a 32pt head; 46pt is a page
   head's lead and the faces.
2. **Type ramp (2026-12-16):** rows are 20/15 everywhere; six headings; `heading52`, `heading44` and `stat24`
   are deleted.
3. **Plates:** `MoneyPlateRows` is deleted.
   Receipt paper is not a plate: Move's receipts. A Wallet page's
   opening bubble is not one either (`DSOpening`, 2026-12-15).
   **One piece of paper a screen (2026-12-07):** paper is the page's
   document, the record of your money, never its list. Transactions' days
   are off the paper (`DaySlip` is deleted); Linked's head is type alone,
   no map; Home's one surface is the feed's panel.
   **A typed head is `DSTypedHead` (2026-12-07):** a grey caption, the
   figure at `price40`, one grey line, any but the figure optional.
   Linked's, the Watchlist's, Following's and a followed wallet's compose
   it; none is drawn by hand.
   **The balance is the one loud thing (2026-12-09, user: it "doesn't feel
   special. everything around it is white and bold"):** everything around it quieter. Nothing beside it wears
   green: the Watchlist line's change is grey on Home, its sign saying up or
   down; the Watchlist page keeps green and red.
4. **Push or sheet:** on the phone a page pushes and a thing rises as a
   sheet.
5. **Lists and lines in Move (2026-12-05):** every row in a Move token list is
   one row (2026-12-08): a 30pt mark, the name, its grey word on the same
   line, dollars trailing in white at `price20`; a place (a network, a
   private place) wears it as its tokens do, starts open and never dims, and
   a tap folds it away. Private stands before Public in every list that has
   both. **Each place is its own bubble** (2026-12-12), pointed as a told
   bubble is, with Private and Public as words on the page over them.
   **Send's and Swap's lists are Home's place cards instead** (owner,
   2026-12-25: "instead of using lenses we just use the cards in the
   scrollable area"): `MovePlaceCards`, private places stacked under the word Private, Safe on its own under Public, one
   place open at a time and none until you tap or have picked. A search in To
   stays a plain list. Declined on the way: the whole wallet on these pages,
   with Public, All and Private behind it or From and To in its head. A wallet
   to browse and a move to build in one card made both harder. Earn's first
   page is a money card because it is only to browse: what earns, by place.
   Its Ready to earn list went, since Deposit lists the same places. No card
   for Public on Move: it would hold Safe alone, which the bubble says. Two mark sizes in Move, never a third: 40pt for what you chose
   (the fields), 30pt for a choice (a row). One axis under the fields:
   a row's mark is centred under the fields' mark and its words start
   where theirs do (`moveListLead()`); a place's tokens start at the
   place's name; the amount always wears a lead, so its word keeps that
   column. Two row shapes: a token or a place is one line (name, grey
   word beside); a person, a merchant or a category is the name over its
   grey line. Send's app tiles wear the fields' 40pt. Sweep's receipt stands alone: its
   tokens are Under's list, and under the page only when there is no receipt.
   A Move list row's words stand one
   gap after its mark (`MoveReceipt.listColumn`); an open place's tokens indent
   under its name. A receipt row's words stand where the words above them do:
   under chip lines (a grey word in the label column, its answer a pill) at
   `MoveReceipt.wordsColumn`, and under the pad's two sides at the same
   column, where the sides' words and a pad line's answer (When's Now) stand. A chip line says so itself (`MoveChipLinesKey`), so
   every Move page follows (`MoveReceiptDeck`, Send's own deck). A send to a
   payment app (Peer) is a pad too: From is USDC (Base on its badge),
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
   receipt with dark paper"):** one plate (`DS.receiptPaper`) with a torn end, the amount leading, its facts as lines, name at the
   left and answer at the right. A move that is over wears a stamp, its past word
   ("Swapped") inside its own outline, and then the line
   under the amount does not say the word again; a move still waiting or not
   seen wears none. The explorer's door is a line of the paper, never a
   barcode. When a move lands in Move the paper feeds up out of the foot in a
   printer's steps, a tick as it comes, tears off, and the stamp lands with
   one thump; what comes next (Name, Send again, See in your activity) shows
   under it after. Opened later from Activity it is the same paper, still. A receipt's ends join with an arrow, as the
   review's sides do.
   **Ready is the same paper (user, 2026-12-06, of the canvas "Ready as the
   receipt"; `paperOn`, `\.movePaper`).** Once Send, Swap or a gift card is
   answered (and Sweep, 2026-12-07: "Yes, paper"), the page under its title
   is the paper, come up from the foot:
   the two sides as the pad says them (mark, word over answer, `heading34`),
   then every fact a printed line, name grey at the left and answer at the
   right, no marks down the left ("i do prefer how it doesn't have all those
   icons"); a warning is a line in its ink; the steps keep their ticks. The
   hold is at its foot. The paper is as tall as its lines and ends in the
   receipt's torn teeth (user, 2026-12-06, of the canvas "Ready page as a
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
   with its figure, is `DS.confirmInk`. Move's own receipts take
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
   Paper, the receipt, the toasts and Account's plates are
   one colour in dark (`DS.receiptPaper` = `SectionPanel.said`, `#1c1c1e`).
   **The pad's rows are taller, the word over its answer, the mark leading
   (user, 2026-12-06, of pad D: "D for sure").** 66pt rows (a choice alone 56, so the keys keep their room), 40pt marks,
   `heading24` answers; the open row's magnifier stands where the mark
   does. The list under it speaks the pad's language: a group's word
   ("Public", "Private") is grey `label15` as From and To are, a place is its
   40pt mark, its name (`heading20`) over its grey word, its total plain at
   the right.
   **The amount is a row of the pad, as When is (user, 2026-12-06: "like
   how 'when' is?", "yes"; retiring the large figure).** "Amount" over
   its figure, `heading24`, the last row of the From and To well (user,
   2026-12-06: "yes do that"; When stays apart, under it); open, the word turns the
   pick's ink, the caret stands in the figure, the figure in the other
   unit at the row's end. The keys stand on the foot. Send,
   Swap, Buy, Earn and every private page draw it (`MovePadAmount`).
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
   the day pill's place in the status green for two seconds. No receipt of its
   own. Several arrivals play as one; dust, flagged and unpriced money never
   play (the notifier's own rule). The first money an account ever gets
   leaves "Your first money, $120 from ana.eth" under the balance.
   Receive lists its places as Home's cards on the page itself, under the
   words Private and Public. The grey box that held them, its front the
   group's name and total, is gone everywhere: Home and Send had dropped it,
   and it made the same cards narrower on the pages that kept it. A move
   from Public into Private rolls both totals once, Private saying "+$120 ·
   just now" in the confirm ink, grey after 8 s (`PocketMove`). A verb's
   key swaps its page in where you stand, Buy's with the rest: Home is held as
   a picture until the page under it is drawn (`MoveStage`, `MoveGrow`), then
   Home's cards travel to where the page has its own and turn into them
   (`CardTravel`), and home again on Back. Cards that are the same in both hold
   still. The one you pick slides up into From or To. Turning every card over
   instead was passed over: a flip is how Receive shows you a card's back, and
   seen every time it would tire. It grew into the page
   as a black slab until "skip the black part", and Buy kept that longest: it
   covered the cards and stood empty while the page was built. Never
   Apple's zoom transition on a sheet. Back is the same the other way.
   Make private under the keys opens so too; it rose as a sheet. Back on a
   verb's page walked to the Move menu from any step (2026-11-19: "i think i
   am going back to the move menu"). There is no menu now, so it
   opens the question before (`MoveStepTrail`). Each place's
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
8. **Move's text stops at the first accessibility size (2026-12-09):** past
   it every deck cut its words; capped, each fits whole. One modifier on
   `MoveScreen` (`.dynamicTypeSize(...accessibility1)`), every Move page and
   the tray. Rows that grow instead were drawn and declined: more work on 17
   decks for the few who read past that size, and longer pages that scroll.
9. **Move, Fable's review ruled (user, 2026-12-09):** From and To keep one
   shape from the first tap through Ready (`MovePadSide`); at Ready the receipt paper
   comes up behind them, title and all, on every page. Every other choice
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

- Cohesion pass (2026-12-22, owner, of the page walk's suggestions: "do all the things you suggest", then "the other suggestions you make seem fine to change w/o showing me"): Needs you's page is Home's thread, whole (told bubbles, no Signatures plate, no Cards header); Linked stands in a bubble with "Link an account" as your reply; every list's mark is round at the row's size and under (before this, apps were squircles on Needs you and under way, circles on Linked and Transactions); a token's sheet draws one plain line and its verbs as replies (over the bare words of 12-04); a tray pushed as a page takes a Wallet page's title line and column; an account's row leads with a 30pt mark; Round-ups rows wear who you paid; the two-word switch (Off | On, Dark | Light) is the bar's white pick at a row's size; a linked app's Open, Website and Pause are replies on your side; the catalog is titled "Link an account". Kept: Risks' Privacy header wears Nymis's mark, the only place the page says who scans; the catalog's search stays in the content, which the top-edge rule allows. Waiting on the Home files: the + on Home only.
- Empty pages and tiles (2026-12-22, owner: "we need to make sure we assess widgets, share extension, empty loading and error states"). Walked on a new account: Fees, Places, Statement and Subscriptions drew their short state over a skeleton figure squashed to one line, which read as struck-through words; Needs you, Permissions and Following drew grey rows and no word; Following drew an empty bubble under them. Now every empty Wallet page says its short state in its opening bubble, and nobody followed draws no card. Widgets: Notes and Feed lost the glyph beside their name (Wallet and Watchlist never had one) and the Feed tile's marks are round. The + stands on Home only since ab7245b37, so it no longer waits. Left for the owner: the Feed tile and the share sheet's "Saved to Media" in a money-only app, the Quick Note control product.md says is gone, and Home counting asks its Needs you page does not list.

## The design system page before its current-state rewrite

The page was rewritten to say only what stands. This is its last dated text, whole, for the reasons, the dates and what was declined.


What to build with, and the few rules for using it. This is the current state only: why each ruling was made, when, and what was declined are in `docs/design-decisions.md`. Check there before bringing back something declined. What the product does is in `docs/product.md`.

A design decision changes this page in the same commit as the code, with the reason in the commit message. Keep it short: a rule goes in only if a screen would break it without being told.

**The one rule.** Build from the components below. If none fits, add one to `Design/` first, then use it. A screen never draws its own row, sheet, pill or button style (`ds-template-audit.py`). Raw font sizes, literal colours, curves, radii and paddings, and rows that compose no row component, are held to a shrinking count per file (`handrolled-audit.py`).

### Principles: Crafted, in practice

Casberi's four principles, in order, are Yours, Private, Posted and Crafted (`docs/product.md`). These rules are how Crafted is drawn.

**Calm.**
1. Use space, never lines. Nothing draws a hairline. A card or plate stands only where Surfaces lists one.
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

### Tokens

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
| `heading34` | a move's amount and Ready's two sides |
| `heading28` | a lead's large tier |
| `heading24` | a section, a card, and the figure beside it |
| `heading20` | a screen's name, a day, a switcher, a sheet's title, emphasis in a row |
| `sentence32` | Move's sentence |
| `price20` … `price104` | money, by size; a row's figure is `price20`, every digit, never "$5K" |
| `body20` · `reading20` · `reading22` | a row's title, body text, reading |
| `subhead15` · `label15` · `tile15` | a row's second line; a fact, label or chip; a tile's word |
| `mono15` · `mono20` · `mono24` · `monoCode40` | addresses and codes |
| `dockCaption10` · `badgeInitial12` | a calendar day's number or a tile's caption; a fallback avatar's initial |

Widgets keep their own `widget*` rungs. Each tile heads with its name alone in pink, and an app's mark on a tile is round (2026-12-22). A tile's ground is the money card's grey, white in light, and the Wallet tile shows the tops of two cards behind it (2026-12-23; the tiles were black).

### Components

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
| A note in the Notes list, on the phone | A note in the pocket (`NotePocket`, `NoteSlipRow`; `NoteSlip` for a note on a thing). Ruled 2026-12-23, canvas "Notes, aligned with the wallet and the thread": the page of bubbles under a bar "doesn't really look like anything", so Notes is Home's money card. Text, Voice and Folders are cards behind one another (`NotePocketHead`), the picked one in front; each note is one line at Home's row height, all on one grey, the lit edge parting them (two greys turn about were "like pinstripes" down a long list), the note over it in its corners; the foot is the card's grey and holds the act in pink (New note, Record). Dark greys, never paper: "the paper looks good but would be too bright in dark mode". No day and no age. The + shows your newest three in the same pocket, and its foot, All notes, opens the page. The open note keeps New York (`dsYourWords`). Beside the rail (iPad) notes on things stay bubbles (`.noteBubble()`) |
| What is said, with its tail | `DSBubble.says()`; slabs, fields and chips keep `told()` / `reply()` |
| What you can do | `DSReplyActs`; a page's own pages `DSReplyDoors` |
| A Move page | `MoveReceiptDeck`, `MovePad`, `MoveReceipt` |
| A room's head | `DSRoomChassis` |
| Marks by size; holdings by value | `DSCirclePack`; `HoldingsTreemap` |
| A price over time | `TokenChartView` |
| The iPad | `PadPhoneColumn`; sheets `padSheet()` |

There are three pills only: `Chip`, a choice; `DSStamp`, a fact; and `DSAskButton`, the act that answers an ask on Home. A list row never presents its own sheet: one screen gets one `.sheet`. On the phone a page pushes and a thing rises as a sheet.

### The chat: Messages and WhatsApp are the bar

Owner, 2026-12-21: these pieces "were meant to look like chat features but are jammed in such a way you can't tell." The test for any screen that speaks: hide the words, and it still reads as a conversation in Messages or WhatsApp. If it reads as a dashboard with odd corners, it fails.

1. **One bubble to a line.** Two bubbles never stand side by side. The empty half of the line is what says who is speaking.
2. **A bubble hugs its words** and stops at about three quarters of the width. Left is told, right is yours, and yours is visibly lighter.
3. **One bubble, one thought, in words:** "You spent $143 today", not a label over a figure. A second thought is a second bubble.
4. **Space shows who is speaking.** Bubbles in one run stand close (`DSThreadRun`), with the tail on the last one only (`DSBubble.says`). The tail is Messages' own hook; only what is said has one. Cards, fields, chips and buttons are round at all four corners. A change of speaker or subject gets clear air.
5. **A face stands beside the bubble,** at the foot of its run, as a group chat's does. It says who the bubble is about.
6. **A tapback is one small mark** on the bubble's top corner, on the side away from its speaker. It reacts to the bubble. It covers no words, touches nothing above it, and is never a row of logos.
7. **A centred grey line is a time or an event,** smaller than the bubbles. It may open its page when it carries an arrow ("December $1,380 ›").
8. **A reply stands under what it answers,** on your side. Where the other bubbles open pages, the verb is a white pill instead (`DSAskButton`), so nobody reads an act as one more page (owner, 2026-12-21), with a small grey "Not now" under it.
9. **What opens says so.** Every bubble on Home that opens a page ends in an arrow (owner, 2026-12-21, reversing 2026-12-16 under the card only). What acts has none.
10. **Not everything is chat.** The balance is pinned above the thread. A list you pick from, and a page where you look something up, are lists, as they are in Messages.

Home follows this since 2026-12-21. Add and Make private break 2: your answer wears the told grey. What stands under Surfaces and Screens below describes the app as it ships; where it disagrees with this section, new work follows this section.

### Surfaces

- **Bubbles, not cards.** A section stands in a bubble (`SectionPanel`, `DSBubble.radius`), with its name on the page above it. A list that runs by date (Transactions' days, Statement's months) runs bare on the page. Never stack three full-width bubbles.
- **Each told bubble is its own speaker.** Following, Linked, Watchlist and Risks each wear a face, so the speakers' gap (`HomeThread.gap`) stands between them; `close` is for one speaker's lines only (2026-12-23; at `close` the lower half read as jammed).
- **The left tells, the right acts.** A told bubble points left: what apps say, what needs you. What you can do, or what you wrote, stands on your side as grey replies, pointing right and a step lighter. Share and Open in come last and large.
- **Three greys, dark to light.** Lists and openings are `#121214` (`DSBubble.news`). What's said to you, the field you're in and paper are `#1c1c1e` (`quiet`, `step`, `DS.receiptPaper`). Your replies and a press are `#2c2c2e` (`lifted`). Nothing is lighter, but the wallet's cards keep their own greys (`WalletCardFace`, `HomePlaceBand`). In light mode the page is `#f2f2f7`, openings and lists are white, said is `#e3e3e8` and a reply `#dedee3`. Bubbles never alternate greys.
- **Plates and cards stand in these places:** what you hold on Home and Move (each its own colour, no plate round them), a page's head card (`DSOpening`), a section's bubble or plate (Settings, Risks, Who sees what), Account's lines, Receive's cards, and paper (a move's receipt). The toast is glass since 2026-12-21, and since 2026-12-23 it is the + opened (`FootBar`, owner: "SOL -> ETH and eth is on second row it just looks like an error", then "ya do c"): on Home the +'s disc stretches from the page's margin to Move and closes back; elsewhere the bar comes up from the edge. It says one word large and its detail small ("Copied", "New address each time"; `flash(_:detail:)`), so a line breaks where the meaning does. A move's receipt is that same bar (2026-12-22): under way it stands beside the +, its step large ("Swapping"), the money small ("SOL to ETH"); landed, it takes the +'s place with a tick and opens the paper receipt. A pair is two marks and "to", never an arrow that can end a line. Paper is something you're handed, one piece a screen.
- **A press lights whole** in `lifted` and fades slowly on a row (`RowPress`); a disc, chip, tile or slab dips to 96% (`PressSpring`), as iOS rows highlight and its buttons dip. Nothing dims.
- **A pick is glass while it moves** (`GlassPick`). Apple's guide says a slider's or toggle's knob turns to glass during interaction, so the white pick of the Off | On switch and of a range bar lifts to the system's glass as it travels, a little larger, with both words read through it, and is white again where it lands. The track sits in the content and stays solid. Reduce Motion and Reduce Transparency keep the pick white.
- **A tray is solid** (`DSTrayGround`). It took the system's sheet glass for a day, on Apple's guide to adopting Liquid Glass. The owner, of the Secure Enclave key's sheet: "this just seems weird on glass, we have nothing else like this in the app". They were right: the page behind showed as smears between the lines, and Send, Receive and every page are solid. It is the grey of a card in front, a step off the black page, so its edge shows.
- **No auras:** no glows, coloured shadows or halos.
- **A card has thickness** (`CardThickness`, owner, of the canvas "Skeuomorphism in Casberi": "i love the thickness"). Each card's top edge catches the light (`cardEdge`) and it shades the card behind it in black (`cardShade`). The edge is one point and every face stays flat: no texture, no gradient across a face, no embossed words (a shadow on each letter muddies a row's 20pt and dates fast). A lit edge is not a hairline, since it separates nothing, and a black shade on the card behind is not an aura. Bubbles stay flat: cards are yours and the thread is the feed, a bubble alone on black has nothing behind it to shade, and depth painted onto one reads as clay. The same edge is on the Notes pocket's notes and its lip, a Wallet page's head card, Receive's deck, the Wallet widget's two cards and the top of a receipt's paper. Move's Buy, Earn, Send and Swap are keys (`PressKey`): a lit edge, a base, and two points of travel onto it under the hand, in place of the dip; the switch and the bar stay flat, where depth could not be told at their size.

### Screens

- **Home.** One screen at rest: your money, then a thread (owner, 2026-12-21). It scrolls only for notices or a list you open; nothing is shrunk to fit.
  - **Your money stands on the page, with no plate round it.** All, Public and Private are three keys over a bare balance, your cards loose under it (`HomeLensKeys`). They had been three cards stacked, with your cards inside the front one: three header plates over three more cards. Drawn and passed over on the way: the balance in a bubble, light and dark (it stood as wide as the cards and read as a fourth one), a filter at the foot, tabs cut from the cards (they need the balance 38pt higher), replies under the balance (they moved it), the three totals as the switch, and a swipe to the next pile. Every point kept its place: the keys and their air are as tall as the two strips and the name they replaced. What follows is how the cards came to be.
  - **The cards:** nothing stands beside the balance (2026-12-23; your face was there, and it competed with the balance and was a second door). The white balance (`price104`, no taller than `HomeArrivalBalance.tallest`), "as of …" only when the reading is over ten minutes old, then what you hold in 44pt rows. No day's change and no line under the balance (2026-12-23). Home and Move share one card (2026-12-23, `design/home-wallet-brief/final-bands.png`; `HomePlaceBand`): Private's places are Move's brand cards, whole cards in the brand's colour, 8pt in from the card's sides, in balance order, each rounded top over the one before; the last runs 16pt past its row and ends round, and 46pt of the page stands empty under it. Public is Safe's card with its networks on it. All's biggest three are cards in the same place and as tall, each in its token's colour; Linked and "8 more" are grey cards that open into rows (owner, on All holding a plain list: "it could somehow be better"; one black card behind it read as a cutout, a pink wallet turned a balance red, and a card for every token was a wall). Railgun is one grey (`#62626c`, white words) on Home and in Move. No amounts on a view's name: the balance follows the pick. No tilt, tear or paper: a fan read as cute, and a private wallet is calm. "7 more" wears the next four tokens' marks. No chevrons inside the card. It stands as tall as All; picking a side with more places grows it. Rows keep one spacing in every view: a side with fewer places leaves its air under them (2026-12-21).
  - **What needs you** comes first in the thread: a bubble ("Your account isn't backed up"), its amber on the words that ask, a white pill under it on your side, then "Not now". Up to two stand whole; past that, one and "3 more need you". **Since 2026-12-22 (owner: "make the changes", "make all these changes"):** the thread keeps two gaps and no others, `HomeThread.gap` (12) between speakers and `HomeThread.close` inside one speaker's group (they had run 7 to 30 points); the pill and "Not now" share one answer line, "Not now" first, stacked only where they will not fit; an ask with a pill wears no arrow, since the pill is the door; the month over the day's bubble and the round-ups under it hug that bubble as a chat's date and "Delivered" do; "Not now" stamps the ask's corner as a tapback and then the ask leaves; after a pull the told side leads with the typing dots until the sweep ends. Declined the same day: a balance card drawn as a bubble (cards are yours, bubbles are the feed), a receipt smaller than 15 (the scale's floor), and pull-left for times (a row's drag beats the scroll).
  - **Then the month** as a centred line, **what your money did** on your side ("Transactions" over "$143 spent today", with who it was with; every bubble that opens a page leads with that page's name as its first, small line: Following, Linked, Watchlist, Risks, owner 2026-12-22; an ask carries none), your round-ups as a line under it, and **what you are told** on the left: Following, Linked, Watchlist, Risks, a face beside each. Home's bubbles land one at a time, 0.12 s apart (`DSBubble.homeStep`): at Move's 0.06 s, with the thread arriving as one view, it read as everything at once (owner, 2026-12-22, on build 1227). In the + menu a reply sits 12pt under its question and the next question 24pt under that.
  - **The foot:** + on the left and Move on the right, both on glass. The + opens its list on glass (below); Settings is the last row of that list. It never leaves while Home stands. With a photo of yours the + is that photo, set 4pt inside the same glass disc: filled to the edge it measured Move's size and read larger (owner, 2026-12-23).
- **Under Move's cards, one column (2026-12-22).** A fact row under From, To and Amount stands in their column: its 30pt mark centred under their 40pt one, its words where theirs start (`MoveReceipt.padColumn`). Since the sides became bubbles the facts' marks stood at the page's edge and their words 30 points past the cards' (owner, of Earn: "the circles are all different and so is the text").
- **Things arrive, they don't cut in (2026-12-22).** Home's bubbles land one after another when Home first shows (the landing clock starts when the list is seen, not while it waits hidden). The + menu's list grows out of the +. Move comes in place and nothing travels (2026-12-23: its card stands where Home's does and is swapped in one frame, never faded; it grew from the $ corner before). What is under Move's card arrives as Home's thread does, one bubble after another, and when Move shuts Home's thread arrives again the same way (owner: "popping in"); Home's card never replays; Move's page colour still comes first, so nothing of Home shows through there; the + menu's list stands over Home dimmed. A Home figure rolls whoever changed it. Reduce Motion keeps the fades alone. The system zoom transition stays out.
- **The + stands on Home only (2026-12-22).** A page opened from Home (Statement, Watchlist, any Wallet page) shows Move and, since 2026-12-24, the back disc in the +'s seat, as every pushed page does (owner: "i want consistency in the app"); the + returns with Home. It had stayed up over every Wallet page, where what it adds has nothing to do with the page.
- **One act, one design (2026-12-24).** A page's own reply for what the + adds (Follow a wallet, Watch a token, Track a subscription, Link an account) raises the + thread at that step, as Savings' door does. Each had opened an older tray for the same act.
- **A page's name is a row and its head is the wallet's card (2026-12-24).** No pushed page wears a system title bar: Older transactions, an NFT collection, Every wallet, Every chain and Connection name themselves in `DSRoomTitleRow`, and a linked account's page opens on `DSOpening`, its words from the left. Inside a sheet's stack the bar stays, because it is the way back there.
- **One foundation for a page of rows (2026-12-24, owner: "All four").** Its name, a head card when the page has a figure or something needs you, the page's one act as your reply right under it, then its rows in one bubble. Following, Linked and Contacts are on it: Follow a wallet and Link an account lead their lists as Track a subscription does, Linked opens on "Needs you" only while a link is broken (that row says Reconnect), and Contacts' New left the faces to be the reply. A list that runs by date stays on the page, out of the bubble.
- **Recovery key, Nodes, Risks and Watchlist join it (2026-12-24, owner, the canvas "Aligning the pages off Home": "Build them").** Recovery key and Nodes open on a head card again (amends an earlier ruling: the box dropped there was a fixed height and mostly black; `DSOpening` hugs its words): Recovery key says Not checked, Checking, Works or Not working, with Check with Face ID as the reply and what each network said in one bubble; Nodes says how many networks read from your node, each network a row with its mark that opens in place onto its address, Check and Use public nodes. Mark all as seen and Watch a token lead their lists (Watch a token ended its list since 2026-12-07). Left as ruled: Statement's doors are your reply (2026-12-15), Following's figures are grey, Privacy wears Nymis's mark (2026-12-09).
- **Lists are round, figures medium, three gaps, one foot (2026-12-25, owner, of the canvas "Casberi cohesion review": "fix 1-4", "list corner: round").** A list stood in four cards: the Wallet's pages kept the small corner at the foot (2026-12-10, "that tear drop kind of pointy edge … so they look like a chat thing"), and Safe, a contact, a wallet's Activity and an Everything page drew the head's lighter grey at 28. They are one card now, round, so the small corner says speech alone. `price20` was bold in most rows and medium on Home and Transactions; it is medium, and money in semibold. The air under a head ran 13 to 42 points because the head, the reply and the list each added their own; each part owns the air over itself now. Notes had no back disc, and Contacts and linked accounts had no Move. **Declined the same day:** every page as a stack of cards like Home's (Home is a card and a thread, so it would match half of it), sections as cards you tap through (no scrolling, and people may not want to tap), and pages written as a thread. An account page's verbs stay small replies in one line, as a token's, a followed wallet's and a contact's are.
- **Nothing but speech has a tight corner (2026-12-25, owner, of two foot buttons: "look these are different shapes").** The change above rounded the lists alone; chips, Move's fields, the foot's buttons, Home's doors and Copy kept one corner at a quarter of the others. The two shapes that drew it (`told`, `reply`) are deleted, so nothing can ask for it. A run of messages still tightens the corners inside the run, as Messages does.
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
- **The first run.** One screen that plays a twelve-second film, silent, with nothing to press, with no phone shell anywhere (it was eight seconds until 2026-12-26, ending on one receipt, and the owner ruled that ending "doesn't show much"; the whole reel ran thirty-two seconds before anyone could touch the app; the owner, of the story drawn in SwiftUI that stood here for an afternoon: "terrible", "i wanted it to be like the social reel"). A bubble from each linkable app runs under "Casberi Wallet links accounts,", Home itself plays for "shows balances": a payment lands and the balance counts up, Linked opens in place, then Public, Private and Privacy Pools; and for "and moves money privately." $120 is held into Privacy Pools until its colour fills the receipt, and a gift card, a send, a swap, earning and round-ups land one on another and stay there as it lifts (the film ended on black, which gave the cover nothing to lift from). It makes no haptic: every feel in the app answers an act, and nobody is touching a film. Three beats and no fourth: the moves had a headline of their own and lost it, because they are part of moving money (owner, 2026-12-26). A tap anywhere leaves early. It plays once: Settings had a row to play it again, removed 2026-12-26 because nobody needs the welcome twice. Under Reduce Motion it is the still bubbles and the slogan. Its words are baked in English (owner's call, 2026-12-22). When the reel is recut, its `?app&intro&end=e` render (`build-v77.py`) replaces `Resources/intro-film.mp4`. The problem sentence ("Your money is scattered…") is left unsaid here: whoever installed it needs no convincing.
- **A new account's Home.** Steps, one at a time, each under a centred header: Add, then Make private (2026-12-22). An empty account made on this phone says one thing: "Add money to your public account", with the address's tail and Copy in the bubble, the networks it is good on under it in alphabetical order ("On Base, Ethereum, and Robinhood": money sent on any other is lost, which matters more here than what kind of account it is), and Buy with a card as the reply. The backup ask, the month, the quiet week and the risks wait until money has been here. What you follow, link or watch still shows, and so do Finish setup and an account found in iCloud. When money arrives on a network your public account is on, the existing ask to make it private stands under "Make private" (a token off Ethereum, or one no place takes, opens the thread asking, which already says how to get it there). Earn is the third step and is not on Home yet: Move's Earn lends public tokens, so the line waits until its reply opens private earning. Every reply raises a page Move already has; nothing here is a flow of its own. Linking an account is not a step: linked money is only read, so it starts nothing. The address is its tail, as everywhere: Copy is how it leaves.
- **A thread** (Make private, Add). It reads down: what Casberi asks on the left, your answer on your side, the next step under it. A tap on your answer brings the choices back. A choice is a large reply (`heading24`, `DSBubble.lifted`) and becomes a message (`body20`) once it is said; what acts at the end is `DSAskButton`. A list to search stands bare under its question. Make private's tokens are the exception: they are money you hold, so they stand on Safe's green card, as Send has them, one card because they are all public money in one place. No "Private" total stands over them, where it read as the list's title. What you type goes in one field at the foot, beside the way out (`DSFindSeat`), never in a form. It ends on the thing made, said with its own face. Add's thread stands on the page's black, as Move does; only its first menu is glass over Home (owner, 2026-12-22, reversing 12-21 for the menu alone).
  - **Add, since 2026-12-22.** The choices are a list on glass over Home (see "The + menu is a list on glass"; it was faces, three to a line, until that evening); the sentence is only your reply ("A contact"), in the one bubble size. The thread stays: earlier adds fold to one grey word, "Earlier", and open above the question under a grey day line, and one that still has a page opens it (`HomeAddPast`, this phone only, newest 30). A choice says what you already have ("Change your goal, $500"), and one that cannot be answered yet is not offered: Co-signer stands while you have none; Tacit takes its place once you do. Your pick travels from the menu to its place as your reply, and the question arrives a beat after it with one tap. A sum is typed as a reply, never in a form: the savings goal asks "By when?" with days to tap. Put away on the thing it made, Home says it once under the card and it leaves by itself (`HomeJustAdded`). A list's + is pink, as what is new is. Rows thin out before the foot and under the clock. It ends with "Something else", back to the question. **Every face is one pattern (owner, 2026-12-22):** Casberi asks for the new thing, always a question ("Add who?", never "Here are your contacts"); what you already have of that kind stands under it, ticked, a tap from its page (contacts, linked accounts, wallets you follow, tokens you watch, plans you track, recent notes); the field at the foot makes a new one. In the accounts list "Don't see yours?" is the first row. **One grid (owner, 2026-12-22: "should tokens align centered with the plus button?"):** every list under a question stands `DSTrayFew.inset` inside the page margin, grouped or not, so a row's mark is centred over the ✕ at the foot and starts where a bubble's words start; every row ends in the same + or tick at the same edge; the faces are the ✕'s own size. Round-ups is two replies ("To the next $1", "To the next $5", and "Turn off" in grey), a co-signer is added in the thread by Security's own field (`MoveSecurity.Part.coSigner`), recent notes stand in Notes' pocket with All notes at its foot (2026-12-23), and the ending's grey words share one line where they fit. A find list under eight rows drops its group names (`DSTrayFew`).
- **Transactions.** Each row is a 30pt round mark (`DS.Face.ledger`; who or what, never the card that paid), a name and its money. The grey line appears only when it adds a fact. A swap shows both sides. A day's repeats fold when they are one act, with one other side and one token. Money in is green and semibold, out is white. Under way is a thread of bubbles. The dotted line's name stands beside its ring and never on either line: it reads both as strokes, so a month that jumped in a day cannot run its riser through "November", and steps left along the line when no height by the ring is clear (2026-12-23). A mark with no logo is a white letter on `fillStrong`, so it stands as bright as the logos round it (it was grey on `fillFaint` and read as a hole).
- **Wallet pages.** Each opens on its answer in the wallet's card (`DSOpening`), with its windows on the bar under it and one plain line chart. Each section has one gap. A list that does not run by date stands in a bubble, Linked's included (2026-12-22), and the page's one act is your reply under it ("Link an account", as "Follow a wallet").
- **Every money record lies on the paper.** An approval, a Safe change, and a sale, payout, refund or dispute from Stripe, Polar or Dodo draw `MoneyMoveReceipt` like a transfer: the other side's mark and name, when, the figure, and its state as the stamp once it is over (a grant that still stands says Active in attention ink instead). The centred head and the sale's own status box are gone from these sheets.
- **A sheet about one thing is the held token's sheet.** A subscription, a followed feed and a Nymis reading lead from the left with the mark and name on one line, the figure, the facts in `DSSpecTable`, and what you can do as `DSReplyActs` at the foot, the likeliest last. No centred art, no shadow, no door rows.
- **A rating's reading is the held token's sheet too.** Walletbeat's and ETHBEAT's readings lead from the left with the source's round mark and the question on one line; Scan again is a reply at the foot. A place's own links stay rows in its card: they belong to that place.
- **The Safe page's sections are bubbles.** Each section's lines stand in one bubble in the opening card's grey and on its edge, the name over it at the left, as every Wallet page's sections do.
- **ETHBEAT's and Walletbeat's marks are round at the row's size,** as every list mark is; they keep their own shape only larger.
- **An address's card is the held token's sheet.** Its mark and name lead from the left on one line, its verbs are `DSReplyActs` (Explorer the quiet one, then Copy, Name while it has none, Send last), and its history stands in one bubble as list rows; the dots and rail are gone.
- **A person's page and "Everything about" open on the opening card,** the mark and name from the left; a contact's verbs are replies with Pay last, and their addresses and history are rows in bubbles.
- **Every sheet head leads from the left.** The centred head a purchase, a chart, a review and a chain deadline wore is deleted.
- **A verb under a sheet's reading is a reply,** not a door row: ENS renew, revoking an approval, On its way, the lookalike warning, a Bitrefill code, a biller's Manage, setting up the wallet, a signer request. A list of places or links stays rows.
- **A tray ends on the white pill** (`DSAskButton`), drawn only while it can act: Aztec gas, the wallet picker, the export-key tray.
- **A chain's or wallet's check sheet stands its reading on the opening card.**
- **A flagged transfer's evidence stands on the opening card, never on the receipt's paper.** A receipt says money moved; a poisoner's dust, a fake token and a spam claim are the cases where none of yours did.
- **The photo viewer's close is at the foot,** the last control that stood at the top of a screen. Privy's app list and Connection's chains stand in a bubble; an account page's and a Privy app's mark are round.
- **Home's balance names what it leaves out.** A chain that didn't answer, or answered with no prices, is named on the card's lip ("Not counting Base") where the reading's age goes; an old reading keeps its age there instead. A total that quietly omits a chain is a false number.
- **A room has no head card.** The head template and its eight app cards (Stripe, Polar, Dodo, CardPointers, card spend, Privy, Walletbeat, ETHBEAT) are deleted: no page on the phone was handed a head, so none drew. An app's page is its name, its doors and its rows.
- **The old composer has no door.** The full-screen composer was the feed's ask and Find surface, drawn before the redesign. Search hands its words to the Everything page it already opens, and Control Center's Save to Casberi opens a new note. Nothing on the phone raises the composer; its code is deleted behind this. Owner: "retire it".
- **A linked app opens on its Transactions.** Wise, SimpleFIN, Privy, Rocket Money and the card apps had a home of their own behind Open: a crown, a treemap or balance chart and bare section doors, the Wallet's old Home scoped to one app. Home's Linked row never went there; it opened that app's Transactions. Every door does now (the account page's Open, the landing after linking, a deep link), so an app has one page and it is a Wallet page. The Wallet's old Home (crown, balance chart, per-app leads) is deleted with it: no iPhone or iPad draws it, and the Mac build's Wallet Home box is empty. Owner: "tough call ok retire".
- **Needs you.** The page is Home's thread, whole (2026-12-22): each ask is one told bubble that hugs its words, its round mark beside it as the speaker (`dsThread`). No section names and no plates; dated asks keep their day over them.
- **Risks.** Watchlist's shape all the way down (2026-12-23, over a Settings-style page, whose one line cut a risk's reason short): the count, its one list on a plate, your one reply ("Mark all as seen"), then a named plate a section. What you rely on was a thread with a warning triangle a bubble (2026-12-10, when its rows stood bare and read as a terms page); on a plate each service wears its own mark, up to three small ones where a risk names three, and its reason is amber until seen, then grey. What is new comes first, over the earlier order (privacy, permissions, threats), which the rest keeps.
- **A token's sheet.** Its figure, its facts whole to a line (`DSFactLines`), one plain white line with nothing under it (the sheet still drew the area until 2026-12-23; Watchlist's line is the same one) and the pill saying which way, then its verbs as your replies at the foot (`DSReplyActs`; they were two bare words until 2026-12-22).
- **A token you don't hold opens the same sheet.** A treemap tile for a token that is not a holding of yours draws the held token's page: mark and name from the left, the chart, the wallets that hold it where a holding's places stand. It has no figure and no verbs, because none of it is yours to move; where nothing prices the token, one door to Dexscreener stands in the chart's place. It used to be a second sheet with its own centred head.
- **A token you don't hold opens the same sheet.** A treemap tile for a token that is not a holding of yours draws the held token's page: mark and name from the left, the chart, the wallets that hold it where a holding's places stand. It has no figure and no verbs, because none of it is yours to move; where nothing prices the token, one door to Dexscreener stands in the chart's place. It used to be a second sheet with its own centred head.
- **Pages pushed from Settings.** A tray pushed as a page (Contacts, Data, Notifications) stands its name where a Wallet page's stands and its rows in the title's column. A two-word switch at a row's end (Off | On, Dark | Light, `AccountSwitch`) is the bar's white pick at that size. A linked app's own acts (Open, Website, Pause) are replies on your side, and the catalog is titled "Link an account". Round-ups rows wear who you paid (`SubscriptionFace`).
- **Move.** It opens as Home with its content swapped in place (2026-12-23, `design/home-wallet-brief/move-literal.png`; it was a stack of cards behind a black Move card, and the two "made the app feel like two apps"). Home's Private card stands where it stood, with its white balance and its four brand cards in balance order; only the amounts become Copy. Nothing stands behind it: the two cards kept their shapes without their names until 2026-12-26 (owner: "they have no purpose here"), and their room stays empty so the card holds its place. Opened from Public or All, the card turns to Private as Move opens. Under the card, Home's thread: "Public $1,256" as the centred note, Safe as a grey bubble on your side with its mark and Copy (never a green card there), "Make private" in pink with Public's tokens after it, then Buy, Earn, Send and Swap as one row of tiles. No "Receive" or "Move" titles. A token carried to the card is dropped in its empty foot, which says "Drop it here". A tap on a card still opens its lines, and Copy opens it. The tiles are Move's only verb menu: no word list of verbs anywhere (owner, 2026-12-23, it was an old build). Buy's bubble grows into its page (Core Animation); the other three open in place. Pages are a pad: From, To and Amount each a bubble (66pt, 40pt marks, `heading24` answers, the fact at each row's end, the unit flipping on a tap), then Ready as paper. The foot names the missing step. Private comes before Public, and a network before its tokens. A chosen thing gets a 40pt mark, a choice a 30pt one. Text stops growing at the first accessibility size.
- **A move's record.** A receipt is paper: the amount leads, then facts as lines with the name left and the answer right. A line is 38pt and a fact that takes two lines keeps air round it, so a white answer never runs into the grey name under it; Ready's paper holds the whole move, from its title down (owner: with the rows over it, "these lil details on a receipt" read as no receipt; the private pages already printed theirs whole). Torn paper lifts at its foot: a soft shade over the tear and the teeth a step lighter (`MoveReceiptFoot`, owner, 2026-12-23); no grain, fold or other texture. A finished move wears a stamp in the text ink (Received in green). A move behind its sheet shows a glass bar at the foot between the + and Move, one step at a time (it was a paper receipt that tore off, until 2026-12-22); the stamp is the receipt's. One place says a running move: on Transactions and Home its Under way row does, so no receipt stands there; on Home the receipt comes up only to stamp the landing. A private amount's digits turn to dots while its proof is made, then back. Its torn foot is its only tear: a till receipt is torn from a roll, so it has no perforation (one was built and removed, as a second tear mark with no job).
- **Receive.** A deck of Home's cards, each known by its logo. Public stays open, and one private card opens at a time.
- **Sheets.** The thing comes first, then your replies, then what stands around it.

### Bans

- No hairlines, dividers or strokes as separators.
- No plate or card under content outside those Surfaces lists.
- No `.kerning()`, no all-caps.
- No `.font(.system(size:))`, literal colours or literal animation curves.
- No `Button` styled `.plain`.
- No capsule drawn behind content outside `Design/`.
- No custom swipe `DragGesture` in scrolling content; use `swipeActions`.
- A list row's swipe actions only read; a write needs consent in its sheet. A setup list (your wallets, names, followed directories) may swipe a row to Remove, as every iOS list does.
- No glows, coloured shadows or halos.
- No controls at the top of the screen.
- No drawn marks or torn edges on Home. The one exception is the grey marker loop, drawn once round a figure that just changed (`HomeFigureCircle`).

