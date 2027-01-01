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
| 1 | A key opens its page in one go: Home's cards turn into the page's, and the two pages' words are never read through each other | Leaving Home for a move | 0.3 s | Fade | Built, recorded: Send 0.3 s, Earn 0.32 s with no empty page. Waits for its build |
| 2 | Needs you grows out of its row, as Home's other pages do | Where the page came from | 0.25 s | Cut | Built, recorded. Waits for its build |
| 3 | A card on Home opens in one move: it opens and the page makes room together | The card you opened | 0.25 s | Fade | Built, recorded. Waits for its build |
| 4 | A token's page comes out of its card: the card's own line lifts off and lands on the page's head as the page rises | Which token the page is about | 0.55 s, the page's own rise | Fade | Built, recorded. The line reaches the head a few frames before the page does. Waits for its build |
| 5 | Sound for card, key and paper, at the moments that already have a feel; follows the ringer switch | The same events the haptics mark | Under 0.35 s each | Unchanged | Sketched |
| 6 | Swap: the two lines change seats when you turn them round | Which is From and which is To | 0.35 s | Fade | Built, recorded. The line coming up still says To for about 0.1 s before it settles. Waits for its build |
| 7 | The receipt at the end of a send, printed once | The send finished | 0.5 s | Appears | Already plays: recorded from the sample send, the paper is taken, the receipt prints up from the foot and Sent is stamped. About 0.3 s of empty page stands between the two. Not seen on a real send |
| 8 | A deposit goes into Earn: its bar goes into the Earn key, which goes down; opened after, the row you paid into gives and "You have" rolls up | Money starting to earn | 0.32 s and 0.43 s | Bar fades, figure fades | Built for Aave, Olla and Tacit's farms. Recorded from a sample, not seen on a real deposit. Waits for its build |
| 9 | Your first money: the first card comes up into an empty Home | The first balance | 0.5 s, once | Fade | To record and draw |
| 10 | Round-ups: the change lands on its heap | Change saved | 0.4 s | The figure changes | Already plays: recorded from the sample, Saved is stamped beside the figure, which then rolls to the month's. Left as it is |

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
