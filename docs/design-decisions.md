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
Earn's head is `DSTypedHead`; every shut Receive card shows its tail where its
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
(`bubbleHidden`); Paste and Swap's slip keep the bubbles' column; light
mode's resting grey is `#ebebf0` (`DSBubble.field`; its sheet is white). The foot's act is a reply bubble, round but
the thumb's corner, as the menu's Send and Swap are. A page's bubbles land
in turn on the folder spring in its first 0.7s (`DSBubbleClock`,
`bubbleArrives`), a field that takes an answer presses once
(`bubbleAnswers`), and each bubble is one VoiceOver container. Reduce
Motion lands and answers still. No zoom from the menu into a page
(a device-only crash), and Earn keeps its typed head (D25).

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
the same edge, their words in the page's column, and every door's chevron is `tick`, bold. Home has no plate under its feed.
Wallet pages' rows take `rowAirLarger`. Earn's Deposit and Withdraw stand
under its title as Buy's kinds do. The launch screen and the app's window are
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
  so no full-width grey stands under the slip's torn edge.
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
a transaction's sheet and the slip a move prints.
Not on paper: Transactions' head (In, Out, the comparison and its line, off the slip since
2026-12-11), Statement (its slip until 2026-12-15), Places, Fees, Round-ups, Watchlist, Following, Linked.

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
   the day pill's place in the status green for two seconds. No slip of its
   own. Several arrivals play as one; dust, flagged and unpriced money never
   play (the notifier's own rule). The first money an account ever gets
   leaves "Your first money, $120 from ana.eth" under the balance.
   Receive reads as Home's balances: Private and Public are grey pockets the
   places stand up out of, the pocket's front its name and total over the
   last place's foot (`ReceivePocket`, 2026-12-17, over 12-10's title cards
   that headed them: as words the last place read as a capsule, as a front
   card Private read as Tacit's), a gap between the two pockets. A move
   from Public into Private rolls both totals once, Private saying "+$120 ·
   just now" in the confirm ink, grey after 8 s (`PocketMove`). A verb's
   bubble on Move's screen GROWS INTO ITS PAGE (owner, 2026-12-17): it fills
   the screen in 0.36 s, its grey going to the page's black and its word
   rising to the title, and the page is put in under it with no slide;
   Back shrinks it into the bubble (`MoveGrow`). Core Animation, never
   SwiftUI: the page's first frame holds the main thread ~0.3 s. Never
   Apple's zoom transition on a sheet. Reduce Motion, a short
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

- Cohesion pass (2026-12-22, owner, of the page walk's suggestions: "do all the things you suggest", then "the other suggestions you make seem fine to change w/o showing me"): Needs you's page is Home's thread, whole (told bubbles, no Signatures plate, no Cards header); Linked stands in a bubble with "Link an account" as your reply; every list's mark is round at the row's size and under (before this, apps were squircles on Needs you and under way, circles on Linked and Transactions); a token's sheet draws one plain line and its verbs as replies (over the bare words of 12-04); a tray pushed as a page takes a Wallet page's title line and column; an account's row leads with a 30pt mark; Round-ups rows wear who you paid; the two-word switch (Off | On, Dark | Light) is the bar's white pick at a row's size; a linked app's Open, Website and Pause are replies on your side; the catalog is titled "Link an account". Kept: Risks' Privacy header wears Nymis's mark, the only place the page says who scans; the catalog's search stays in the content, which the top-edge rule allows. Waiting on the Home files: the + on Home only.
- Empty pages and tiles (2026-12-22, owner: "we need to make sure we assess widgets, share extension, empty loading and error states"). Walked on a new account: Fees, Places, Statement and Subscriptions drew their short state over a skeleton figure squashed to one line, which read as struck-through words; Needs you, Permissions and Following drew grey rows and no word; Following drew an empty bubble under them. Now every empty Wallet page says its short state in its opening bubble, and nobody followed draws no card. Widgets: Notes and Feed lost the glyph beside their name (Wallet and Watchlist never had one) and the Feed tile's marks are round. The + stands on Home only since ab7245b37, so it no longer waits. Left for the owner: the Feed tile and the share sheet's "Saved to Media" in a money-only app, the Quick Note control product.md says is gone, and Home counting asks its Needs you page does not list.
