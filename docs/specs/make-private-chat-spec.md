# Make something private, as a chat (spec, 2026-12-17, built)

Built the same day: every Make private door opens the thread (the owner's "Yes, build it").
Since 2026-12-23 one tap opens a place, the choices stand over the cards, and
ETH and dollars on Base or Robinhood go straight into Privacy Pools
(`docs/product.md`, Make private). The tokens stand on Safe's green card, as
Send lists them, and the private places come only once one is picked.
Since 2026-12-27 the answer is a matrix (Hides, Ready, Cost, Earns), with no
second question and no choices to tap; the choices are Send's alone.

## The job

Someone holds USDC in public and wants it private. They do not think "Send",
and they cannot tell the places apart. They should be able to say what they
want, see how the places differ, and tap one.

Move's cards and its four verbs do not change. The chat opens from the line
already on the Move card, **Make something private**.

## The thread

1. **Casberi:** "What do you want to make private?"
   Your public tokens, largest first: mark, name, network, dollars.
2. **You:** USDC (your tap, as your bubble).
3. **Casberi:** "Three places take USDC. What each earns:"
   - Aztec: Nothing
   - Privacy Pools: 2.0%, in Aave
   - Railgun: Nothing
4. Under it, questions you can ask, as reply bubbles:
   **How soon? · What does it cost? · Any limits? · Who can I pay?**
   A tap puts the question in the thread as yours, and Casberi answers with
   the same places in the same order, one figure each. A question asked leaves
   the row.
5. Tap a place in any answer. Its page opens as it does today, with the token
   filled in and the amount empty. Back returns to the thread.

One question at a time is what makes this a comparison: the answers are one
column of figures, not three paragraphs to hold in your head.

**Rules.** Places are A to Z in every answer. Nothing is marked best, and
nothing is picked. A figure not read yet is a typing bubble, then "Not read",
never a guess. The places' rows never show what you already hold there.

**One place only** (LINK, DAI): no comparison. "Railgun takes LINK. It costs
0.25% and is private in about an hour." with one reply, **Use Railgun**.

## The answers, for moving in

| | Aztec | Privacy Pools | Railgun |
|---|---|---|---|
| Takes | ETH, USDC, WETH | ETH, USDC, USDT | Any Ethereum token |
| Earns | Nothing | Aave's rate, live, after the pool's 20% fee | Nothing |
| How soon | 5 to 15 minutes | 15 min to hours | About an hour |
| Cost | 0.5% | 0xBow's vetting fee, read live | 0.25% |
| Limits | $100 a day without a co-signer | A minimum, live (about $11 or 0.005 ETH) | None |
| Who can I pay | Aztec accounts; Ethereum addresses in about an hour, 0.5% | Anyone, for a small relayer fee | Anyone on Ethereum, 0.25% plus a fee |

Ethereum's network fee applies to all three and depends on the amount, so the
place's own page says it, as now.

**With a Tacit account:** ETH adds Starfish, TAC adds Tacit (earns a share of
the chain's fees). Starfish can be full; a full one says so and is not a tap.

**Earn's other rows stay in Earn.** A Tacit farm and Starfish's wstETH turn
your token into something else, and Olla stakes AZTEC in public.

## What reading the code changed

- **Receive's facts cannot be reused.** They describe being paid, not moving
  in: Aztec is "about 20 seconds" there and 5 to 15 minutes here. The right
  words are in `AccountsGuide`. One new model holds the table above, and the
  guide and the chat both read it.
- **A new person would see no rate.** `PrivateMoneyStore.readYield` asks
  nothing until you hold private money. The chat must ask with
  `including: .ethereum`.
- **The rate is per token.** 2.0% on USDC and 1.2% on ETH (measured
  2026-11-22), so the answer uses the token picked, never a range.
- **Today's lines in Send need correcting.** "Pays Aztec accounts" leaves out
  that Aztec also pays Ethereum addresses.

## Tokens on Base and Robinhood

Most public money is there, so the first question lists it too.

- **First build:** "Your USDC is on Base. To make it private, move it to Ethereum first."
  with one reply, **Swap it to Ethereum**.
- **Later:** Privacy Pools' one-time address already takes ETH and USDC paid
  on Base, and ETH and USDG on Robinhood, and carries them in by itself. Your
  own account could pay it directly, in one step. Not checked yet.

## Decided

1. **The other doors.** Make private on a token's page, its long
   press and Home's bubble open this thread with the token already answered,
   and Send goes back to exactly what it was. One comparison, in one place.
2. **The first answer.** what each place earns, the biggest
   difference for ETH, USDC and USDT.

## Settled while building

- Privacy Pools charges 0xBow's vetting fee to move in, read from the
  Entrypoint with the minimum (`PrivateMoneyStore.vettingBps`).
- Starfish and Tacit quote their fee on their page: the thread says "Quoted
  first".
- A place's back returns to the thread, its answers as they stood.
- No foot act: a place is chosen by tapping its row.

## The pocket (2026-12-17, same day; its box is gone, the cards stand on the page)

The thread's answers became the Private pocket (owner: "the pocket is the
comparison"). The page leads with the pocket, every place this phone has;
a token answered leaves only the places that take it, each card saying
under its name what it earns. Earns, How soon, Cost, Limits and Who you can
pay are one choice (`Chip`) under the thread: a pick changes the cards'
lines in place instead of adding an answer. The lead lines went with the
answers. Make private moved from Move's card to Public's pocket, and Move's
card lost its grey and its total. Starfish has no colour of its own: its
card is a step deeper than Tacit's orange.

A move lands in the pockets (`PocketMove`): your own move finishes in one of
four engines, and Privacy Pools' only once vetted, so Move's pockets watch
the result instead. When Private grew and Public shrank by about the same
(within a quarter, a dollar at least) since Move last showed them, both
totals stand where they were, then roll to the new ones as Private says
"+$120 · just now", grey after 8 s. Money paid to you, prices moving both
and a send out of Private never play. The place it went to is not known
from the totals, so no card is brought forward.

## Four fixes (2026-12-17, same day)

- The pocket is shut until a token is answered (owner: the five cards said
  nothing before then and pushed your tokens off the screen).
- A Base or Robinhood token's "Swap it to Ethereum" fills Swap's To with the
  same token on Ethereum, and the plan is kept (`privateAfterSwap`): the
  landed receipt offers Make private, or a toast does where the sheet has
  closed (`MoveSentence.offerPrivate`). Another verb drops the plan.
- Every first line says "Earns": a bare "Nothing" read as nothing of yours.
- The choices stand right under the cards they change, at the left.

## It is Send (2026-12-17, owner: "it literally IS send the user is sending from")

- The token answers are `MoveTokenGrid`, Send's list, by network; no bubble
  of a token is drawn by hand. The answered token is its own row, alone; a
  tap on it brings the list back.
- A place's card ends in your balance there (`held`), the figure Send's To
  prints beside the same place.
- Send's Privacy Pools row says what it earns once a token is picked, in
  `PrivatePlaces.earns`' words.
- Its Back slides home; only a verb's page shrinks into a bubble.
- Send's To draws the thread's table (`PrivatePlaceTable`) for a public
  token in From, and every door lands on that Send (`doorOnSend`): To open
  with a token in hand, From open without one, and what the token needs
  first said under To (`PrivateDoorNotes`). `MakePrivateChat` is the split
  alone.
- Earn's private Aave row and the thread read one rate
  (`ReceiveWords.Pools.current`).
- A swap that crosses to Ethereum holds its Make private offer
  (`privateOnArrival`) until Across fills it: the receipt gains the row, or a
  toast says so where the receipt has gone.
- Not done: one transaction that crosses and moves in. Across would have to
  call each place's contract on arrival; until that is measured, the cross
  is its own move and Make private follows it.
- Move's screen follows the theme: it was held dark, and on the light page
  its title and verbs were white on white.

## Done when

- USDC, ETH, LINK and a Base token each walk through on the simulator.
- VoiceOver reads each answer as place then figure; the largest type wraps.
- A harness holds the facts table: every place and token has an answer, and an
  unread figure never prints a number.

## Tacit, when it is yours (2026-12-18)

- Tacit (V1) takes ETH as well as TAC: the card opens Send with To filled as
  Tacit, its pool's deposit address on Ethereum (`tacitPoolAddress`). Its
  lines: Earns nothing, In a few minutes, Just the network fee.
- A token neither Tacit nor Starfish takes: "Tacit only holds TAC and ETH." and
  Swap it for TAC (Swap on Ethereum, TAC as what you get).
- A Tacit reading and no co-signer: "To use Tacit, add a co-signer first." and Add a co-signer (Security). The demo always has one, so this
  reply is not seen there.

## The thread reads down (2026-12-18)

- Order: "What do you want to make
  private?" → your token → "Where should it go?" → the places, as cards →
  the chips → your answer (the place) → the reply that opens Send.
- Each card: name and its line on the left; Move in (Chosen once tapped) and
  what you hold there on the right, in the card's own ink.
- `PrivatePlaces.best`: the one place strictly ahead on Earns (rate), How
  soon (minutes) or Cost (fraction), every figure read; else no word.

