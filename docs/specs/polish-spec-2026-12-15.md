# Polish spec, 2026-12-15

43 screens of the 16:59 build (4.0.4, 1180) on an iPhone 17 simulator: dark,
light, and large accessibility text. Judged by Crafted (calm, polished, alive).
Move and the Transactions list are left out: Move is settled, and the list was
being redrawn in another session. Paths are under `Casberi/Casberi/`.
Sizes: S an hour or two, M a day.

## Fix first

1. **Light mode has the greys backwards.** The balance, a page's answer and
   Home's messages are `#ebebf0` on a `#f2f2f7` page, a contrast of 1.06:1, so
   they nearly vanish. The lists under them are white and stand out. In dark,
   answer and list are the same `#121214`. Light also gives `news` and `quiet`
   one value, so what needs you looks like any other message.
   Fix: `news` becomes white, as `SectionPanel.fill` is; `quiet` goes a step
   darker than it is now. Check `step` and the slip on the same pass.
   `Design/DSBubble.swift:16-31`. S
2. **In and Out shrink separately.** Each figure has its own
   `minimumScaleFactor`, so at large text +$3,212 is drawn smaller than -$336.
   Long amounts will do it at ordinary sizes. Fix: one size for the pair,
   stacked when it does not fit. `Screens/WalletActivityFigure.swift:181`. S
3. **Money is cut at large text.** Under way reads "€141 arri...", and the
   floating title "Home · Accou...". Fix: let the line wrap; drop "Home ·"
   from the pill before cutting the page's name. S

## One rule, several spellings

4. **A row's money stands at two heights.** Positions, Permissions and
   Subscriptions set it on the name's line. Holdings' places and Following
   centre it on the row, which the design system rules out ("never centred on
   the row"). Fix: baseline it in those rows; `trailingBesideLine: true` is the
   switch on Following (`Screens/FeedScreen+Followed.swift:98`), and the other
   callers need a look too. S
5. **The first ask on Home breaks the one row shape.** Every other ask is a
   small amber line over white words. Wise's is a small grey line over a large
   amber figure, the loudest thing after the balance. Fix: amber on
   "Wise · Deposit", the figure white. `Screens/FeedScreen+Scroll.swift:720,
   783`. S
6. **Two pages open 4pt lower.** Permissions and Following start their first
   bubble at 140pt, the other Wallet pages measured at 136pt. The title's
   distance jumps as you move between them. S
7. **Account and Apps kept the old plates.** Both round all four corners; the
   Wallet's bubbles have the pointed one. Account's plates are also `#1c1c1e`
   where lists are `#121214`. Apps' search field is a literal 12pt radius above
   22pt bubbles (`Shell/LibrarySearch.swift:123`). Fix: the list grey and one
   corner on both, the field at the bubble's radius. S
8. **Who sees what is a page from before the bubbles.** No "Accounts ·" title
   (`Screens/NetworkReachScreen.swift:142` passes no `root:`, as Contacts and
   Calendars do), so it falls back to a lone back button, and it opens on three
   lines of grey text. Fix: give it the title, and open on one bubble: how many
   services see your IP. S-M
9. **App pages put acts on the left.** GitHub's "Share this week" is a row
   whose icon hangs about 11pt outside the column, directly under two doors
   that look the same. Fix: make it a reply on the right, and put Coming up and
   Following in the reply bubble Statement uses.
   `Screens/FeedScreen+ShapedSections.swift:817`. M
10. **Notes' chips are tighter than Holdings'.** Three chips with room to
    spare use the `tight` setting meant for Home's long row.
    `Screens/FeedScreen+NotesRoom.swift:104`. S

## Say less, draw less

11. **A blank chart box.** When one Holdings view has history and another does
    not, the empty one keeps the full height: Public showed $1,256 over about
    150pt of nothing. The height is right, so a pick never moves the list; the
    blank is not. Fix: a flat line with today's dot.
    `Screens/FeedScreen+WalletRoom.swift:217`. S
12. **Fees looks as if it never finishes loading.** With no sends it draws the
    grey bars used for waiting, under "$0.00". Fix: "No sends yet" alone, no
    list. This trades against the old rule that an empty page draws what would
    fill it (§769). `Screens/FeedScreen+WalletPages.swift:1166`. S
13. **"More than by now in November"** is hard to read, on Statement and
    Transactions. Fix: "$1,169 more than this time in November". S
14. **Said twice.** Following says "2 new" and then heads the list "New".
    Round-ups says "Set aside" over the figure and "Set aside on Aave" under
    it. Fix: Following's list leads with what moved, no name; Round-ups'
    sentence starts "Earning on Aave". S

## Fine touches

15. **The minus sits 5pt in.** On Home "-$143" starts about 5pt right of
    "Transactions" above it, at the page's second-largest size. Fix: hang the
    sign so its ink meets the column. S
16. **Name the repeated motions.** The rule is never a literal curve. The same
    slip spring is written out by hand on Home and in the Move slip, the stamp
    spring in three files, the fading highlight in several. Fix: three tokens
    in `DS.Motion`, then an audit count so it only falls. S

## Yours to decide

A. **"4 more in Wallet" on Home.** You ruled that nothing new is folded and
   every app that asks gets a row. The Wallet's asks still share one. Pick:
   give each its row, or keep the fold because it is one page.
B. **Wallet-only Home with an ask.** It was meant to be one screen. With an ask
   only one of the three Latest shows. Pick: small Latest rows when something
   needs you, or let it scroll.

## Left alone on purpose

The balance, the five places, pink, the gray loop, the Move button over a
list's end, Receive, and Move.
