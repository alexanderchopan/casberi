# Receive: polish, surprise and delight for the cards (2026-12-10)

The owner asked "how to polish and add surprise and delight to receive the cards".
This spec builds on "Receive is a wallet of cards" (user, 2026-12-09: "A! i LOVE IT").
It comes from reading `Design/ReceiveCard.swift`, `Screens/ReceivePlace.swift`,
Receive's stack in `Screens/MoveSentence.swift` (2733-2860) and the rulings. No
simulator pass was run for it, so measure each item before building it.

Lens (Crafted): **Calm** is minimal and smooth. **Polished** is fast, exact and
consistent. **Alive** is responsive and never in the way.

Size: S is under half a day, M is about a day, L is more than a day.

---

## Ranked items

### 1. Your public account is always open, so the page has two open cards (M · Calm, Polished)
- **What's wrong:** `MoveSentence.swift:2828-2848` builds the public `ReceiveCard` with no
  `front:`, so it is always open. The private cards fold into a stack, and its front
  defaults to `stack.first` (`:2757`), which is Aztec. Every visit therefore opens on
  two open cards: Aztec, which is rarely the one wanted, and Public. The stack never
  reads as one wallet. The owner: "it does affect the experience".
- **Options:**
  - **(a) One open card on the page (recommended).** Both groups keep their heads
    (Private, then Public, prd §1985) and their order. One `front` binding covers
    every card, and Public is open by default. A tap on a private card opens it and
    shuts Public to its head (mark, name, `...e07a`, "Base, Ethereum, Robinhood only").
    This keeps "Private first in every list", because the order is unchanged and only
    the default open card differs. It also opens the card a person needs most, since
    sends are mostly to yourself and the public address is what you paste.
    Mocked in `design/mockups/accounts-guide-colours.png`, panel 4.
  - (b) Public stays open but sits shorter and quieter: its lines fold to one, and
    Copy stays. This keeps two open cards and goes against "Receive keeps every line
    of every place" (2026-11-30). Not recommended.
  - (c) One stack with Public leading. This breaks Private first. Dropped.
- **The change:**
  - Pass one `front` binding to all five cards, defaulting to `"public"`.
  - Keep `first:` per group, so each group's first card overlaps nothing under its head.
  - Keep `receiveFront` in an `@AppStorage` per device, so the last card you used is
    open next time. Fall back to Public if that place has gone.
- **Why it delights:** the page opens on the one card you came for, and the rest stay
  quiet underneath like a wallet in a pocket.

### 2. Opening a card is a hard swap, so the name jumps and the height snaps (M · Polished, Calm)
- **What's wrong:**
  - `ReceiveCard.swift:33` swaps between two different views: the shut button's head
    (mark, heading17 name, fact15 line) and `ReceivePlace`'s head (mark, name, tail,
    Copy). Their names sit at different places, so the name visibly re-lays.
  - The content has no transition. It runs on `DS.Motion.standard` (bounce 0.15), so
    the stack below overshoots when a card grows.
- **The change:**
  - Give the mark and name one `matchedGeometryEffect` id per card, so they stay put
    while the line crossfades into tail and Copy.
  - Give the lines `.transition(.opacity)`.
  - Drive the stack's movement on `DS.Motion.glide`. The open card is an indicator of
    position (prd §667: "an indicator that names a position takes glide").
- **Why it delights:** the card seems to slide out of the stack rather than being
  replaced, which is the feeling of a real wallet.

### 3. Privacy Pools reads its addresses only while its card is open (M · Alive, reliability)
- **What's wrong:** `ReceiveCard` builds `content()` only when the card is open (`:33`).
  `ReceivePoolsPlace` runs the 15 s `FreshReceive.check` and the ASP read from inside
  that content (`ReceivePlace.swift` at 161 onward). So with Public open by default (item 1),
  or any other card in front, money reaching a one-time address is not looked at
  while you watch the page.
