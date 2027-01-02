# App Store copy

Last applied 2026-09-07 (iOS). Read back through the App Store Connect API on 2026-09-03. Field
editability while a version is in review is recorded in the
`store-metadata-editable-in-review` memory: promotional text and review notes
take a PATCH, description / What's New / keywords / subtitle answer 409.

Caps: description 4000, What's New 4000, review notes 4000, keywords 100,
promotional text 170, subtitle 30.

**Live subtitle (read 2026-09-27, `asc-copy.py read`): `One app for your things`** — both the
live appInfo (READY_FOR_SALE) and the in-review one (WAITING_FOR_REVIEW). Shared by iOS and
Mac: the subtitle rides the app, not a version. Promotional text was EMPTY on both
platforms until it was applied the same day (below). Full snapshot: `docs/store/store-live.json`.

**Subtitle, owed with the next version (user, 2026-10-05):** `Every subscription, one place` (29 of 30). The live
appInfo reads `One app for your things`; the subtitle rides the app, so it changes with the next submitted version.
The iOS description's opening line below carries the same line; the Mac description's opening is owed the same edit
when it is next rewritten.

## iOS 5.0 — money only (2026-12-19)

The description's first two lines changed on 2026-12-21 (owner). 5.0 was already in review, where a
description answers 409, so the live page keeps the 12-19 opening until the next version is submitted.

**In 5.0.14, submitted for review 2026-12-29:** the "Open source" line below and the copyright "Casberi Labs".

**Written to 5.0.1 (WAITING_FOR_REVIEW) on 2026-12-22** and read back.

Subtitle: Keep it moving, privately.
Keywords: crypto,swap,ethereum,usdc,privacy,tor,portfolio,budget,spending,wallet,self-custody

### iOS description

Your money is scattered across apps and your crypto moves in public.
Casberi Wallet links accounts, shows activity and moves money privately.
Keep it moving, privately.

Home shows what you have: your balance, every token you hold, public and private, and the accounts you linked.

Around it is what's new: your transactions, what needs you, your risks and the tokens you watch.

Buy, earn, receive, send and swap sit right under your balance.

Private by design
• Your account is made on your phone, with keys and recovery you control.
• Keep a private balance beside your public one.
• Wallet reads can go through Tor.
• No analytics and no ads. The app lists every service it reaches.
• Open source. Read the code at casberi.app/source.

Your money accounts in one place
• Link exchanges, cards and banks and see what they hold beside your balance.
• See what came in and where your money went, month by month.

### Promotional text (168, written to live 5.0.13 on 2026-12-29 and read back; owner's words)

New features: compare what private accounts hide, cost and earn. Swap, earn and send privately with Tacit. New design: dark tone, contacts, statements and transactions.

### iOS What's New (5.0.17, build 1283)

Simpler pages
• Receive is two cards, Private and Public. Pick a token and a network, and the card copies or shares the right address.
• Send's To is three cards: your own private account, an address, or a link. Payment apps stand under them.
• Make private opens one table: what you have in each place, what it costs, what it earns and how soon it's ready.
• Earn is two cards, Private and Public, with what you have in each. Tap one for everything that earns there.
• Hide balances covers your figures on Earn too.

Activity
• Subscriptions is gone. A charge that repeats is in Activity, under Places, and you still hear when its price goes up.
• Rocket Money's page lists the bills coming up, each with the day it is due.

Move money
• A send into Privacy Pools asks for Face ID when you hold, then gets on with it while you use the app.
• A Privacy Pools send gets ready sooner when the network is slow.
• A send from Base waits for its fee, so you always see the cost before you hold.
• Trying to send more than you can now says why.
• ETH going into Privacy Pools is no longer held to USDC's minimum.
• A move into Aztec can be approved by your co-signer when this iPhone can't approve it.
• On Receive, each of Tacit's addresses says who can pay it.

### iOS What's New (5.0.16, build 1280)

Home
• Earn is one table of every place that pays.
• A finished deposit goes into Earn, and you see your balance there go up.
• Activity shows everything that happened, month by month.
• Linked is a row on Home, with what your accounts hold.
• Needs you is one page for everything waiting on you.
• Round-ups is one row on Home that opens in place.
• Places, Subscriptions and Fees open inside the month.
• The Watchlist row names the token that moved most, and a token you watch opens the same sheet as one you hold.
• On All, a token's day change reads on the right, before its dollars.
• Contacts is one list, and New contact is its first row.
• A contact's page and a token's page open with what you can do: Send, Copy, Swap and the rest in one row of buttons.
• After you add someone, tap their name and their page opens.
• Link an account, Follow a wallet, Watch a token and Track a subscription open the same way from every page.

