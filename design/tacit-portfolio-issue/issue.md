My portfolio showed a total of $0.22 while my Starfish, Tide Pool and private balances weren't in it. Here are two ways to fix that, both in your style: a redesign, and a smaller fix to today's page. The amounts and addresses are made up.

## 1. A redesign

Money anyone can see is above the water. Money only you can see is under it.

![The water clears, TAC sinks as it is made private, then moves down to Starfish, and a claim bubbles up](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign.gif)

**You can press it:** [the prototype](https://github.com/alexanderchopan/tacit/tree/portfolio-prototype/dapp/prototypes/portfolio) is a branch on my fork, four files, with the steps to open it. It connects to no wallet and isn't meant to be merged.

- **Locked:** until you sign, the water is dark and one button, **Show private balances**, would ask for whatever signatures it needs. Today the ways in are links in notes at the bottom of Assets. **Hide** darkens the water again.
- **Three levels, and each step down is the next thing to do:** public, private, earning. Public and private are the same rows, so you can see what is where.
- **Make private** lets the TAC go. It floats while it confirms, then sinks. Above the line it's a picture anyone can read, and under it, it's glyphs.
- **Bubbles** come only from what is earning. When a farm stops paying, its bubbles stop.
- Every balance says which address holds it.
- The water, the starfish and the sunken coin are your own glyph code, unchanged.

| Locked | Open |
|---|---|
| ![Locked](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-locked.jpg) | ![Open](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-open.jpg) |

| A new wallet | On a light page |
|---|---|
| ![A new wallet](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-empty.jpg) | ![On a light page](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-light.jpg) |

<details><summary>On a phone</summary>

| Locked | Open |
|---|---|
| <img src="https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-phone-locked.jpg" width="320" alt="On a phone, locked"> | <img src="https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/redesign-phone-open.jpg" width="320" alt="On a phone, open"> |

</details>

Points, NFTs, loans and the other pools aren't drawn yet.

## 2. Today's page, fixed

The same cards in the same places, if you'd rather start small.

- "Public only. Your private balances are locked" under the total, with the one button beside it.
- The connected address at the top, and its ending beside each balance.
- Needs you and Positions appear once they have something in them.
- Claimed rewards move to History. A claimed airdrop still shows its full amount under Rewards, so it looks like money I have yet to get.
- A token held in one place says its amount once, not "0.11" and then "0.11 Public".

| Locked | Open |
|---|---|
| ![Locked](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/tweak-locked.jpg) | ![Open](https://raw.githubusercontent.com/casberi-app/casberi/aed461559f59d517a6fa582734e943155f3a5c74/design/tacit-portfolio-issue/tweak-open.jpg) |

We did these off the cuff. If you like where they're going, we'd love to do more detailed redesigns of any or all parts of the Tacit site, and we're happy to open the PRs.