- **The change:** lift the check to the page (`receiveAddresses`' `.task`) while
  Receive shows, whichever card is in front.
- **Why it matters:** this is what makes items 4 and 5 honest.

### 4. A shut card that has news says so (M · Alive)
- **What's wrong:** a shut Privacy Pools card always reads "ETH, USDC, USDG"
  (`receiveCardLine`, `MoveSentence.swift:2862`), even while $120 waits for approval
  or for gas.
- **The change:** a shut card's line takes its newest status where one exists, in that
  state's ink: "$120 checking", "Needs gas", "$120 not approved". Otherwise it takes
  its rule. Use `ReceivePoolsPlace.status`, which is already written.
- **Why it delights:** the stack tells you which card to open.

### 5. Money that arrives while Receive is open (M · Alive)
- **What's wrong:**
  - Home prints the "Received" slip (`MoneyArrival`).
  - Receive, the page you are on while you wait for money, shows nothing.
  - Privacy Pools' Status lines are the only change you can see.
- **The change:**
  - When a read lands money at a place on this page, bring that card to the front on
    `glide`.
  - Add one fact line in `DS.confirmInk`, "Received $120 · just now", which settles
    to grey after 8 s.
  - Use one `DSHaptic.success()`.
  - Follow the notifier's rule: no dust, nothing flagged, nothing unpriced. Several
    arrivals make one line.
  - No glow, pulse or coloured shadow (no auras).
- **Why it delights:** you send to yourself, watch your own phone, and see the money
  land on the card you copied from.

### 6. Privacy Pools' pale card disappears in the light theme (S · Polished)
- **What's wrong:** `ReceiveCardTint.pools` is a fixed `#f2f1ec` (`ReceiveCard.swift:88`).
  The light theme's page is the grouped grey `#f2f2f7` (see `SectionPanel.fill`'s
  comment, `FeedScreen+Scroll.swift:1305`). The card and the page are almost the same
  value, so the card has no edge.
- **The change:** in light, make the tint adaptive to a step deeper (for example
  `#e6e3d8`). Keep dark's value.
- **Check:** contrast of `textSecondary` (`#3c3c43d6`) on that tint.

### 7. Dynamic Type and VoiceOver on the stack (S · Polished)
- **What's wrong:**
  - The shut line is `lineLimit(1)` with `minimumScaleFactor(0.8)` (`:47-51`).
    At accessibility sizes "Another Railgun balance only" is cut.
  - The overlap is a fixed s3 (`:27`), so large type crowds the next card.
  - VoiceOver hears "Railgun, Another Railgun balance only, Shows its lines". It is
    not told which card is open or how many there are.
- **The change:**
  - At `dynamicTypeSize.isAccessibilitySize`, allow 2 lines and scale the overlap with
    `@ScaledMetric`.
  - Give the open card `.isSelected`.
  - Make the label "Railgun, 3 of 5, Another Railgun balance only".
  - Under Reduce Motion, item 2 becomes a crossfade with no travel.

### 8. A card is a slab, so it should press like one (S · Polished)
- **What's wrong:** the shut card uses `RowPress()` (`ReceiveCard.swift:63`). Prd §965
  gives `PressSpring` to "a disc, chip, face, tile or slab". A whole tinted card is a
  slab, so it should dip as a whole under the finger.
- **The change:** use `PressSpring` on the shut card. The open card's Copy head keeps
  `RowPress`.

### 9. The guide and Receive disagree (S · Polished, honesty)
- **What's wrong:**
  - `AccountsGuide.accounts` (`Model/AccountsGuide.swift:66-131`) lists Safe first,
    which breaks Private first (2026-12-08).
  - It calls the public account "Safe", while Receive calls it "Your public account".
  - It has no Tacit, although Receive does. Its intro says "three private ones"
    (`:57`), but Receive draws four private places when Tacit is read.
- **The change:**
  - Order Aztec, Privacy Pools, Railgun, (Tacit), then Public.
  - Add Tacit's part, with words to be settled with the user.
  - Count the private accounts from what is drawn.
- **Note:** this is copy, so the user settles the words line by line, as for §1948.

### 10. The copy moment (S · Alive)
- **What's wrong:**
  - Copy turns into "Copied" in `confirmInk` for 1.2 s and sends `DSHaptic.tap()`
    (`MoveSentence.swift:2923`). This is right but quiet.
  - The tail you copied ("...e07a") does not take part.
  - Privacy Pools runs a second timer of its own (`ReceivePlace.swift:276-290`).