Move money
• Send lists your private places in one table, Make private: what you have there, how soon it's ready, what it costs and what it earns.
• Make private opens Send with your token filled in and that table to choose from.
• Receive is one page: every place you can be paid, under Private and Public.
• Pick a token and a network, with the same pickers as Send, and the cards that take it stay lit.
• Once you pick both, each card says how soon the money is ready and the least it takes.
• Receive opens on the token and network you picked last time.
• Every card on Receive has Copy, and an open card has Share, which sends the token and network with your address.
• Picking Ethereum no longer lights up Railgun, which an ordinary wallet can't pay.
• An open card reads the same for every place: who can pay it, what it takes, where and how soon.
• Receive has a back button, and a swipe right turns your cards back.
• Receive opens and closes in one smooth move.
• Send warns you when a Privacy Pools send could be tied to your earlier sends.
• Status and error messages say what happened and what to do next, in plain words.

Tacit
• Make private moves the TAC you hold into Starfish.
• Nothing new goes into Tacit's first pool, as on Tacit's own app. What you have there can still be sent, taken out or moved to Starfish.
• On Receive, Tacit's Copy is the address that takes the token you picked.

Design
• Every button is a dark key, so your balance is the brightest thing on the page.
• A receipt's buttons stand in one even line.
• A receipt opened from a contact has its buttons: Follow, Send and Share.
• Your apps' pages, Settings and Round-ups share the same edges and spacing.
• Each private move in your month reads as every other row: name, what happened, amount.
• App names under their icons no longer run into each other at larger text.
• In Search, Contacts comes last.

### iOS What's New (5.0.15, build 1268)

Home
• Your month is a calendar page: what you spent, what came in and every transaction, day by day. Tap an earlier month and the page turns to it.
• What you watch is a board whose numbers flip when they change.
• Your contacts are an address book.
• When a payment arrives, its card moves and the figures roll to the new amount.
• Tap a row to open it where it is. Tap it again to close it.

Move money
• Open any card on Home, then tap a button to start with that token.
• Tap Receive and your cards turn over to show where you are paid.
• Hold to send. Your receipt lifts while the money moves and is stamped when it arrives.
• A move running in the background shows in one bar at the bottom, then joins your month.
• Withdraw what you rounded up, or make it private.
• Track a charge as a subscription and its price is already filled in.
• Earn is one table: every pool, what it pays, what you have in it and what it has made.
• The address Privacy Pools gives you also takes DAI, USDT, WBTC and WETH on Ethereum, and moves them into Railgun.

Private accounts
• When money arrives, tap Make private and choose how much goes to each private account.
• Compare private accounts side by side: what each one hides, how soon it is ready, what it costs and what it earns.
• Private and Public are kept apart when you send, swap and earn, so you always see which is which.
• Private sends warn you about a lookalike address and a first send.

Tacit
• Take money out of Starfish as another token, or send it to any Ethereum address.
• Swap inside Starfish with one hold.
• Claim the TAC a farm earned and stay in the farm.

Security
• Approve with your co-signer on one page that shows what you are signing.
• A swap gives you at least the amount you approved with Face ID, or nothing is signed.
• A claim link opened twice pays once.

Design
• Your cards are dark, and each one is known by its logo. The light theme is close to white.
• Your cards stay in one place on every page, and your balance stays at the top as you scroll.
• The Wallet, Transactions and Watchlist widgets have a new look.
• Charts have depth. The months are keys you press, a price line stands on a solid base, and the coins in Round-ups have an edge.
• Swipe right to go back from any page.

Fixed
• Casberi opens on iPad again. It could open to a black screen.
• Private sends that need a little ETH for the fee go through. They could be refused every time.
• You can send more than about 1 ETH at once. Larger sends could be refused.
• Tacit farms show the day they stopped paying, and you can only deposit into one that still pays.

Changed
• Casberi no longer takes new notes and is no longer in the share menu. You can still read the notes you have.

