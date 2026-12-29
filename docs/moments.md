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

Each entry is proposed until it is ruled on; built ones wait here until their build ships. The drawings are in `design/design-pass-2026-12-28/` (open `index.html` through a local server).

| | Moment | Marks | Length | Reduce Motion | State |
| --- | --- | --- | --- | --- | --- |
| 1 | Make private: the colour pours into the pocket, the paper goes in a notch at each step, the stamp lands, the last of it is tucked, Home's Private view comes in round the card | Your money going private, step by step | 0.5 s, the wait, 0.5 s, 0.4 s | Each state fades | Built, ships next |
| 2 | Ready: the paper comes up from the foot behind From, To and Amount | Nothing left to choose | 0.42 s | Fade | Built, ships next |
| 3 | Send: the paper lifts as the hold lets go and is stamped when sent | Your send leaving, then sent | 0.26 s, 0.14 s | The stamp appears | Built, ships next |
| 4 | A payment lands on its card: the card gives and its figure rolls, the balance rolls only what changed | Money in | 0.42 s | Figures fade | Built, ships next |
| 5 | Receive: each card turns about its own middle, so a back shows as soon as a front is gone; the balance rolls | The cards' backs | 0.54 s | Fade | Built, ships next |
| 6 | A page grows out of its row, solid from the first frame, and closes back onto it | Where the page came from | 0.32 s | Cut | Built, ships next |
| 7 | A finished move: one bar at the foot from first step to Sent, then down into the month's row, whose figure rolls and is circled once | The month's figure changing | 0.32 s, circle 0.7 s | The figure changes | Built, ships next |
| 8 | Sound for card, key and paper, at the moments that already have a feel; follows the ringer switch | The same events the haptics mark | Under 0.35 s each | Unchanged | Sketched |
| 9 | Depth in the stack: the cards behind move a point or two with the phone's lean | The phone's lean (answers the hand, marks no event) | Follows the hand | Still | Built, ships next |
| 10 | A pick: the cards' words go out and come back at the middle of the cross-fade | The view picked | 0.18 s | Unchanged | Built, ships next |

## To record and draw next

Not on the list until each has a recording of today and a drawing: the Notes pocket changing cards, a note deleted, Swap's two tokens changing seats, a deposit going into Earn's card, the wallet stepping aside for Buy, your first money, the printed receipt at the end of a send, the Round-ups heap.

## Shipped

Move an entry here with its build when it ships, so the list stays a queue.

| Build | Moment |
| --- | --- |