- **The change:**
  - During those 1.2 s, the tail takes `textPrimary` and "Copied" crossfades with
    `dsSymbolSwap`-style motion. The ink says "this is what is on your clipboard".
  - Give Privacy Pools the same `markCopied` path, so every card behaves alike.
  - Keep `tap`. A copy is not a success the way money landing is.

### 11. The first open of the day deals the stack (M · Alive)
- **The change:**
  - The first time Receive opens in a launch, the private cards rise into their
    overlap from 0, 40 ms apart, on `glide`. After that they never move.
  - No haptic.
  - Off under Reduce Motion.
  - Off when Receive opens from a hold on Move while the Move menu is still animating.
- **Why it delights:** the page feels like a wallet being opened, not a list being
  drawn.
- **Risk:** prd §651 (work inside frames). Measure on the phone before keeping it.

### 12. Tacit's shut line is a count, while every other card's is a rule (S · Polished)
- **What's wrong:** "3 addresses" (`MoveSentence.swift:2810`) is the only shut line that
  does not say what the card takes or who pays it.
- **The change:** use "TAC, ETH", what it takes, matching Privacy Pools' "ETH, USDC, USDG".

### 13. Share an address from a card's long press (S · Alive)
- **What's missing:** the only way to get an address to your Mac or to another wallet
  app is Copy.
- **The change:**
  - Add a `contextMenu` on a card's head with Copy and Share (`ShareLink`, with
    `.buttonStyle(.plain)` per `sharelink-style-audit.py`), sharing the full address
    as text.
  - Privacy Pools shares an unused one-time address.
  - No QR.

### 14. iPad and Mac (M · Polished)
- **What's missing:**
  - On the Mac the cards stand at the 620 pt measure with no hover.
  - ⌘C does nothing on the open card.
- **The change:**
  - Add a `.hoverEffect` lift on shut cards.
  - Route ⌘C to the open card's address through `Shell/MacRowHandoff.swift`'s resolver.
  - The arrow keys move the open card.
  - Do not lay the cards side by side, because the stack is the design.
- **Note:** the Mac does not ship now (memory, 11-23), so this is the lowest rank.

### 15. Contrast under Increase Contrast, on every tint (S · Polished)
- **What's wrong:** `textSecondary` becomes `#ebebf5c9` under Increase Contrast. Nothing
  checks it against the five fixed tints.
- **The change:** a ratio check for each tint, in each theme, at each contrast setting.
  Add it as a row in `design-ramp-audit.py`, or as a small self-test, so a new tint
  cannot ship below 4.5:1.

### 16. Performance (S · Polished)
- **What's wrong:** each card's content is built only when open, which is good. However:
  - `TacitAccount.shared.reading` is read in the body (`:2752`).
  - `AztecAccountStore.shared.shown` is read in the body.
- **The change:** confirm both are stored reads and not fetches (prd §628). After item 2,
  measure that a card change redraws only two cards. "Move redraws measured cheap"
  says not to split views without a phone number.

### 17. Haptics (S · Calm)
- One act gets one haptic: `selection` to open a card, `tap` to copy, `success` only
  for money landing (item 5).
- Nothing on scroll, the deal (item 11) or Reduce Motion paths.
- No change to today's two.

---

## Dropped: each would break a ruling

- A QR on a card, front or back (no QR on Receive).
- A glow, coloured shadow or lift shadow under the front card, as Apple Wallet's stack
  has (no auras).
- Card art: patterns, gradients, a large watermark mark, chip or number graphics.
  These are decoration, and colour names the place and nothing more.
- Swiping or dragging a card out of the stack. A child `DragGesture` beats the scroll
  on a device (gotchas).
- A sound when money lands (the user hates sound).
- An explaining sentence under the stack (no subtext; one `DSFootnote` at most).
- The words "coin", "we" or "us" in any new line.

## Suggested first batch
- **Items 1, 2, 3, 6, 7, 8.** These fix the structure: one open card, the slide, Privacy
  Pools reading while shut, the light-theme card, accessibility and the press. Then
  verify once.
- **Second batch: items 4, 5, 10, 12, 9.** These are the Alive half. Item 9 needs the
  user's words.
- **Later: items 11, 13, 14, 15, 16.**
