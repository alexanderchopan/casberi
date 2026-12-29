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
| 1 | Sound for card, key and paper, at the moments that already have a feel; follows the ringer switch | The same events the haptics mark | Under 0.35 s each | Unchanged | Sketched |
| 2 | A month's row opens its page: Places and Subscriptions grow out of their rows, as Home's pages do | Where the page came from | 0.32 s | Cut | Cuts in one frame today; no drawing needed, it is moment 6 on one more page |
| 3 | Swap: the two tokens change seats when you turn them round | Which is From and which is To | 0.3 s | Fade | To record and draw |
| 4 | A deposit goes into Earn's card: the card gives and its figure rolls | Money starting to earn | 0.42 s | Figures fade | To record and draw |
| 5 | Your first money: the first card comes up into an empty Home | The first balance | 0.5 s, once | Fade | To record and draw |
| 6 | The Notes pocket changing cards | The folder picked | 0.3 s | Fade | To record and draw |
| 7 | A note deleted: its paper leaves the pocket | The note gone | 0.3 s | Fade | To record and draw |
| 8 | Buy: the wallet steps aside for the shop | Leaving your money for a shop | 0.32 s | Fade | To record and draw |
| 9 | Round-ups: the change lands on its heap | Change saved | 0.4 s | The figure changes | To record and draw |
| 10 | The receipt at the end of a send, printed once | The send finished | 0.5 s | Appears | To record and draw |

A moment marked "To record and draw" is not built until it has a recording of today and a drawing.

## Shipped

Move an entry here with its build when it ships, so the list stays a queue.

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
