# Moments

A moment is a short piece of motion, feel or sound that marks something real. Every release ships one new or improved moment, taken from the top of this list.

## What a moment must do

- Mark something that happened: money arrived, a send left, a page came out of its row. Motion that marks nothing is decoration.
- Stay under a second, unless it covers a wait that is already there.
- Never slow a repeated act. A key, a pick and a row answer at once, every time.
- Have a Reduce Motion form that says the same thing without travel.
- Use the materials as they are: a card is soft, a key is small and crisp, paper is the heaviest, glass floats and says nothing. No glows, no new colours, no new figures, no explaining lines.

## How to add one

Record the moment on the simulator and read it frame by frame before and after (`xcrun simctl io <udid> recordVideo`, frames by their real timestamps). Judge it at real speed and four times slower. A moment that changes a Move page's layout is shown as a render before it is built.

## The list

Each entry is proposed until it is ruled on; built ones wait here until their build ships, then move to Shipped. The drawings are in `design/design-pass-2026-12-28/` (open `index.html` through a local server).

| | Moment | Marks | Length | Reduce Motion | State |
| --- | --- | --- | --- | --- | --- |
| 1 | A key opens its page the way Buy does: the cards that stay hold still, what leaves drops away, what is new comes up | Leaving Home for a move | 0.3 s | Fade | Recorded. Buy does this today (0.33 s). Send cross-fades with both pages' words on top of each other for about 0.15 s. Earn is empty for about 0.1 s, then its table appears in one step. To draw |
| 2 | Needs you grows out of its row, as Home's other pages do | Where the page came from | 0.32 s | Cut | Recorded. The page arrives in one frame today, then settles for 0.3 s |
| 3 | A card on Home opens in one move: it opens and the page makes room together | The card you opened | 0.3 s | Fade | Recorded. Two moves today: the card opens (0.23 s), a pause, then the page scrolls (0.32 s) |
| 4 | A token's page comes out of its card: the mark and figure travel from the row to the page's head | Which token the page is about | 0.4 s | Fade | Recorded. The page rises from the foot today (0.5 s) and its chart draws from the left; nothing ties it to the row. To draw |
| 5 | Sound for card, key and paper, at the moments that already have a feel; follows the ringer switch | The same events the haptics mark | Under 0.35 s each | Unchanged | Sketched |
| 6 | Swap: the two tokens change seats when you turn them round | Which is From and which is To | 0.3 s | Fade | To record and draw |
| 7 | The receipt at the end of a send, printed once | The send finished | 0.5 s | Appears | To record on a real account (the demo stops at the hold) and draw |
| 8 | A deposit goes into Earn: the row you paid into gives and its figures roll | Money starting to earn | 0.42 s | Figures fade | To record on a real account and draw |
| 9 | Your first money: the first card comes up into an empty Home | The first balance | 0.5 s, once | Fade | To record and draw |
| 10 | Round-ups: the change lands on its heap | Change saved | 0.4 s | The figure changes | To record and draw |

A moment marked "To record" is not built until it has a recording of today, and one marked "To draw" until it has a drawing.

Recorded and left alone, because they already answer well: a token carried from its row into From (0.42 s), a place picked as To (0.18 s), Receive's cards turning in place (0.57 s), the month's Spent row opening its page (0.3 s), Linked opening in Home's list (0.3 s).

## Shipped

Move an entry here with its build when it ships, so the list stays a queue. Make private has since become part of Send, and the demo stops at the hold, so the rows about Make private, the hold, a finished move and a payment landing have not been recorded again; check them on a real account before relying on them.

| Build | Moment |
| --- | --- |
| 1261 | Make private: the colour pours into the pocket, the paper goes in a notch at each step, the stamp lands, the last of it is tucked, Home's Private view comes in round the card |
| 1261 | Ready: the paper comes up from the foot behind From, To and Amount |
| 1261 | Send: the paper lifts as the hold lets go and is stamped when sent |
| 1261 | A payment lands on its card: the card gives and its figure rolls, the balance rolls only what changed |
| 1261 | Receive: each card turns about its own middle, so a back shows as soon as a front is gone; the balance rolls |
| 1261 | A page grows out of its row, solid from the first frame, and closes back onto it |
| 1261 | A finished move: one bar at the foot from first step to Sent, then down into the month's row, whose figure rolls and is circled once |
| 1261 | Depth in the stack: the cards behind move a point or two with the phone's lean |
| 1261 | A pick: the cards' words go out and come back at the middle of the cross-fade |
| 1261 | Make private's places are dealt top first, late figures roll in, and the card you tap is carried into To |
| 1261 | Hold: the key goes down under the thumb and comes back when it lets go |
| 1261 | Ready and Send: the lifted paper has its shade and gives as it is handed over |