### iOS What's New (5.0)

A more refined, focused design.

## iOS 4.0.4 — "a wallet with a feed", APPLIED 2026-12-16 (user's words, the medium and short narratives)

Description written to 4.0.4 (WAITING_FOR_REVIEW, which does take a description) and read
back; it opens on the medium narrative. The same pass dropped the map, the Activity page
and "Also on Mac". The promotional text below is on live 4.0.3 only and 4.0.4's is EMPTY
on purpose: the store draws it straight above the description, so the two would open on
the same line. Don't `apply` promotionalText to a version whose description is this one.

### Promotional text (110, 4.0.3 only)

Your life is scattered across apps and wallets.
Casberi is a wallet with a feed, to keep it moving, privately.

### iOS description (957)

Your life is scattered across apps and wallets.
Apps have what you need to know. Wallets have what you need to use.
Casberi is a wallet with a feed.
The feed brings you what you need to get things done.
The wallet gives you the right account for every move.
Keep it Moving, Privately.

Home shows what you have: your balance, every token you hold, public and private, and your transactions.

Below that is what's new: what needs you, and the newest thing from each app you've connected.

Move is what you want to do: send, swap, buy and receive, written as one sentence.

Private by design
• Your account is made on your phone, with keys and recovery you control.
• Keep a private balance beside your public one.
• Wallet reads can go through Tor.
• No analytics and no ads. The app lists every service it reaches.

Your apps in one place
• Connect the apps you use and see the newest from each, grouped by kind.
• Track what you pay for and when it renews.

## iOS 4.0 — promotional text APPLIED 2026-12-11 (user's words, the 12-08 short description)

Written to live iOS 4.0 (READY_FOR_SALE) and read back. It is the first
`### Promotional text` in this file, so `drafts()` takes it from here.
The map and "Also on Mac" lines it owed went with 4.0.4 (above).

### Promotional text (139)

Keep it Moving, Privately.
Your life is scattered across a hundred apps and wallets.
Casberi is a wallet that keeps you posted and private.

## iOS 3.0.23 — private accounts with Aztec, privacy scanning with Nymis (build 943; user, 2026-11-05)

**What's New** (user: "just say private accounts with aztec and privacy scanning w/ nymis"):

Features
• Private accounts with Aztec
• Privacy scanning with Nymis

**Promotional text (150 max)**: New: a private account on Aztec for private apps and payments, beside your public account and private balance. Plus privacy scanning with Nymis.

**Description**: 3.0.19's, with "Send and receive privately." replaced by the three parts (prd §1700g):

> Three ways to hold it.
> A public account (Safe) on Base, Ethereum and Robinhood. A private balance (Privacy Pools) on Ethereum, to send, receive, save and earn privately. And a private account (Aztec) on Aztec, for private apps and payments, every transaction proved on your iPhone.

and "Catch threats before they cost you." gains: "Scan any account's privacy with Nymis."

## iOS 3.0.19 — the wallet story, APPLIED 2026-10-30 (build 904, WAITING_FOR_REVIEW; user: "love it")

Rewritten to match the website reel and the ten-shot iPhone set (`~/Documents/casberi-deck/cards/appstore9.py`, `~/Downloads/App Store 10 iPhone`): the inbox, then the wallet, all together or one at a time. Markets is gone (§1529), gift cards are Spend (§1599), Buy is a card on Stripe's page (§1599, §1608), swaps are no longer credited to Relay (§1542, §1555), private money is 0xBow on Ethereum (§1563), round-ups save with your sends in dollars (§1578), the co-signer is a switch for every send and swap (§1570). The opening carried "soon, a rewards card for your subscriptions" (user, 2026-10-30) until 2026-11-05, when it was dropped here and on the website: the card is not funded, and a description promising a feature the app lacks is what App Review flags (guideline 2.3). Apply with the screenshots when the next build ships from the session that made them; the iPad set and the Mac description are not redone (user: "we can ignore ipad for now").

**Subtitle (29):** `Inbox & wallet, every account` (user, 2026-11-05; "Inbox and wallet for all your accounts" is 38, past Apple's 30) — rides the app, so it changes with the next submitted version. **OWED:** the app record was locked IN_REVIEW by Mac 3.0.23 when iOS 3.0.23 was resubmitted with build 945; apply it with `asc-copy.py apply --platform IOS --field subtitle --yes` once a new version opens.

**State, 2026-10-30:** applied and read back on iOS 3.0.19 by the shipping session: description (2,405), keywords (98) and promotional text (150) from b3bddde1; the promotional text also went onto live 3.0.18 (and, through `drafts()`, is the Mac's draft too). Both iPhone sets hold the ten shots (6.9" `~/Downloads/App Store 10 iPhone`, 6.3" `… 6.3`); the iPad keeps its six, Markets shot included. **The subtitle is OWED:** the app record was locked IN_REVIEW while Mac 3.0.18 was in review; apply `An inbox and a wallet` once that review finishes (`asc-copy.py apply --platform IOS --field subtitle …`).

- keywords: `crypto,swap,ethereum,usdc,privacy,tor,portfolio,budget,spending,subscriptions,feed,reader,ai,agent`

### Promotional text (150)

New: buy crypto with a card, swap anything, and round up your spare change into a private balance that earns, beside every app and account you follow.

### iOS description — the wallet story

Your life and money are scattered across apps. Casberi gives you an inbox and a wallet for all your accounts. Keep up with your feeds and finances on your iPhone, iPad and Mac, privately and with no server.

An inbox for all your apps.
More than 100 apps, sorted into the categories you live in: social, work, reading, media, mail, calendar and more. See them all together in one feed, or one app at a time. Apple's apps connect with one tap; other services with a read-only key.

A wallet for all your accounts.
Your wallets, exchanges, cards and cash add up to one number. See it all together, or one account at a time. Follow any wallet address without a key; following only reads.

Your own account.
Create it in a tap and sign with Face ID. Send, receive and swap on Ethereum, Base and Robinhood. Only you hold the key.

Buy with a card. Swap anything.
Buy USDC or ETH with a card, on Stripe's page. Swap any token in one sentence, even to another network. Every move is checked on the network before you sign, and Casberi adds no fee.

Send and receive privately.
Move money into your private balance with 0xBow Privacy Pools on Ethereum. Send privately, receive at a fresh address, and take a deposit back anytime while it waits for approval.

A private balance that earns.
Your private balance earns interest in Aave, and counts once in your total.

Round up your spare change.
Turn on Round-ups and the spare change from what you send is saved privately in dollars, in your private balance, where it earns.

See what you spend, and where.
Spending by place, every subscription and what it costs, and the fees you paid. Spend USDC on gift cards, powered by Bitrefill.

Catch threats before they cost you.
Casberi flags address poisoning, fake tokens and fake transfers, and shows every app that can spend from you.

Safe by design.
Your keys stay on your iPhone. Add a recovery key in iCloud Keychain and a co-signer for every send and swap. Every wallet request goes through Tor.

Your agents.
Bring a key for the agent you use, or connect your own model running on your own computer.

Try it first.
Casberi opens with a demo you can browse, wallet included. Clear it when you're ready and connect your own.

Yours.
No server, no sign-up, no ads, no tracking. Sync through your own iCloud. Export everything to one file, or delete it all for good.

## iOS 3.0.8 — the wallet release, APPLIED 2026-10-23 (organisation account approved; prd §1439 item 4, §1440, §1473)

The first version with an account of its own: send, receive, swap (Relay) and buy gift cards (Bitrefill). "Casberi can read, never spend" is gone from the page; following another wallet stays read-only, and the description says so. The opening line drops "soon, a rewards account for your subscriptions" (§1445 Stage 1 declined) for "a wallet of your own"; "no account" became "no sign-up", since the person now has an account. What's New leads with Wallet and credits Relay and Bitrefill (user, 2026-10-23). Review notes rewritten for 3.1.5(i): self-custodial, offered by an organisation, the demo's account as the no-funds path.

**State, 2026-10-23:** iOS 3.0.8 submitted by the user with build 855 (WAITING_FOR_REVIEW), carrying everything below; the two wallet screenshots (7-swap, 8-buy, `~/Documents/casberi-deck/cards/appstore8.py`) did not make it — Swap was framed, Buy never drew on an overloaded simulator — so the live six stand. The Mac 3.0.8 record carries the same copy with Touch ID for Face ID, "on your Mac, iPhone and iPad" and "More than 90 apps", and its own review notes (the MCP/network.server and "no transfers" lines removed); its build is 856.

**3.0.8 → 3.0.9, 2026-10-23 evening:** iOS 3.0.8 was approved and released by hand (READY_FOR_SALE). iOS 3.0.9 (build 857, AFTER_APPROVAL) carries the same description and keywords, the promotional text re-applied (it did not carry over), review notes retitled "approved in 3.0.8" with a line for Your own model (§1478), its own What's New (own model, hide a token, rename, round-up menus, the Wallet reorganised, Move's sentence by fit), and the two wallet shots: 7-swap and 8-buy appended to the iPhone 6.9" and 6.3" sets (eight each; iPad keeps six, user: "we don't need the ipad shots"), shot on `e759e6e1` with Amazon as the merchant (the sample catalogue has no Delta) and 200px of empty black cut so "Powered by …" shows whole.

### Description (iOS 3.0.8)

Everything you do is scattered across apps, agents, wallets. Casberi is an inbox for your apps and a wallet of your own. It all comes together on your iPhone, iPad and Mac, with no sign-up, no servers and no tracking.

A wallet of your own.
Create your account in a tap and sign with Face ID. Send, receive and swap on Base, Ethereum and Robinhood Chain, and receive any token from another network, converted to the one you want. Only you hold the key: Casberi can never move your money.

Swap in one sentence.
"Swap $20 of USDC for ETH on Base." Fill in the blanks, see what you get, confirm with Face ID. Every swap is checked on the network first, so one that would fail or pay less than quoted is never signed. Swaps are powered by Relay.

Buy gift cards with crypto.
Pick a category and a merchant, and pay with USDC from your account. No card to add and no store account to make. Powered by Bitrefill.

Safe by design.
Add a recovery key so a lost phone never means lost money, add a second signer, and set a spend limit. Round up your transactions and save the change in any token.

One wallet for all your money.
Your wallets, exchanges, cards, savings and cash add up to one number. Follow any wallet address without a key or a signature; following only reads. See what you hold, what you spend and what's at risk.

Every subscription, in one place.
See the newsletters and lists filling your inbox beside the software and services you pay for. What each one costs, when it renews, and which you haven't used in a month.

Follow the stocks behind your apps.
Every app you use is made by a company. Markets shows its stock or token, with a heat map of your day and price alerts.

Wallet, Work, Day, Life, Agents, Media, Social, Reading.
More than 100 apps, sorted into the categories you live in. Apple's apps connect with one tap; other services with a read-only key, so Casberi can see but never change.

One feed per category.
Everything in a category lands in one feed, newest first: a deploy that failed, a payment that landed, a reply, a meeting coming up.

Try it first.
Casberi opens with a demo you can browse, wallet included. Clear it when you're ready and connect your own.

Yours.
No server, no sign-up, no ads. Sync through your own iCloud. Export everything to one file, or delete it all for good.

### Keywords (97) — "wallet" and "subscription" ride the subtitle, so they are not repeated

crypto,swap,ethereum,usdc,gift card,portfolio,defi,budget,spending,feed,reader,rss,ai,agent,notes

### Promotional text (154)

New: a wallet of your own. Send, swap and buy gift cards with Face ID on Base, Ethereum and Robinhood Chain, beside every app and subscription you follow.

### What's New (3.0.8)

Wallet
• Create your own wallet, signed with Face ID
• Send and receive on Base, Ethereum and Robinhood Chain
• Swap any token, powered by Relay
• Buy gift cards with USDC, powered by Bitrefill
• Receive any token from another network and convert it to USDC, ETH or any token you pick
• Add a recovery key, a second signer and a spend limit
• Round up transactions and save the change in any token

Features
• Track spending by week or month, fees included
• Search coins, tokens and stocks from one field

Design
• Show your account's keys and limits in Security
• Line every title up with its rows
• Move each event's start time to the right edge

Fixes
• Fit the reach and category maps in their cells
• Show the Subscriptions monthly total

### App Review notes (3.0.8)

GUIDELINE 3.1.5(i) — THIS VERSION ADDS A SELF-CUSTODIAL WALLET, OFFERED BY AN ORGANIZATION
Casberi's developer account was converted to an organization enrollment this week so that this version may offer a wallet.
- The user creates their own account on the device: a Safe smart account whose signing key is a passkey in the Secure Enclave, used with Face ID. Casberi holds no key, custodies no assets and has no server; it cannot move a user's funds.
- Move (the tab bar) sends, receives and swaps on Base, Ethereum and Robinhood Chain. Swap quotes and routes come from Relay (relay.link), a third-party on-chain protocol, and settle on-chain from the user's own account. Casberi adds no fee and takes no share. Every swap is simulated on the network before Face ID is asked, and one that would fail or pay less than quoted is refused.
- Buy: digital gift cards for real-world merchants from Bitrefill, paid in USDC from the user's own account. The cards are redeemed at the merchant, outside the app; nothing unlocks features or content in Casberi, so In-App Purchase does not apply (3.1.3(e), goods and services consumed outside the app).
- A spend limit, a recovery key and a second signer are optional protections the user adds in Wallet > Security.
- Following another person's wallet address stays READ-ONLY.
- No mining, no ICO, no rewards for downloading apps or completing tasks.

HOW TO REVIEW THE WALLET WITHOUT FUNDS
The app opens in a demo. The demo has a sample account: tap Move in the tab bar to see Swap, Send, Receive and Buy filled in; Wallet > Security shows its keys and spend limit. Every act in the demo answers "This works once you leave the demo." To create a real account, tap Exit demo, then Move, then Create.

ABOUT
Casberi is a personal, on-device organizer. No sign-up or login is required; the app is usable immediately. Everything is stored locally; there is no Casberi server. An optional "bring your own AI key" sends a query only to the provider the user chose, only when they tap send, directly from the device.

PERMISSIONS
Every system permission prompt follows an explicit user action; none appears at launch, and nothing is read until the user connects it.
- Calendar calls EKEventStore.requestFullAccessToEvents().
- Contacts calls CNContactStore.requestAccess(for: .contacts); contacts are search-only and never shown in the feed.
- Photos, Apple Health and Reminders work the same way, each from its own row.
- Face ID is asked only when the user creates or signs with their own account.
All of it is read on device. Nothing is uploaded, transmitted or shared.

BANKR is a third-party AI provider listed beside Anthropic, OpenAI and Google. It is answer-only: every prompt is prefixed "Answer only — never execute", no code path sends it an instruction, and a build-time test enforces that. It never moves funds or transacts on the user's behalf.

SAFE CO-SIGNING adds one signature to a multi-signature transaction created elsewhere; it holds no funds and never broadcasts. Shipped in iOS 1.0.9, approved.

BACKGROUND AUDIO (UIBackgroundModes: audio)
Voice notes keep recording when the phone locks or the user leaves the app: open a new note, tap Record, then go to the Home Screen. Saved voice notes and the Listen control on saved articles keep playing with the screen locked.

## iOS — description REWRITTEN 2026-09-13 for §697b, REVISED 2026-09-27, NOT YET APPLIED

**2026-09-27 revision (user):** the ask lives on through the keyed agents — each opens
with All and Chat (§839, §840). The 09-13 text closed on "isn't another chatbot" and
named no agent; both descriptions now carry a `YOUR OWN AGENT` block and a new
closing line. The word "room" is off the store page (user, 2026-09-27: it reads as AI);
the two shipped What's New records keep it, verbatim. No MCP claim: `MCPPairing.transportReady` is false. Apple
Intelligence is not named: its seat is dark until the managed entitlement lands (§833).

**The live iOS and Mac descriptions and the promotional text still sell the
ask** ("ASK IT", "an agent that answers from it"). prd §697b deprecated the
ask on 2026-09-11 and recorded that copy as owed before the next submission.
The text below is the replacement, rewritten in the repo on 2026-09-13 and
not pushed to App Store Connect. When it is applied, change this heading and
the Mac and promotional-text headings in the same breath.

The description this replaces is LIVE on iOS. The user applied it by hand on
2026-09-07, the day it was written. **This heading said "Pending, apply to
1.0.12" for four days after the copy had moved on**, which is the whole reason
the §643 session had to re-derive what was live rather than read it here — so
when a field is applied, change this heading in the same breath.

Still pending on iOS, refused with 409 on 2026-09-03 and already applied on Mac:

- keywords: `feed,reader,rss,notes,journal,dashboard,tracker,agent,assistant,ai,private,portfolio,wallet,crypto`
  (98 chars — the old string led with `wallet,crypto`, which is the first thing
  a reviewer scans on an app that was just rejected under Guideline 3.1.5;
  reordering costs nothing, since keyword order does not affect search ranking)

### Wallet paragraph for the release that ships Your account (prd §1439) — DRAFT, NOT YET APPLIED

"Casberi can read, never spend" stops being true when Move ships: the account sends and swaps. This replaces the "One wallet for all your money." paragraph in both descriptions at the next App Store submission; following other wallets stays read-only, and the line says so.

One wallet for all your money, and an account of your own.
Your wallets, exchanges, cards, savings and cash add up to one number. Follow any wallet address without a key or a signature; following only reads. Your own account is a Safe only you control, with no seed phrase: it sends, swaps and receives on Base and Ethereum, signed with Face ID, and recovers on a new device through iCloud Keychain.

### iOS description (1547 chars) — LIVE on 3.0.6 (in review), read back 2026-10-15; the opening is the line (user, 2026-10-15)

Everything you do is scattered across apps, agents, wallets. Casberi is an inbox for your apps and, soon, a rewards account for your subscriptions. It all comes together on your iPhone, iPad and Mac, with no account, no servers and no tracking.

Every subscription, in one place.
See the newsletters and lists filling your inbox beside the software and services you pay for. What each one costs, when it renews, and which you haven't used in a month.

One wallet for all your money.
Your wallets, exchanges, cards, savings and cash add up to one number. Follow any wallet address without a key or a signature. See what you hold, how it moved and what's at risk. Casberi can read, never spend.

Follow the stocks behind your apps.
Every app you use is made by a company. Markets shows its stock or token, with a heat map of your day and price alerts.

Wallet, Work, Day, Life, Agents, Media, Social, Reading.
More than 100 apps, sorted into the categories you live in. Apple's apps connect with one tap; other services with a read-only key, so Casberi can see but never change.

One feed per category.
Everything in a category lands in one feed, newest first: a deploy that failed, a payment that landed, a reply, a meeting coming up.

Or one app at a time.
Pick one account from a category's menu to see only that.

Try it first.
Casberi opens with a demo you can browse. Clear it when you're ready and connect your own.

Yours.
No server, no account, no ads. Sync through your own iCloud. Export everything to one file, or delete it all for good.

### iOS What's New — append these two bullets

• Developer networks — Base Vibenet, Hegotá UTXO and Frames are test networks: make an account, claim from the faucet and send test transactions. Nothing on them has a price or a market; no real cryptocurrency or value is transferred, and none of it can reach a live network.

• Bankr — answers about your onchain holdings and only answers. It never moves funds or makes transactions on your behalf.
## Mac — APPLIED 2026-09-08, on 1.0.15; description REWRITTEN 2026-09-13 for §697b, NOT YET APPLIED

The 1.0.12 record (In Review since 2026-09-07, build 535) was cancelled on
2026-09-08 by the user's call — "burn our queue position" — RENAMED to 1.0.15
(a build attaches only to the version whose string matches its own, and a
second editable Mac version cannot be created), and the description, the
promotional text and a fresh What's New below were applied the same minute.
Build 541 (the 1.0.15 tree, `955f2916`) carries it. The review notes on the
record — entitlements, the 3.1.5 response — travelled with the rename.

**Promotional text is NOT blocked.** It takes a PATCH while a version is In
Review (`store-metadata-editable-in-review`).

The Mac description is NOT the iOS one. `BridgeCatalog.Offer.unavailableOnMac`
drops Apple Wallet, Apple Health, Strava and HomeKit on Catalyst, so the Mac
copy must never list them, and the seat count is 99 against iOS's 103. Four
differences in the copy below, each deliberate: no Apple Card block, "reading"
where iOS says "workouts", no fitness in the category list, and a
menu-bar-and-keyboard line where the Apple Card sentence sits on iOS.

### Mac description (1546 chars) — iOS 3.0.6's text for the next Mac version; "More than 90 apps" because four seats are not on the Mac (`unavailableOnMac`), NOT YET APPLIED

Everything you do is scattered across apps, agents, wallets. Casberi is an inbox for your apps and, soon, a rewards account for your subscriptions. It all comes together on your Mac, iPhone and iPad, with no account, no servers and no tracking.

Every subscription, in one place.
See the newsletters and lists filling your inbox beside the software and services you pay for. What each one costs, when it renews, and which you haven't used in a month.

One wallet for all your money.
Your wallets, exchanges, cards, savings and cash add up to one number. Follow any wallet address without a key or a signature. See what you hold, how it moved and what's at risk. Casberi can read, never spend.

Follow the stocks behind your apps.
Every app you use is made by a company. Markets shows its stock or token, with a heat map of your day and price alerts.

Wallet, Work, Day, Life, Agents, Media, Social, Reading.
More than 90 apps, sorted into the categories you live in. Apple's apps connect with one tap; other services with a read-only key, so Casberi can see but never change.

One feed per category.
Everything in a category lands in one feed, newest first: a deploy that failed, a payment that landed, a reply, a meeting coming up.

Or one app at a time.
Pick one account from a category's menu to see only that.

Try it first.
Casberi opens with a demo you can browse. Clear it when you're ready and connect your own.

Yours.
No server, no account, no ads. Sync through your own iCloud. Export everything to one file, or delete it all for good.

### Mac What's New — APPLIED 2026-09-08 on 1.0.15 (1,891 chars)

> A record of what shipped, kept verbatim. Its first Features bullet says the
> demo can be "asked about" — true on 1.0.15, false since §697b. Do not reuse
> it in a later What's New.

The Mac sets type at its own size, the dock moves as one piece, and a first run opens into a live demo.

Features
• First run opens straight into a furnished demo you can read, ask about, and leave whenever you like
• With a row selected, ⌘C copies it, Space opens Quick Look, and any row drags out into another app
• Saved articles read here whole, with their paragraphs and section titles, and every room has next and previous
• Setup doors open the provider's page in a sheet, the key row offers Paste on return, and catalogue rows say what a tap costs — Allow, Sign in, Add key, Import or Connect
• Watched addresses get their own roster; everyone else lives in the address book, with one Remove per swipe
• Base Vibenet, Ethrex Hegotá and Frames are public test networks: make an account, claim from the faucet, send test transactions. Nothing on them has a price or a market; no real cryptocurrency or value is transferred, and none of it can reach a live network

Performance
• Text is set for this platform, so a window holds more without anything feeling tighter
• Faster launch and smoother scrolling: per-row costs are gone, saves are batched, and pictures decode off the main thread

Design
• The dock is one continuous surface — a folder springs out of its own chip, chips grow under the pointer, a flick parks the page
• "There is no server" leads the privacy screen; state words like Pending and Final lost their pills

Bugs
• The app no longer sticks behind grey placeholder bars after a dismissed alert or a glance away
• Images in a connected folder no longer stay blank when the files live in iCloud
• Two crashes fixed: one when leaving the app or locking the screen, one in the source chips
• Items saved under a renamed account find their room again

Bankr answers about your onchain holdings and only answers. It never moves funds or makes transactions on your behalf.

### Promotional text — both platforms (147 chars) — the line (user, 2026-10-15), APPLIED 2026-10-15 (iOS 3.0.5 live, 3.0.6 in review; Mac 3.0.3 live, 3.0.5 in review)

Everything you do is scattered across apps, agents, wallets. Casberi is an inbox for your apps and, soon, a rewards account for your subscriptions.

## Read back 2026-10-23 (`asc-copy.py read` + `diff`, both platforms 3.0.7 READY_FOR_SALE, nothing in review)

- **Live subtitle is `Subscription tracker & wallet`** (the user set it since 2026-10-05's "Every subscription, one place"; §16 above is superseded by the live page).
- iOS description LIVE matches the draft; iOS promotional text is EMPTY on 3.0.7 (the 147-char line is the draft) — the ONE field writable today. Dry run passed; the write is the user's:
  `scripts/dev-keys.sh get-file asc-p8 /tmp/asc-copy.p8 && ASC_KEY_PATH=/tmp/asc-copy.p8 scripts/asc-copy.py apply --platform IOS --field promotionalText --yes; rm -f /tmp/asc-copy.p8`
- iOS keywords (reordered draft) and the Mac description (still "reads them back to you", "Over 90 apps") need a version in an editable state: `no version accepts it — open one with appstore-release.sh first`. Both ride the next ship, which waits on the org migration.
