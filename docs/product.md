# Casberi — product

**Adopted 2026-12-05.** What Casberi is and what each surface must do, as it
ships. It is the
product's source of truth: a product decision edits this page in the same
commit as the code, and the reason goes in the commit message. Look and
components are in `docs/design-system.md`.

## What it is

**Casberi believes** in everyone's right to information, the internet and
digital privacy.

**Casberi believes in the world computer**, and Ethereum is it. Casberi
holds to Ethereum's principles: censorship-resistant, open source, private
and secure (CROPS). It is an Ethereum wallet: it holds and moves no Bitcoin.

**Your money is scattered across apps and your crypto moves in public.
Casberi Wallet links accounts, shows activity and moves money privately.** The tagline:
**Keep it moving, privately.** ("Activity", not "balances": the balance is only what is in Casberi, so balances beside linked accounts promised one total, and activity does take them in. The first screen's film still says balances, and the words round it stay in step with it until it is cut again. Ruled 2026-12-21. The 12-19 line, "Your money is
scattered across apps. Casberi is a wallet that shows you all of it and moves it
privately.", named one problem and gave two answers, so "privately" answered
nothing; "moves in public" is the problem it answers, in the answer's own verb.
"Casberi Wallet" is the name in the descriptor; the app says plain "Casberi"
elsewhere. The reel keeps its recorded words.) On your phone, with no server of
its own.

- **For:** builders who use crypto, and crypto users who build: their own
  money, wherever it is, and the money they earn. Not a team tool, not a
  trading terminal.
- **Money only (2026-12-19):** an app earns a place in the catalogue only if
  it is about money: wallets, cards, banks, exchanges, what you earn (Stripe,
  Polar, Dodo Payments, App Store Connect) and what keeps your money safe
  (Walletbeat, ETHBEAT). Contacts stays because Send reads it. Walletbeat,
  ETHBEAT are Risks' scans, not apps (2026-12-20): their
  rows are not in the Apps list (`SettingsHome.scansAndAccounts`). Tacit stays.
  App Store Connect reports sales (2026-12-20): with your vendor number it
  reads the newest published day's proceeds and paid units as one figure on
  its page, updated in place, never a row and never summed across currencies
  (`ASCSales.swift`). A Developer key cannot read sales, and the page says
  which roles can.
  Every other app left, so each Home decision is made for one
  product, not two.
- **The goal (owner, 2026-12-21):** to be for privacy what the Aave app is for
  finance.
- **The loop:** Home shows you, Move moves it. Asking a model is not the loop.
- **Three places for money:** Private and Public are what Casberi can move
  (Tacit included, since Casberi sends from it). **Linked** is what it only
  reads (exchanges, banks, cards' own balances, Privy's apps): a row of
  Home's list with its own total, never in the balance and never moved by
  Move. The balance is what is in Casberi, so the cards under it add up to
  it and every one of them can be moved. What a linked account warns of
  still reaches Needs you and notifies. A wallet you follow is neither: it is usually
  your own elsewhere, and is never counted.
- **Platforms:** iPhone and iPad. The Mac is not shipped.

## Principles

Adopted 2026-12-09, replacing Private by default, Honest, Yours not ours and
Simple surfaces. Yours leads: privacy held by someone else is a promise, so
where the two conflict, Yours wins. A principle names no protocol or tool;
those are features under it. The bar for Crafted is the best-designed apps
in the world, not other wallets.

1. **Yours.** On device, self-custody, more than one key, safe backups. No
   servers, no tracking, verified on your phone, fallbacks. Open source,
   exportable, portable. Accessible.
   - Accessible: VoiceOver, Switch Control, large text and Reduce Motion
     reach every verb; a held act becomes two taps where holding is hard.
   - Casberi signs only what you approve with Face ID, and reads only your
     own accounts. A cookie door never writes.
   - Keys stay on the device or in your iCloud Keychain. No analytics.
   - Not yet portable: Privacy Pools' keys are "In Casberi only".
2. **Private.** Private by default, private reads, proofs on your phone.
   Several privacy systems, not one.
   - Every read that names a wallet goes through Tor, except a host that
     refuses every Tor exit, which Who sees what lists first.
3. **Posted.** Onchain and offchain, your money and your apps on one Home.
   What's new, what needs you. Risks, dependencies.
   - Every host the app reaches is declared. No fake status, no figure that
     claims more than its data. A reading that is old says so.
4. **Crafted.** Calm is minimal and smooth. Polished is fast, exact and
   consistent. Alive is responsive and never in the way.
   - One root (Home), one action button (Move), a thing always opens as a
     sheet, an app is a page. No dead controls.

## Never ships broken

Adopted 2026-12-11. The principles above, as rules a build can fail. If a
change breaks one, it does not ship. Ranked as the principles are, Yours
first. Each names the check that holds it; a rule with no check says so,
and a new rule lands with its check in the same commit.

**Yours**
1. You sign only what you can read: plain words for every call, the digest
   the keys sign under Details, and "Unknown" for a call no reader names.
   `clearsign-selftest.sh`, `safetx-selftest.sh`, `safe-signer-selftest.sh`.
2. Keys stay on the phone or in iCloud Keychain, and no secret is in the
   tree. `keychain-audit.py`, `secret-scan-selftest.py`.
3. Nothing you kept is deleted because a server stopped mentioning it.
   `delete-guard-audit.py`.
4. Every verb reaches VoiceOver, large text and Reduce Motion.
   `accessibility-audit.py`, `design-ramp-audit.py`, `design-motion-audit.py`.

**Private**
5. Every read that names a wallet goes through Tor, or is a written
   exception listed first in Who sees what. `address-route-audit.py`,
   `tor-route-selftest.sh`.
6. No analytics or telemetry, and no money shows in the app switcher or
   while balances are hidden. `privacy-cover-audit.py`,
   `hide-balances-audit.py`; telemetry only for WalletConnect's two senders
   (`wallet-honesty-audit.py`), no check for an analytics SDK yet.
7. No log or receipt carries a secret. `redaction-coverage-audit.py`.

**Posted**
8. Every host the app reaches is declared, and what it reached is shown.
   `network-reach-audit.sh`, `receipts-coverage-audit.py`.
9. No figure claims more than its data: totals count each dollar once, an
   old reading says its age, a refused read is never an empty answer.
   `wallet-total-audit.py`, `wallet-honesty-audit.py`, `safe-gate-selftest.sh`.
10. A status word takes its ink, and a row that names a place opens it.
    `status-ink-audit.py`, `empty-door-audit.py`.

**Crafted**
11. No dead controls, and every screen has a way back.
    `dead-closure-audit.py`, `way-back-audit.py`.
12. One component per thing: nothing hand-drawn that `Design/` already draws.
    `ds-template-audit.py`, `row-anatomy-audit.py`, `wallet-row-audit.py`,
    `plate-audit.py`.
13. Fast: no fetch in a body, bounded rows, nothing unbounded on main.
    `fetch-bound-audit.py`, `row-cost-audit.py`, `query-read-audit.py`.
14. No crash class already paid for comes back.
    `swiftdata-liveness-audit.py`, `defaults-lock-audit.py`,
    `background-launch-audit.py`.

## Surfaces (iPhone)

### Home
One scroll and the only root.
- **The order:** your money, a move under way, the "Make private" ask, Needs you,
  then your list. All of it is one scroll, and Home floats no button: a + used to
  hold the list, and what is one tap away is looked at less than what is there.
- **Your money leads, with no plate round it:** All, Private and Public as three
  keys, the balance in whole dollars, then what you hold as cards. A pick changes
  the balance and the cards where they stand. When the balance is not live, "as
  of 2h ago" stands on its own line over it, never under it: the balance and the
  places stand where Move's do.
  No address or copy: Receive has them.
- **The balance** counts what you have in Casberi, once: your public and your
  private money, never a linked account or a wallet you follow. It
  follows the side you pick. Drag the line and it says what you had that day; a
  tap hides it. "as of 15m ago" shows once the reading is over ten minutes old.
  After your own send or swap lands it is read again at 30 and 150 seconds.
- **What you hold is on Home; there is no Holdings page.**
  - All: your biggest tokens, a card each, then "8 more",
    one card, shut or open, that opens into rows. Every card is the same dark
    (light grey on the light theme) and its logo is its colour. Linked is not among them: it is a row of
    Home's list. The rows add up to the balance. A private token with no price
    is left out of it and named ("Not counted: TAC in Railgun"); the rest of
    its place still counts.
  - Private and Public: their places (Tacit, Privacy Pools, Railgun, Aztec;
    Base, Robinhood, Ethereum). A place opens where it stands, its tokens under
    it; opening another closes the first. Private ends in "Add your Tacit
    account" until you have added yours.
  - One rule: a group opens in place, a token opens its sheet. "8 more" opens
    every token of $10 or more, then the ones under $10, Positions and NFTs,
    and shuts it again. The card is always shut when you come back.
  - A token that moved 5% or more today says so on its row; a warning inside a
    shut card shows its amber word on "8 more". No percentages, small charts or
    sorting.
- **Private before Public,** in every list: Home, Receive, Move, Settings, the
  widget. The first run alone says Public first, since that is where you are paid.
- **Needs you:** what waits on you (a Safe signature, a stuck transfer, a price
  rise, a loan near its line, a broken app), said as a bubble, with a button
  under it ("Open Wise") and "Not now". Your account's asks lead (not set up,
  not backed up), then the Wallet's, then your apps', newest first. One stands
  on Home, and only one: the rest wait on the Needs you page, which Home's row
  counts. A line beside the bubble counting them ("3 more need you") was a
  second number that never matched the row's, so it is gone. A card's offer is not an
  ask: it stays on its card. A price rise is said once, as its two prices.
- **Not now** puts away the bubble, and every ask standing with it, so the
  next bubble is a new ask and never the one that stood behind. Nothing
  leaves the Needs you page or its count by it (`HomeAskLater`). Your account's
  own come back after a week, or once money arrives, because until then losing
  the phone loses the money; Settings keeps saying "Not backed up". Any other
  stays away until it has something new to say.
- **Make private** is asked once, the same way, when public money arrives,
  and opens Send on Make private's table with that token in From, on the
  network it arrived on (below). It
  stays until you put it off, swipe it away, or that token goes private or is
  spent, across launches (2026-12-23: it was lost at the next launch, and by a
  tap that only looked).
- **The list** stands under the keys as three things, each drawn as what it
  is: what your money did this month (Activity, Rounded up, Earned) is a leaf
  of a calendar, the month's name its title; what you keep an eye on (Needs you, Watchlist, Following, Linked: what wants you now, what moves daily, what you mostly check on) is a
  board its figures are posted on, a digit to a flap; and what you keep is
  your contacts' book beside a plate of rows (Settings and Add something,
  which becomes Link an account and Follow a wallet once those are all
  there is left to add: each adds to a list Home keeps, and those lists
  only show what you have, with no add of their own. Watch a token is the
  exception: once you watch one it stands at the foot of the open
  Watchlist, since three adds made the plate, and the book beside it, a row
  too tall; with nothing watched it is a third row here, the only way in). As three plain plates they read as any app's lists. The board is
  titled "Watching", as the leaf is titled "January": without a name its rows
  read as what was left over from the month. What needs you is a
  bubble over the list with a button on it, so a Home with no button in a
  bubble needs nothing.
- **Tacit's portfolio:** a bubble in Tacit's own face, under what needs you
  and over the month, with a chevron and no button, for anyone whose Tacit
  account is their own here (one you only follow has none). It says what is
  new since you last opened it: what you earned, or a farm that stops paying
  and the day. With nothing new it says "Tacit portfolio", so it never depends
  on earning. Its page says what you have in Starfish, the Tide Pool and the
  farms, your private TAC and your other private tokens, and what they earned
  this month, all under the figure Home gives Tacit; your account's public TAC
  stands last with Make private, outside that figure. It is a page to read: no
  keys of Home's, only the one act each part has (Claim, Move, Make private,
  Choose), and each leaves through the page that already does it and comes back
  here. An empty part says what it is for and offers Choose, so the page is
  also how someone starts. Tacit alone has one because it alone is several
  places for one account's money, where every other network is one card. Points
  are left out: reading them means giving Tacit's server your co-signer's
  address.
  Notes stands with what you keep only while you still have notes written
  before Casberi stopped taking them.
  The month goes by its name and says what happened in it and what you spent, "December", then "Activity" with what you spent as a bare figure, as every row there has: Spent alone hid what came in, was swapped or moved.
  A row opens where it
  stands, one at a time, and holds what its page held, so you never leave your
  money to read about it; tapped again it shuts.
  The month, a followed wallet, a linked account and Needs you keep their pages: they are
  looked through, not read. Back from one lands on the row you left.
  Nothing here needs a model; every answer is worked out on the phone.
  They were bubbles on Home for a day: eleven things in one voice were hard to
  scan, so they are rows. Rounded up stands while Round-ups are on, Earned once
  your money has made a cent this month, Following while
  you follow a wallet, Watchlist while you watch a token, Linked while
  something is linked. None stands empty to nudge. What you
  add is said right under the keys, over the month, since under the list
  it was the last thing on the page; an app you unlink since is not said
  to be linked. Coming back to the app shuts what you
  had open.
- Empty, Home draws the start: set up your wallet. Once the account has been
  made at first open and its walk is not yet taken, the start says "Your
  account is ready" and offers Add money, as the first page did: it never
  offers to create an account that exists.

### Add (its thread, opened from the last row of Home's list)
What you keep has a row of its own there (Contacts, Settings), and "Add
something" offers what has none yet. Each leaves that list once you have the
first; Linked accounts and Followed wallets always stand, since this is the one
place on Home that adds another.
It opens as a list on glass over Home, dimmed (owner, 2026-12-22), and once you
pick it is a chat to the last (owner, 2026-12-21: "we want to feel like user can
do it all there not navigate to some far corner of the app"). There is no field
on the list (owner, 2026-12-23: it read as a search that "doesn't do anything").
Your pick is a bubble on your side, the page goes black, and the next question
comes under it. What you type goes in a field beside the ✕, which stands on the
left, where every page's way out is. A tap on an answer goes back to its
question; Back, beside the ✕ on every step, goes back one (2026-12-23: the
swipe right does the same, and nothing on the screen said so). A toast is glass
(owner, 2026-12-21: "Make it glass") that comes up from the foot: one word, its
detail small under it.
- **What it lists, in this order:** Contacts, Followed wallets, Linked accounts,
  Watchlist, Round-ups, Co-signer, Tacit, each only until it stands in Home's list, each with what it is in
  grey. One that cannot be answered yet is not offered: Round-ups waits until
  you have an account, Co-signer stands while you have none, and Tacit takes its
  place until yours is added.
- **Round-ups** opens on what stands ("Round-ups is on, to the next $1") and
  asks the step straight away. There is no savings goal: it counted only two
  private places, moved with prices, and a wallet for moving money is not
  where you save. Rounded up says what round-ups moved.
- **Each is the app's own page, in the chat** (owner, 2026-12-21: "we have
  contacts today … that should be embedded here"), never questions made up for
  it: Contacts whole, with New contact its own tray; Follow; the Linked list;
  Watch; Round-ups.
- **Contacts opens from Home's book.** It is not a row of Link an account:
  it is not an account, and that row was a second way in. A door that names
  one person still opens that person.
- **Contacts** is everyone A–Z in one bubble, on one line each, the address's
  tail at the end, and Search at the foot beside the way out. New contact is
  the list's first row, in the ink of something new. A row of recent faces
  and a large key stood over the list: the faces named people already in it,
  and the page had six shapes where Settings has three. A contact's page
  leads with what you do with them as one bar of keys, the likeliest first,
  Send is one key and one word: to their zk.money tag where they have one,
  else to their address. It was Pay beside Send, two words for one act.
  and Remove from Contacts is its last line. A door that names one person (the bubble that says they are in your contacts) opens that person's page over the whole list; it landed on the list cut to their one row, to be tapped again. No letter heads, and no wallet badge on every row. No email is shown or searched: no app here reads mail. Home's number is the page's own, everyone it lists. Wallets nobody has
  named stay a group of their own, each with Name.
- **Follow a wallet is one page in two frames** (2026-12-21): Add and
  Home's Follow a wallet. Who you deal with most, then your other names, one line
  each with Contacts' own faces; a typed name finds your own people before it
  is looked up. The whole row follows. In Add that is your answer and the
  chat ends on it, a bubble that opens the wallet's page; from Following it stays open and each + turns to a tick.
  One you follow already opens its page, where Unfollow is.
  Under them, the Safes you sign for and Sign for another Safe.
  Connect a wallet stands under the names.
- **A Tron address is refused by name** (2026-12-22): Casberi reads no Tron,
  so Follow a wallet and Send say so instead of keeping an account that stays
  empty.
- **It ends on the thing itself,** with its own face: "Watching
  SOL". Never "Done". Under it, Add another. What has a page opens it from
  that bubble, which wears Home's >: the wallet, the app, the token,
  the contact (2026-12-21).
- **Link an account** is Linked's own list (`LinkList`), less Contacts, and
  the only list of the apps you can link: every door that asks for them opens it. Only
  an app's own key or sign-in page rises over the thread, and it comes back to
  "Coinbase is linked", which opens its page. An app read from a wallet asks which wallet.
- **SimpleFIN is set up in the chat** (2026-12-21): what it is and its price,
  its site inside Casberi, then the Setup Token pasted in the field, never
  said back. It is how a bank with no row of its own is linked, so the list
  opens on "Don't see yours? Add SimpleFIN", and so does a search that finds
  nothing.
- **Backup stays in Settings.**
- **Settings is a row at the foot of Home's list,** and opens in the chat as
  the others do: one thing, not a page of its own.
- **Money is not in Add something:** it comes in through Buy and Receive.

### Move
Five keys on Home, under the cards: **Buy, Earn, Receive, Send, Swap**. They
stood on a screen of their own behind a pink $ button until 2026-12-27; a wallet
is for moving money, so the menu was a tap in the way. The button is gone, from
every page: moving starts on Home, or from the thing itself (a token, a
contact). **The keys are on Home only.** No Move page has them, Receive
included, and none has All, Private and Public: they moved what the page asks
and made each page work differently. **Receive** turns the cards you are looking
at into the two ways you can be paid: **Private and Public**. That is the one
thing someone being paid has to decide. Which place, which network, how soon and
who can pay it took an expert to answer, and with a card for each place the page
asked all of it at once. It is the same page whichever view it was pressed in,
in exactly the room the cards took, and the view you came from is the one you go
back to.
**Token and Network stand where the balance does,** in the bubbles Send asks
From and To with and on the same points. Both are optional: they read "Any
token" and "Any network", because someone who knows what they want should not be
walked through questions, and someone told "USDC on Base" should be able to say
so. Each opens a list, a mark and a name to a row, with the tokens you hold
first and a field at the end for one it does not name, since Railgun and your
public account take any. The rows carry no logos of the places that take them:
dozens on a page were a table to work out.
**Railgun, Tacit and Aztec are in the Network list as
themselves,** because an address only their own accounts can pay is money lost
to an ordinary wallet on Ethereum, so picking Ethereum never gives one.
**The Private card wears its places' logos** and gives the address that fits
(`ReceiveAsk`): one address must take the token and be good on the network,
never one for each. **Its key is the next thing to do.** Copy stands only where
a tap copies. Where several private addresses would do it is Choose, which
lists those, since a place is never picked for you; where Tacit makes one
first it is Get, which your co-signer signs and which ends in the copied
address; where a payment is stuck it is Pay or Finish. Share stands beside Copy
from the start, both as symbols. **Tapped, the card lists every private
address,** the ones only a place's own accounts can pay too, each with its own
Share and Copy: that is how someone who already knows the places works. **Tacit's
row and Railgun's open two each,** because each is paid in two ways (owner:
"can't you send tac that is on eth to your tacit", "how does a person first put
money in railgun"), named by who can pay. Any wallet: Tacit makes an address on
Ethereum for ETH, DAI, wstETH or TAC, and its Get asks which first; Railgun's is
the one-time address, for DAI, USDT, WBTC or WETH on Ethereum, which Casberi
moves in. Tacit wallets: your Tacit ID. Railgun wallets: your 0zk address. Given
only the last of each, a row read as if nobody new could pay it. Privacy Pools
gives the same one-time address for ETH and dollars, and says nothing of
Railgun's tokens, which never go into it. More than four rows left no room for a
thumb between two addresses. Where an ordinary wallet cannot pay an address, the
lines say which wallets can, then what they can send ("Only from Railgun
wallets", "Any token on Ethereum"). Where
nothing private fits, the card steps back and says what would ("Only on
Ethereum"), and a tap asks that. Public is one address; asked Aztec, Railgun or
Tacit, it steps back.
**A card at rest is only its name.** Under every name stood how soon, what it
takes and who can pay it, read before anyone had said what they are paid in.
Words come when they matter: once an address is copied, two lines say where to
send and the least, then what it must bring ("On Ethereum or Base, at least
$11", "On Base, add a little ETH"), written from the same facts as the address,
so it is never given for something its lines deny. Less than the least is never
moved in, and a dollar with no ETH beside it cannot move, so those two are
always said. Copied stays until something else is done, so it is still there
when you are back from pasting it. What a place earns, costs or shows on the
way out is not said: those are about money once it is in, which Make private
compares. A wait nobody has timed is not said either.
**Share is a message, not an address:** the card opens on what whoever pays
will read ("Send 50 USDC on Ethereum or Base."), the address on a line of its
own, with an amount to add if you want one. Under the least, the least says so
in Share's place. A Tacit ID asked for TAC is shared as Tacit's own pay link
(`tacit.finance/to/<tacit1…>/<TAC>`), and names your .wei name if one points at
it. **Money that lands while you wait drops into its card,** and the card says
what arrived and when it is private ("50 USDC arrived", "Usually private in a
few hours", then "50 USDC is private"): Public, Privacy Pools, Tacit and Aztec,
each as it notices it (Aztec is read every half minute once its address was
given out). Railgun notices no payment made inside it, so only money on its way in from another wallet is said there. Money that
needs something says that instead, with the one key for it: too little or no
ETH is given the same address again, never a new one, since the rest has to
reach the money already there.
**Receive opens on the token and network last picked,** because most people are
paid the same way again and again, and the next payment is then one tap on
Copy. No place is picked by it, and a pick no address here answers any more is
dropped. Nothing is ranked. The back disc or a swipe right shuts what is open,
then turns the cards back. A few doors off Home open Receive
as a page, the same cards in the same place. With no account yet it is the
Private card alone, which gives Privacy Pools' address.
Private and Public are two groups on Send, Swap and Earn as well,
and private cards fill the same space on every page. **Open a card** and the
keys take its colour and start there: a token on All, a private place, a
network of Safe's. Earn still asks where, since a place is never picked for
you: with a token open it is Earn's own table with that token in From, each
row saying what it earns there and the rest dimmed. **Press and
hold** is a menu of the same verbs on every row, in every view. The cards never show Copy at rest,
because what you have is what you came for. Receive is about being paid and
nothing else stands on it. Sweep, Make private and Bridge live inside those
pages.
- Each verb is a page: its sides (From, To, Token), an amount typed on a pad,
  then a receipt that says both sides large. Hold to send; Face ID is asked at
  the hold. From always leads To. Send and Swap open on From before anything
  is read, so Home and Send hold the same cards in the same place: one
  wallet, whichever page you are on. A token open on Home is in From already,
  on the reading Home drew it from, dated until the network answers. So no page of Move has a big name over it:
  the key you pressed named it and the hold says it, and the receipt carries it
  small. A side with one answer (Tacit's TAC) is not
  drawn as a choice. From is a pick, never a search: what you hold, Private's
  places first, then Public's networks (Send, Swap and Buy's Pay with alike);
  To is the one search (2026-12-07).
- **Make private is Send with its To open, never a verb.**
  People who want "my USDC, private" do not think of Send, and could not
  tell the places apart. So the places are one table (You have, Cost, Earns,
  Ready), named Make private, one tap into Send's To: its first card, Yours,
  private. The table stood on To itself, over the contacts and the apps, and
  a list that long answered nobody quickly. All
  four columns stand before a token is in From, since two alone read as a
  table cut off: Cost is then each place's share with a plus for the
  network's fee, and a rate that differs by token says "Varies":
  whoever taps Send can compare them without knowing another page exists.
  Nothing standing on a screen is called Make private: a pink line under
  Home's keys and a row in a token's long press both opened Send under a
  second name, so they are gone. The one door left is said at the moment
  it matters, a reply under Home's balance when public money arrives; it
  opens that same Send, the token in From and To open
  on the table, so the first time shows that making money private is a
  send. A page of its own hid that. A door that names no token opens
  Send's From. What a token needs first is said under To, with its way on
  as a reply: one on another network moves to Ethereum, one no place takes
  is swapped for one that can. Only how much goes where still has a page,
  since it asks something Send does not. Every receipt those doors end in
  is titled "Make private".
  **The table is a small matrix, like offers:** the places as Home's cards
  under four words: You have, Cost, Earns, Ready. What is yours leads, then
  what it takes and gives, then how long. It asks nothing more. Five
  choices that changed a line on each card were a lot to read, and made you
  ask five times to compare once. Each cell is a word or a number:
  You have is your balance in the place, which is what says the place is
  yours and the money stays yours; Cost is everything the move takes, the
  place's own fee on what you hold and the network's, since a place whose own
  fee is nothing is not free and on a small amount the network's is most of
  it; Ready is as short as a clock ("15m", "1h", and "1h+" where a place
  gives no far end). The cards carry marks and no names, so the
  figures have room: you choose by the figures, and the place's page says its
  name. Starfish and Tacit wear one logo, so Starfish's card is the
  dark one, Tacit's orange burnt nearly black, wherever it stands. VoiceOver says the name and every figure in full. Who a payment from a
  place hides is not a column: "Both" and "Sender" told nobody anything, so
  it is said aloud on the card and told when you pay. Places stand A–Z, nothing is called best or drawn
  heavier for being ahead (one bold figure a column read as a mistake), and what is not known is a
  dash, never a guess: a fee not read, and the cost from Base or Robinhood,
  whose crossing takes a fee of its own. A tap on a place opens its own page with the
  token in hand and the keys up, Max on them, and its back returns to the
  table. Any other token on Base or Robinhood answers "Swap it to Ethereum": Swap opens on the same token on
  Ethereum, and once that swap lands its receipt (or a toast, if the sheet
  has closed) offers Make private with the token answered. The facts are the move-in ones
  (`PrivatePlaces`), not Receive's. Send and Earn are unchanged for anyone
  who already knows where to go.
  **The act has a moment of its own (`MakePrivateMoment`),** the same on all
  five places' pages. "Hold to make private" is held 1.3 seconds: the place's
  colour spreads over the receipt, from the edge by your thumb, and the amount
  and its dollars go under dots; let go early and both come back. Only the
  receipt changes, never the page round it. It stays that colour while the
  money moves, then becomes the place's card, with the receipt half in its
  pocket and how long until it is private on the card. One the place turns
  down says "Not approved" there instead. When the place counts
  it as private the receipt drops in and the balance moves, never before. Hold
  the card, from Sent on, and the receipt comes up as everyone else sees it:
  the amount, who sent it and where it went, with your balance and what you do
  next under dots. A deposit is public at every one of these places, so that
  is said there and nowhere is it called hidden. The page stays up for all of
  this instead of stepping aside after Face ID; put away by hand, the move
  goes on behind it. ETH into Tacit is a public send and keeps Send's own end.
  **On a token's page it is the public money's action, not a third verb (2026-12-20):** the verbs are Send and Swap, as keys; Earn is a key beside them where a place pays on the token; a token with no public part has neither.
  **Make private is Send, so it is built from Send (2026-12-17):** your
  tokens are Send's own list (network, mark, amount, dollars), your answer
  is the row you tapped, and Send's Privacy Pools row says "Earns
  2.0% in Aave" once a token is picked. With a public token in From, Send's
  private places are the thread's own table, never a row each with a choice
  that changed its line: that made you ask four times to compare once.
  Earn's private Aave row reads the same rate. A token sent
  across to Ethereum is offered Make private once it arrives there, never
  when the swap lands on Base. **Tacit is offered when it is yours
  (2026-12-18, owner: "it's not offering Tacit"), as Starfish (V2)**, which
  takes ETH, and TAC and DAI bought with it. **Tacit's first pool (V1) is
  offered for nothing new** (owner, 2026-12-30): Tacit's own app stopped
  putting money there on 2026-12-29 with no reason given, so neither TAC, nor
  ETH sent to its address, nor Swap's private TAC goes in from here. A past send to it is
  not offered again under Recent. Receive gives out
  no address of that pool: Tacit's is your Tacit ID, which only Tacit wallets pay,
  and any wallet pays the one Get makes. What is
  there is still sent, taken out and moved to Starfish, and farms stay, as on
  Tacit's page. One switch, `TacitFirstPool.takesDeposits`, opens it again. A Tacit account with no co-signer here
  is said ("To use Tacit, add a co-signer first.") with Add a
  co-signer, never left out unsaid.
  **From Base or Robinhood in one go (2026-12-23):** ETH, or the network's
  dollar, goes into Privacy Pools with one signature where it is. Across fills
  the deposit on Ethereum; its fee (about $0.50 when measured) comes out of the
  amount and is shown before the hold: until it is, the foot says "Checking…"
  and there is nothing to hold, so nobody approves a cost not shown. Closing the app changes nothing: it
  lands whole, or Across returns it to the network it left and Activity says
  so. An account Privacy Pools does not know yet makes its first move from
  Ethereum, and the other places take it there too, a reply away. This is
  Yours over speed: no server of Casberi's carries it.
- **Money can be split between places.** One place is seldom the whole
  answer: some where it is ready in minutes, some where it earns. Under the
  table a quiet row, Split between places, asks how much goes where, and its
  Back returns to the table. Home's ask when money arrives opens the table,
  as every door does: it opened the split, so the same words led to two
  pages. The columns are Gets, Cost, Earns and Ready.
  A tap on a place picks it; 25%, 50% and Max, the keys every
  amount page has, give it that share of the whole, or all that is still free, never more
  than is free, so nothing is taken from another place; the lit key again gives its part back. The keys stand
  in the foot while a place is in hand, so nothing on the page moves for them. Once a part is given the question's bubble says
  what stays in public. Next opens the first place's own page with its part
  filled in, where it is sent with that page's checks and its hold: a plan
  never moves money, so a figure that is wrong can only be a figure the page
  then judges, it is never more than is held now, and a page that came up
  on another token stays empty. A part that has gone (its send began on that page, or the holding fell by
  it)
  steps back and no longer changes; one whose send moved nothing is to do
  again. A plan under way, one part gone and one to go, is picked up by any
  of Make private's doors. Only private places are offered: a send from the public
  account to another address of yours ties the two together in public.
  Nothing is routed while balances are hidden, since a part could be worked
  back to a holding; the page is Make private's then.
- **Buy:** tokens, or a gift card: Category first, then Merchant and what
  pays (Safe's card, its networks in it); once ready the receipt says the amount and the merchant, nothing else.
- **Send:** to an address, a name, a contact or a zk.money tag; publicly or
  privately. Or to **anyone, with a link** (2026-12-11,
  `docs/specs/claim-links-spec.md`): your private ETH or USDC goes to a
  one-time address whose key is only in the link, on Ethereum (first) or
  Base, at least $5; a USDC link carries ETH beside it for its claim's gas
  (2026-12-18), its total said at Ready, and both are claimed and both
  taken back; they claim it on casberi.app/claim, to an address or an ENS
  name, with no app. The link is Copy, Share and Print (a page with its QR and amount, through the print sheet, 2026-12-18), never shown on screen; a waiting
  link stands under Private on Home (amber after a week) with Take it back,
  home to your public account; a claim is told. A link someone gives you
  opens Casberi (a universal link, claim links only, 2026-12-18) on one
  sheet: what it holds and where, then **Claim into your private account**
  (Ethereum: a Privacy Pools deposit signed by the link's own key, so the
  sender never sees where it went; your account registered first) and
  **Claim to your public account** (either network). A USDC link short of gas
  is topped up from your private ETH, and the sheet says the most that can
  cost ("Up to 0.0021 of your private ETH pays its gas."); a claim never
  sends more than it said, and asks again when gas rose past it. Why: whoever
  made the link still holds its key, so ETH sent to it is theirs too until the
  claim spends it. Your own link opens
  its own sheet. Private by default: From's list leads with Private's places.
  On Send and Swap the list is Home's cards: each private place, then
  Safe in one card with its networks. Swap's To is
  the same cards. No Private or Public to pick first: the cards say it. No amount is ever filled in for you, nothing is picked for you (2026-12-07: a
  pre-picked private send opened filled in, and the tokens were never
  seen). **To is three cards, where Receive's two stand**:
  Yours, private (the table above), Address, and Link, with the payment apps
  under them by name. They are the three answers to who it goes to: you,
  someone with an address, or anyone you hand a link. It was one list of
  your places, the wallets you follow, recents, contacts and apps, which took
  three screens to read. Address opens one list, a line each and no headings:
  the last send whole to do again, then the wallets you follow, then
  Contacts. Link stands only where one can hold what is in From. Money that
  is private already has Yours, public there instead, the way back to your
  Safe; Privacy Pools' and Aztec's own To are the same cards. An address or name may carry its network
  (ERC-7828 `alice.eth@base`, `0x…@eip155:1#checksum`; ERC-7831
  `alice.eth:base`): Send takes that network and then stays public on it; a
  checksum that doesn't match, or a network Casberi doesn't send on, is
  refused. A name with a network other than Ethereum reads the address it
  set for that network, else its default EVM address (ENSIP-11, ENSIP-19),
  never its Ethereum one: a name with neither is refused ("has no address
  on Base"), since a Safe's address differs by network.
- **Swap:** straight to the exchanges (Uniswap, Aerodrome), across networks
  through Across; limit orders through CoW. ETH into private TAC, USD or BTC
  is not offered, since it goes into Tacit's first pool (see Make private).
  Private TAC from ETH is Starfish's Add.
  **Sweep's** Network and Under stand in Swap's well, mark then word over answer; its receipt is Swap's
  (2026-12-07): what leaves over what comes back, large; its Network and
  Under pickers stand over the paper and its tokens are a list under it.
  Swap's title is one word (2026-12-09): Sweep is the first row of Swap's
  From, "Sweep small tokens", and Sweep's back is Swap. A To picked before a
  private From stays, when it is on Ethereum and that place holds it; from
  any other network it is asked again, since a private swap stays there. On Swap's and
  Sweep's receipt the dollars lead, large, the tokens on the small line.
- **Receive's addresses.** No QR code: it is a phone, an address is copied.
  Privacy Pools' is a new one each time: ETH and USDC on Ethereum and Base,
  ETH and USDG on Robinhood (a dollar on the wrong one is never moved in),
  and DAI, USDT, WBTC and WETH on Ethereum, which the same address moves into
  Railgun, read off the list it is watched for. A token must bring ETH with it
  for its move: private ETH of yours pays that on Ethereum alone. Send's To
  reads Tacit's pay link pasted. Your Tacit ID (owner: "lets do the identity",
  after Tacit's own ask)
  stands for the two addresses only Tacit wallets pay (owner: "it would be ideal
  if it replaces rows"): the one `tacit1…` Tacit's page shows for the key,
  which a pay field on Tacit reads for TAC (its chain lane) and for ETH (its
  pool lane), so one Copy does what two did. Its Name line is
  the .wei name that points at it where the co-signer chose one (two
  reads on Ethereum, no new host). A name and an ID only: the ID also names
  the key's Bitcoin side, which Casberi neither holds nor shows.
- **Earn:** lending and staking you can enter and leave from the phone.
  It asks one thing first, as Receive and Send do: **Private or Public**, two
  cards at Home's first card, each with its places' marks and what you have in
  them (Choose where you have nothing, a dash while a price is unread). A card says no rate: two places' rates
  add up to nothing, and a range ("12–202%") compares with nothing. A tap
  opens that side's table out of the card, alone on the page, and Back shuts
  it again. Both tables at once were some forty figures before you had asked
  for one. Where only one side has anything, its table is the page.
  A row is a pool that can earn: the place's mark, the token or pair, and
  Earns, You have and Earned in the same columns. A place is its mark and not
  its name, because a name beside the token left no room for a column of
  rates. What you have leads its place, most first; a pool you have nothing
  in shows its rate, so the page that says what earns also says what could. A
  place shows your biggest three (or its first row where you have none) and
  folds the rest behind "N more", unless the whole side fits the page. A
  figure a column cannot hold is not written: under a cent is "<1¢". Nothing
  is "$0" in grey once it was read, what is not known is a dash, and a place
  that publishes no rate says "Varies", as Make private's table does. Only
  Earned is blank, where nothing is in the row. AZTEC on its way back from
  Olla is still what you have. A grey word stands under a name only where
  the name is not enough: the network of a token Aave takes on two, the day
  a farm's rate ends. Earned is what the position has made since this phone
  first read it. **Points are a row of their own** under Privacy Pools'
  tokens: they come at their own rate, so many a dollar a day, and what they
  have come to is a count, never dollars.
  **Deposit and Withdraw** stand at the head, where Send's From and To do,
  and the one pressed turns into its own From and To in the same place, so
  nothing under them moves. There is no figure there: the cards say what you
  have and Home's Earned says what it made. Deposit down, every row
  deposits; Withdraw down, a row (or a side) with nothing in it dims; at rest
  a row with money in it opens its Withdraw and one with none its Deposit.
  Back undoes the last thing done, the side or the key. The amount is the
  next page, and its place goes back to the table with that key down. Hiding
  balances hides what you have and earned here, and leaves the rates.
  Under the two cards: what a year comes to, a bar a month of what was
  earned, up to six, and **Positions**, what your own account holds that the
  tables do not list: a loan, a perp, a pool, AZTEC staked, an order. There
  is no Positions page: a followed wallet's are on its own. Positions in All,
  and a loan of your own on Needs you, open Earn there.
  Opened for a token (a card held on Home, a token's page, its long press),
  Deposit is already down with the token in From and the rows that cannot
  take it dimmed. That replaced a separate page that asked where a token
  earns: it showed the same places a second way, and one page that answers
  both is less to learn. How soon a place is ready and what it costs are
  said on the page of the place you pick.
  Nothing is picked for you, Tacit included, however much it holds: From
  and To read Choose until you tap a row. Tacit's farms are Tacit's rows,
  as Home counts them.
  A Tacit farm with ETH on one side is joined from Deposit (2026-12-08),
  Tacit's own zap: Tacit's relay proves your share while nothing has left,
  your account sends one transaction to Tacit's router (checked first: that
  router, no more ETH than shown), and the relay bonds the share. What it
  gives up against the market is said, and one tick asks for it, as on every
  Move page: from 15% given up, or an unchecked price. It is a Move page
  in the tray (From, To, Amount, 25% · 50% · Max). A farm with no ETH side
  still opens Tacit's site. Deposit lists a farm only while it pays, since
  an ended one would take ETH and earn nothing; Withdraw keeps it, with the
  day it ended. Each farm has its own last day.
  Withdraw takes all of it out, private in Tacit. Where the position has
  earned TAC, Amount also offers **What it earned**: only that is claimed,
  and the position stays in the farm.
- **Tacit accounts:** Casberi opens the Tacit account you have, through your
  co-signer's wallet. One is made on Tacit's site, and Add's Tacit thread has both ways there (2026-12-21):
  "Make it here" opens tacit.finance in the app's browser, and "Send the link
  to your computer" shares it. In that browser the site only ever gets your
  co-signer, never your account, and cannot send: Tacit makes its keys out of
  a signature, and your account signs differently each time, so keys made
  from it could never be made again. A line over the browser's bar says which
  sign-in to pick (Connect a wallet, then Casberi) until you connect, because
  the site also makes accounts from a passkey, which Casberi cannot read.
  With no co-signer the thread offers
  "Add a co-signer". Tacit credits no deposit from a contract account, which
  yours is, so its rewards are earned only through an address tied to your
  co-signer (Starfish, below).
- **Starfish:** Tacit's second chain (2026-12-16). Read Starfish, the last
  row of Tacit's list on Home, asks your co-signer for
  Starfish's own signature, and its ETH, TAC, DAI and wstETH stand under
  Tacit named "Starfish", each with what it earned from Starfish's rate
  (Tacit's own `view`).
  Opening Tacit never asks for it. **One signature a sitting (2026-12-17):**
  the key stays in memory for a quarter of an hour at most and goes when the
  app is backgrounded; never written. The Read row stands only while
  Starfish is unread, three days old or stopped. **Blocks already read stay
  on the phone**, sealed with a key made from Starfish's and checked against
  Ethereum before use, so a fee need not wait on the whole chain again. The
  cost: the file shows this phone has used Starfish. Forgetting Starfish
  deletes it.
  **Add** (Send's To under Private, every Starfish token's page, Earn): ETH
  as it is, TAC or a stablecoin of yours, or TAC, DAI or wstETH bought with your ETH in the same
  transaction (Tacit's `eth-swap`; a Safe signs no token permit). Starfish's
  room and fee are read with no key when the page opens, so a full pool or
  an amount over your ETH stops before your co-signer is asked. The
  transaction is held to its contract and to the ETH quoted (or at most the
  ETH a token may cost). A full pool offers **Tell me when there's room**:
  later wallet passes read the room with no key and notify once.
  **A stablecoin goes in as DAI** (2026-12-21, once Tacit opened it): USDC,
  USDT, USDS, USDe, BOLD or DAI of yours stands under Token when you hold it.
  You type what leaves your account. One operation approves exactly that,
  swaps it to DAI on Curve (USDS through Sky, one for one), approves exactly
  the deposit and makes it, so all of it happens or none does. The deposit is
  the swap's floor, 0.15% a pool under the quote, and the rest stays in your
  account as DAI, said on the receipt. A pool paying under 98 cents is
  refused. Tacit's own zap takes a token signature, which would ask you
  twice. Out is DAI; a take-out as USDC was left out, since Tacit's is a
  second, public swap that Swap already does.
  **TAC you hold goes in as TAC**, since Make private sold you more TAC with
  your ETH and left yours public. It stands under Token like a stablecoin, "From your account", and
  is what opens from Make private and Earn. One operation approves
  exactly the deposit and makes it, the call Tacit's own wallet makes for
  DAI; its page asks a token signature for TAC, which a Safe can't give.
  Before the quote Starfish is asked which TAC it takes, since Tacit can move
  the chain to a new one, and stops if it is not yours.
  **Earn** lists Starfish for wstETH only (Lido's rate, privately); plain
  ETH has no published rate, so it stays in Send. Earn's **Withdraw** lists
  every Starfish token you hold and opens Take out. **Its rate is
  measured** (2026-12-17): Starfish publishes none, so a share's worth is
  marked about twice a day for two months and the year's pace of its rise
  stands on each token's line, none under a day of marks.
  **Tacit is one place in Send** (2026-12-22, owner: "starfish should be with
  Tacit in a Tacit category"): From lists Starfish's tokens under Tacit, each
  saying Starfish on its line, and To stands Starfish right after Tacit.
  **One row for a token on Tacit and Starfish:** a token held on Tacit's first chain and on
  Starfish is one row with one figure in Tacit's list; its page is any
  token's page, its places listed as a public token's are, with Send, Deposit
  and Withdraw at the foot. Moving between Tacit's two places stays on Move. A token in one
  place alone keeps that place's row.
  **A card lists what you can move from it.** What the same key holds on
  Bitcoin (TAC, bitcoin, other Tacit tokens) is not
  in Tacit's card or its total: a balance you want to move and then find you
  cannot is a worse experience than a total that leaves it out. Posted
  weighed against Crafted here. Money that is only read has its own places:
  a linked app, or a wallet you follow, which is where what the key holds on
  Bitcoin stands ("Tacit on Bitcoin", under Following).
  **The Tide Pool:** Tacit's private pool of trading pairs, held by the same
  keys as Starfish, so it is read with it and stands in Tacit's card. Earn's
  Deposit offers TAC/ETH and SPX/ETH, paid with your ETH, and Withdraw pays
  ETH back to your account; it is here because both ways are. A share is
  valued at the ETH the pool would pay for it now, never at two sides added
  up. No rate is said, since Tacit publishes none, and the deposit page says
  the risk (it can fall if the pair's token does), that the ETH put in is
  public, and when it lands. Every ETH figure has its dollars beside it. Getting in that gives up 5% or more asks
  for one tick. A withdrawal is paid to a one-time box, and Tacit's relay
  turns it into ETH, so your account sends nothing; its terms are kept on
  this phone until it has paid. One the relay leaves for an hour can be
  finished from your account, and a deposit no block took comes back after a
  week, found on Ethereum even by a new phone. The withdrawal's limit is 1%
  under the pool's price, where Tacit's page keeps 0.3% or less, and its time
  five hours, not two: past either it would wait, or pay a share token your
  account could not use here. Yours over a tighter price.
  From another wallet, in the deposit's Token list, gives the pool an address
  of its own, which any wallet can pay with ETH or the pair's token; Add to
  Starfish has the same choice. What arrives is offered to
  finish, and Tacit's relay sends it, paid out of it, so your account sends
  nothing; the payment in is public and the share is not. The page shows the
  least it becomes, and a price that moved past that asks again. Tacit's own
  page numbers these addresses the same way, so each finds the other's.
  **Money stopped part way is said on Home:** a deposit the Tide Pool or
  Starfish did not take, a withdrawal nobody delivered, one stuck, or money
  that arrived and waits to be added is an ask under Home's card, its button
  the same act as its row in Tacit's list, and its alert is titled for what
  happened ("Needs you", "Came back", "Didn't go through", "Arrived"), never
  "Sent privately".
  **Take out** (every Starfish token's page, and Send's From): an exit to
  your public account, or a private send to a pasted `tacit2:` address or
  .wei, .gwei or .eth name, or one you saved after paying them (Starfish addresses are
  kept in Contacts by name); proved here, no Face ID; Tacit's fee leaves on
  top. The proof goes on behind the sheet (2026-12-20): from the hold the
  sheet closes and the capsule says the rest, as Tacit's own send does; a
  failure opens Withdraw again with its reason.
  **To any Ethereum address, as another token:** To also takes a pasted
  Ethereum address, an exit to them. Token then offers what ETH, TAC, DAI
  or wstETH can arrive as (USDC, USDT, DAI, wstETH, WBTC, LINK, UNI, AAVE,
  TAC). TAC has no Uniswap market, so its least is priced from Tacit's own
  TAC pool, two nodes agreeing.
  Tacit's relay trades it on the way out, at a least this phone set and the
  page shows, and the trade pays only the address named. A price under the
  least for two hours and it arrives as the token that left; half an hour
  past that your account can send it on itself. One hold, nothing sent from
  your account. Ethereum shows the amount and the address paid, never whose
  Starfish balance it came from. Its terms are kept before anything leaves.
  **Through Ethereum** (2026-12-21; owner: "make all these things possible"):
  a take-out or send still waiting after two hours, or one Starfish's leader
  has not answered for in five and a half minutes, says "Stuck · Send through Ethereum" under Tacit, and you
  are told once. Its page shows the escrow Starfish's contract asks (0.0013
  ETH that day, never given back), the network fee (about 6M gas) and that
  Ethereum will show your account sent it; Face ID, and Starfish's blocks
  must take it an hour later (the landing contract's `force`). It is the same
  proven spend, so it can never pay twice. Yours over Private: the way out
  cannot depend on Tacit's server. The proof is kept on this phone, out of
  backups, until the move lands (`Model/StarfishSpends.swift`).
  **A send with no answer holds the next one** (`Model/StarfishPosts.swift`):
  the leader may have taken it, and a second try would pay the same person
  again with other money. Every send is written down before it leaves and asked
  about by the hash of its bytes. Until the leader says, no take-out, send,
  link, combine or swap starts, and the page never says to retry. Taken, it is
  followed as any other; not there after five and a half minutes, the longest a
  lost post can still arrive, you are told it stayed where it was.
  **Swap** (ETH, DAI and wstETH for each other, from Swap's From under Tacit
  or the token's page): Tacit's own private swap, so what you hold never
  comes out. It leaves Starfish for a one-time address, Tacit's relay runs one
  Uniswap trade there, and what was bought waits at an address of your keys,
  finished in as any paid address is. Your account signs and sends nothing;
  Ethereum shows the amount, never whose. **It takes one hold where Tacit's
  relay brings it in:** right after the hold, while the keys are open, deposits
  good only for the swap's own address are proved and handed to the relay,
  which sends the one that fits once the trade has run, so it lands with
  Casberi closed. Where the relay takes none, or brings nothing in for a
  quarter of an hour, it takes a second hold, because the Starfish keys are
  never written down: you are told, and finish it, Yours over fewer taps. The
  page says which before the hold, with the least that reaches Starfish and
  the most each fee takes; a price
  1% lower, or a dearer relay, asks again, and one over 10% under the market
  is refused. A swap the price ran away from comes back after two hours, and
  half an hour past that your account can send it back itself. TAC is not
  swapped: Tacit has no trade for it. Its terms are kept on this phone before
  anything leaves, and the keys alone find it on a new one.
  **Send to anyone, with a link** (2026-12-21): To on a Starfish token's page
  also takes "Anyone, with a link", Tacit's own gift. The link holds a
  one-time Starfish account; whoever opens it claims the money at
  tacit.finance with no app, to Starfish or to an Ethereum address, and pays
  Starfish's fee out of it (so a link holds at least three fees). Its row
  under Tacit gives the link again or takes it back until it is claimed, and
  you are told when it can be claimed and when it was. Casberi keeps the
  link's number, never the link: your co-signer's signature makes it again.
  Tacit's own page can find every link too, so losing the phone loses none.
  **Moves land on their own:** each add, take-out and send is kept with its
  id at Starfish's leader for two days (60 while this phone holds a deposit's
  record or a proven spend), asked after every wallet pass with
  no key, moves the balance and notifies when it lands (and stays in
  Activity as Tacit's own moves do), and says "Waiting
  on Starfish's next block" when slow. A deposit Starfish refused, or put in
  no block for a week, stays,
  amber, with Get it back (the landing contract's `reclaim`, Face ID).
  **A lost phone loses none:** each read also looks through the contract's
  list of deposits for ones it still holds for your account or your paid
  addresses, and each stands as the same row. The whole list is read and
  matched here, so no node learns whose is looked for until one is found.
  **An address any wallet can pay** (2026-12-23; owner: "do 1, 2, 3"): Get,
  on Receive's Private card once that token is asked, makes an Ethereum address
  for ETH, TAC, DAI or wstETH, one for each token, that an exchange or anyone's
  wallet can pay, and copies it. One nothing has reached is given again.
  It is a deposit box of your Starfish keys, so your co-signer signs once to
  make it and the keys alone find it again on a new phone. Casberi asks after
  it with no key for half a year, tells you when it is paid, and Finish
  proves the deposit here; Tacit's relay sends it and is paid out of it, so
  your account sends nothing. The page says the most the relay and Starfish
  may take, and past that it stops. The payment in is public, and the page
  says so. A paid address is not given out again. Tacit's own site does not
  list these addresses (its boxes are numbered apart from Casberi's).
  **Combine** (2026-12-23): Starfish spends two amounts of a token at once,
  so money that came in small goes out in parts. Where Withdraw says how much
  goes at once it also offers Combine it first, Tacit's own: the two largest
  become one, for one fee, and stay in Starfish.
  **Tacit's rewards** (2026-12-23): Tacit pays Starfish depositors in TAC. A
  switch on that address page, off each time, ties the address to your
  co-signer before any money reaches it: your co-signer signs it, and Tacit's
  rewards service publishes it for good. It trades Private for Yours, so the
  switch says anyone can see it, and these addresses come from a range of
  their own, never one given out without rewards. Your co-signer claims the
  TAC at tacit.finance; Casberi shows no figure for it.
  **TAC from Tacit's first chain** (Tacit opened it 2026-12-17; "Move to
  Starfish" on Tacit TAC's page) is Tacit's own two-step move: Tacit's
  ordinary private send to a deposit box of your Starfish keys (Tacit's Send
  page, To named Starfish), then Finish once the boxes hold it (every box
  in one hold, each paying its own tip and fee; a box too small for them
  says what to add, and the send takes no less than can finish, so TAC never
  sits where it cannot move), proved here
  and paid to Tacit's relay from the box (its tip shown as "Up to" half
  again the quote, so a gas tick never fails the hold); your account sends
  nothing. A deposit with no id at the leader or no reclaim record is not
  sent.
- **Tacit sends:** a send back to public or to another Tacit account
  merges your notes first when the amount needs more than two of them, as
  Tacit's own app does (2026-12-10): each merge is a pay to yourself, its
  fee is in the Fee line before the hold, and Max is the most that can go
  after those fees, not the whole balance. A send handed to Tacit is written
  down and taken up on every wallet pass for two days (2026-12-17: Tacit's
  chain can sit half an hour between blocks, and a closed app lost it):
  Tacit's list on Home says "Waiting for Tacit's next block" past five minutes, then
  "Tacit is paying it out", and "Ready to claim" if Tacit left it owed,
  whose tap opens Send with Claim. The receipt states one fact a line, the
  amount to four figures as Home does.
- **Round-ups:** every buy, send and swap rounds up to the next $1 or $5, as
  picked; the change is saved, earns, and moves into your private balance at
  about $10. On Base the send or USDC swap that reaches it starts the move, its own
  change included, and the count starts again at 0; from another network the
  change is still crossing, so the next transaction moves it. The payment lands
  first and the move follows by itself, under the same Face ID (2026-12-26:
  opening Privacy Pools takes up to a minute, and inside the payment's ten
  seconds it was given up every time). Where Base asks for your co-signer it
  still goes with the payment. Across may take up to 10% of a move: its fee is
  Ethereum's gas, so 5% stopped a $10 move about one day in three. A Buy carries
  nothing: its change goes with the next one (2026-12-14).
  A send of ETH or a token rounds up its dollar value; like a swap of ETH, its
  change goes with the next dollar send or swap (2026-12-19).
  Across's fee comes out of what moves when the account has no USDC to spare
  for it. A move that was due and did not happen says why, on the receipt and
  in Round-ups' sentence on Home, and tries again with the next one (2026-12-15).
  A payment waits at most 10 seconds on each part of it, then goes alone (2026-12-22).
  The row stands in a month with nothing spent. Its line says where Round-ups
  goes, what you have and what is left ("Round-ups moves to your private balance
  at $10. You have $6.20, $3.80 to go."); set aside and still owed are one
  figure, and Aave is not in it (owner, 2026-12-22: "it needs to be eli5"). Turned off, what is set aside reads as lent, so Earn's
  Withdraw offers it; on again, it is Round-ups (2026-12-15).
  It is yours to take out at any time, on or off. **Round-ups is one row of
  Home's month and has no page of its own.** Opened, the row draws the heap,
  the one sentence and each round-up (four, then "N more" in place), and under
  it a bar of keys: Withdraw, which pays your public account and leaves what
  you lent beside it alone; Make private once there is enough, the same move
  under one Face ID; and Change, which opens the + thread on how it rounds.
  Its line in a token's card (USDC, under All and Public) opens that same row.
  There was a page as well: it drew the same heap, sentence and list, but held
  Withdraw where Home held Change, so one pot read as two places and neither
  could do everything. Only a send on Base started the move, so without
  Withdraw the money had no way out.
  Its words (2026-12-23): the switch, the Add thread and the tray all say "every
  buy, send and swap"; the pot is singular ("Round-ups is on", "Round-ups
  moves"); a pick's row reads "$3.40 saves 60¢"; and the tray and the keys walk
  say one sentence, what the change earns and when it turns private, with the
  fee as a share "of the interest". It was three paragraphs naming USDC, the
  public balance and both networks (2026-11-22); Minimal outranked the detail.
- **One name for one thing (2026-12-23, owner: "yes" to a walk of every
  account's words).** Beside a private place the Safe is "your public account";
  alone it stays "your account", and "Safe" is its mark and Export's word. "Your
  private balance" is all private money together; one place is named ("your
  Railgun balance", "Privacy Pools"). The second key is "your co-signer", never
  "your Signer". A fresh address is "a new address of yours"; Tacit's yield is
  "a share of Tacit's fees"; the guide names the device it runs on.
  **A new account's first move has two halves (2026-12-15):** Privacy Pools
  takes a bridged deposit only from an account it knows, so the first time
  Round-ups crosses to your own account on Ethereum, and one Face ID there
  ("Finish moving Round-ups", in Needs you) registers you and makes it
  private. Its target is a whole dollar over $10, enough for both fees, and
  it waits while Ethereum's fee is over 15% of it.
- **What you hold is what Send and Swap offer (2026-12-15).** A token or a
  network that did not answer stands on its last reading; only an answer of
  zero takes one away. A check against Ethereum holds a read for 8 seconds at
  most, then the node answers and Nodes, in Settings, says Not verified. An answer
  whose proof fails is refused, never read from the node unproven: an outage
  falls back, a lie does not (2026-12-23).
- After Face ID the sheet closes; a capsule says the step under way and a toast
  the end. Send into Privacy Pools asks Face ID at the hold, before the proof:
  asked after it, the sheet stood on "Preparing…" for minutes. A failure reopens the page. On Home the capsule alone says a move
  running behind its sheet, and when the move ends it goes down into the
  month's row, which takes the new figure (a deposit's goes into the Earn key,
  since it spends nothing, and its row in Earn gives and rolls when you next
  see it): the same news in a bubble as well
  pushed Home down and up for a frame each.

### Wallet pages
Pages behind Home, each with the back disc at its foot, on the left, and the swipe right.
- **Size is the amount (2026-12-07, the "bolder" canvas):** on the month's page
  a row that is a twentieth or more of its month's money, in and out
  together, has its dollars on larger rungs (20, 28, the one
  half-or-more row 34); only the figure grows, the name stays the list's
  size on one line; a month of under five money rows sizes
  nothing. Money that stayed yours (a swap, a move between your accounts,
  into a private place) is one grey line: a glyph for what it did, the
  pair, the amount; its venue and quantities are on its sheet. Home's lists
  keep every row at the list's size. Round-ups draws its change
  since it last moved as a heap of coins, each as big as its cents, over
  the bar, each coin saying its cents with their sign; its head takes its
  own height, and its rows carry no coin (the amount is on the right). Its
  sends stand under a heading a month, each row who you paid, the amount
  and the day in its grey line
  (2026-12-09: most days held one send, so a day heading stood over
  every row). Change set aside before the list began (it
  started 2026-12-07) is one coin, the oldest, and one row under Earlier.
- **The 2026-12-07 batch:** Places and Fees lead with a typed
  head (caption, figure, one line) and no chart; Fees with no sends says so
  and draws its empty list. Round-ups stamps "Saved"
  the first time its page opens after it moved into your private balance. A
  Watchlist price that moves while you look turns only its changed digits.
  A followed wallet you have read glides from New to Quiet. Money that
  arrives prints on Home's balance, on the receipt it already stands on.
- **What a token totals:** its sheet totals what its row on Home totals, by
  Networks and Private; exchanges stay on the Linked line. Money lent on Aave
  is a row of its token ("USDC" over "5.1% on Aave"), never an Aave row,
  Aave's last reading included (2026-12-08).
- **The month:** what you spent and every transaction in it, on one page named
  for the month. It was two, Transactions and Statement, and each added the
  month up its own way: one said $870 went out where the other said $1,770.
  Now the page and Home's row say one figure, places and fees
  added up. Its card holds up to six months as bars, each with its sum, then
  Places and Fees (only when there are some), then what came in, a paycheck into a bank as much as a payment to a
  wallet. A bar turns the whole page to its month, and so does
  the row at the foot, which names the month before ("December") and goes on
  past the last bar, skipping a month with nothing of yours. There was a second
  list of everything behind it: it drew each row another way, in sentences that
  wrapped, and mixed in the wallets you follow, which have their own pages.
  One app's or one wallet's own list has no month of yours in it and is called
  Activity, with In and Out over it; it goes back in place, a screenful at a
  time, to its first row. No list says how many it holds: that tells you nothing
  about your money. The icon's quick action and the widget are Activity too,
  where a month's name alone would not say what it opens. Wherever a
  move is listed it is what happened on one line and who to who under it
  ("Made private", then "Public → Privacy Pools"), since the pair or the whole
  sentence as the name wrapped; on a contact's page a swap is "RNBW for ETH"
  with what came in.
- **Its transactions:** every move, by day, named as it happened; a Wise transfer says
  its state and what arrives ("Sending · €141.00 arrives"). A card's offer is not
  a move and stays on its card. A stranger's arrival under ten cents folds into one grey row at the end of its day ("3 tiny arrivals"), which opens them in place; a marked lookalike stays its own row (2026-12-09). A move of your own
  lands as its row within a few minutes with the app open, with no pull: only a
  whole wallet pass landed it before. A move still running
  behind its sheet leads Under way, its step, the steps done and its seconds,
  until it lands as the row it became (never on Home's head).
  A send to a payment app waits in Under way until a buyer pays; no buyer
  ever may, so its sheet offers Cancel send, which takes the money back
  out of Peer's escrow (2026-12-08). The days are plain rows, each with its
  total.
  A row opens its sheet: who it was with, the amount on its paper with
  what it was worth, the stamp (white: no green on a receipt), its verbs at the
  left, then your history with them ("At Whole Foods", "With Savings",
  "ETH trades"). A private move's receipt names the place with its mark
  ("From Privacy Pools", "From Aztec"), never "Private" (2026-12-08).
- **Linked:** the accounts your apps hold. It stands in Home's list last
  of its board, under Needs you, Watchlist and Following, with what they hold in all, and that
  sum is its own: the balance does not count it. Home's
  Linked row opens in place into one line an account ("Apple Wallet ·
  Savings", whole dollars, biggest first), and a line opens that app's
  transactions.
  An account that says nothing of what it holds (a card) is in that list by
  its name; where none says, the row counts them. The row is always Linked,
  as Following is. One account: the row goes straight there. Setting accounts up is the
  catalogue's (Add's Linked accounts), which shows no balances.
- **Earned:** what your money made this month: interest, rewards and fees, in
  dollars at the price when each was read, never what a price did (a gain or
  an average cost would be a guess). It is a row of Home's list, and a tap on it opens Earn: what was earned
  and where it earns are one page, so the months stand under Earn's table and
  each row says what it made. A second list of places under the row said the
  same thing twice. The month's page does not say it: told in both, one sum
  read as two. Each place's own
  figure is read and the rise since the last reading is counted, on this phone
  (`EarnedMonths`): a first reading counts for nothing, so the month counting
  began says "since Dec 26", and a rise too large for the rate is a deposit.
  The Tide Pool's fees, Uniswap's and Aztec staking rewards say no figure and
  are left out.
- **A pending card charge is spent.** It counts in its day, the month and
  Places alike, since the money is committed and a day once read as more than
  its month. Two weeks on with no settling it is a hold the shop let go of
  (petrol, a hotel), and counts in none of them. (`SpendingSource.isDroppedHold`)
- **Places and Fees are lines of the month, never pages.** A
  tap on a line brings what it is made of out under it, and a second tap
  puts it back; one is out at a time. Each had a page, and each page said
  the month again a tap away from it: Places listed the month's own charges
  a second time. Every door that named one of them lands on the month with its
  line open. Places sets every place's name on the type ramp at the size of
  what it cost, largest first, flowing like a sentence on shared baselines,
  its whole dollars beside it in grey, a place under a twentieth grey; a tap
  on a name opens that place's charges in a tray. Under Hide balances the
  names are one size and wear no figure. Fees is each network with its
  mark, its sends, what one cost and its share.
  Round-ups is not on the month's page and never part of what you spent:
  its page leads with what it waits for as the figure, a bar to the move
  under it with "to go" at its end (2026-12-07, was a ring: the list now
  starts on the first screen), and where it came from, no section name, the
  sends that rounded up grouped by day, a day's sum only over two or more,
  kept on the phone until the pot moves private.
- **No subscriptions.** Casberi does not track what you pay for repeatedly,
  by a card or by hand. None of it is paid from Casberi, so it was a second
  app's job inside a wallet, and a plan typed by hand counted as money spent
  with no charge behind it. A charge that repeats on a linked card is a place
  in Activity like any other. What stays is the warning: a plan whose price
  went up says so once ("$13 to $15 a month"), from any linked card or bank
  that names the shop (`PriceRises`).
  Rocket Money's bills still to come are no row of Activity, since nothing has
  moved: its own page lists them under Coming up, each with the day it is due.
- **The icon's long press:** Move, Needs you (its count, "7 new",
  as Home's list says it), Activity and Hide balances (Show balances
  while hidden, switched before the first frame). Require Face ID under them
  is iOS's own. Written as the app leaves the foreground (`QuickActions`).
- **A tap on Home's balance hides it (owner, 2026-12-18)**, and a tap while
  hidden shows it again. It is the one switch (it left Settings 2026-12-23).
- **Needs you is one page.** What waits on you, the risks and what you have allowed told one story on three pages (Needs you, Permissions, Risks), each with its own count, so they are one page under the best name of the three. It opens on one number, the same one Home's row says: every ask standing and every risk you have not seen, each counted once. The asks lead, as the bubbles Home says them in; then the risks to look at; then Privacy, Ratings and what you have allowed; what you have seen stays at the foot. An app's own page keeps one door to it, with that app's asks.
- **Its risks:** how many you have not seen count in the page's number, and those very ones stand in one list, with one "Mark all as seen" (2026-12-23; they stood in two places with a verb in each). Seen, what you rely on stays at the foot in grey and the fakes go behind "Seen 3". Between them: Privacy, Ratings and Permissions, in that order. Permissions (approvals, including one NFT's, and delegations) and threats (address
  poisoning, fake tokens, fake transfers). Opening a received transfer checks
  its sender again against the addresses you know today, so a lookalike that
  landed before you first paid the real one is flagged before Copy. Three scans, each run only on a
  tap and kept on the phone: Privacy (Nymis, per address), Your wallets
  (Walletbeat: Casberi, the app your co-signer key lives in, and the wallets you
  connect or follow; a failure Walletbeat states flags a wallet however little
  it has checked) and Where your
  money sits (ETHBEAT: the networks your public money is on and your private
  places). **What you rely on (2026-12-09):** known risks in the services
  your money depends on, each shown only where it touches you, each
  counted in Risks until marked seen: Aztec, Railgun and
  Privacy Pools prove on BN254, which the Ethereum Foundation calls unsafe
  (named where they hold money; Tacit's chain proves on Pasta, so not
  Tacit); Human Passport refuses Tor (with an Aztec account); Shield signs
  every move into and out of Aztec, so without it money stays in Aztec;
  Tacit's servers read private TAC. **Changes to contracts holding your
  money (2026-12-18):** when one is paused, upgraded (at once, or
  scheduled through a timelock) or handed to a new admin or owner, one row
  lands at that moment, naming the contract and the change ("Olla",
  "Upgrade scheduled for Dec 22"), and opens the transaction. Only the
  contracts holding your money while they do: Aave's Pool where you lend,
  Olla's vault, the Privacy Pools Entrypoints, Railgun, Across's SpokePool
  while a crossing is under way, and the Morpho vaults your wallets hold.
  Read forward from the first pass over the account's own nodes, through
  Tor; never a notification. A row is a name and a few words
  ("Shield", "Can block Aztec moves"); a tap opens the whole fact and its
  page (2026-12-16). None tells anyone to move money. **The
  rule (2026-12-10): a risk can cost you money or expose you, with no way
  around it. Widened (owner, 2026-12-18): a timelocked upgrade counts
  too, though it leaves a way around it, because you can act on it before
  it takes effect; that is when being told is worth most.** So these are not listed: 0xBow's approval (a feature: a no
  sends the deposit back, which reveals nothing new; the deposit says
  "Being checked" and "Not approved"), 0xBow's relayer (a ragequit gets
  around it), bundlers (every network has two, both through Tor), and Base
  and Robinhood balances being read from Zerion and Alchemy. None of them is
  explained elsewhere either: "posted" means the moment says it, never an
  operating manual. Each address and each rating keeps its own Scan, so nothing is
  sent unasked; the page explains none of them (2026-12-09). A scan shows findings in the source's words, worst first, with no
  score, and says what moved since the last one ("Since Dec 3"). Walletbeat and ETHBEAT stay
  feeds in Media; their posts never rescan. **Counted in money, posted, and
  Casberi first (2026-12-12):** the ETHBEAT row says how many dollars sit where
  ETHBEAT flags ("$3K sits where ETHBEAT flags"), and each place in the reading
  carries your amount, since a place's count treats a leftover like savings.
  Each place shows its worst finding, the rest one tap down ("1 more from
  ETHBEAT"). A post in either feed about a place in your reading, since the
  scan, leads the row ("New from ETHBEAT about Railgun") until you open the
  reading, and stands under its place there. Casberi leads its own Walletbeat
  reading whatever its grade, with its code and its answers waiting on
  Walletbeat's review: this app's gaps shown first, in Walletbeat's words.
- **Following:** wallets you watch. The app cannot know whose a followed
  wallet is (it is often your own: a hardware wallet, a Safe), and it does
  not ask. So its money is not added to your balance, and its loans, pools
  and stakes are listed on its own page under Positions, not with yours. But
  what it warns of still reaches you: a loan near its line on a wallet you
  follow stands on Needs you and notifies, and a tap opens that wallet.
  Signatures waiting cover every address too. What can spend and who can
  act are listed on Needs you for your own account and the Safes you sign
  for, where revoking is yours to do; a followed wallet's are read when you
  open that wallet.
  It is a row of Home that opens in place, never a page: the ones that
  moved since you looked under "Since Nov 30", with what moved, the rest
  under "Quiet", a name and its figure alone. A page listed the same
  wallets a second time, and nothing in the app opened it. Each wallet
  opens its own page from the row. The row and the page count a wallet's
  moves by one rule: what waits on a signature, what has a date coming, a
  bill, a balance as it stands and an offer are not moves, and a private
  move is counted once.
  **A wallet's own page is a second Home** (owner, 2026-12-19): since it is
  usually your own money kept elsewhere, it reads in Home's order. One card
  holds "Holds", the total, what that did since you looked ("$246 less since
  Nov 30", else how many moves it made), its line and its three biggest
  holdings. Then Send and Copy address as your replies, then Activity:
  the three newest in Home's row shape, each with its day, and a door to all
  of them. With one wallet followed, Home's Following row opens this page
  directly, and back goes to Home. The next wallet is followed from Home's
  plate, never from here: one act, one door.
  **Tacit on Bitcoin follows itself** (owner, 2026-12-26: "a followed wallet
  appears when you do it", never an option): opening Tacit asks what the same
  key's Bitcoin address holds, and if that is anything (TAC, another Tacit
  token, or bitcoin past dust) the address stands in Following under that
  name, with Tacit's logo. Nothing there, nothing shown. Its page is any
  followed wallet's, with every token on its card and no Send, because
  Casberi makes no Bitcoin transaction; it is in no total and takes none of
  the five places. The bitcoin updates by itself; the tokens need the key, so
  they update when Tacit is opened and the head says the day, once, when that
  is not today. The first time it appears a toast says so. A
  token counts only when the key opens it and Tacit's set, checked against
  its pool on Ethereum, holds it, so a figure can be short and never long.
  Unfollow once and it stays gone, on every device, and the address is
  not asked about again. Forgetting Tacit takes it too, and opening Tacit
  again brings it back. Posted weighed against Private: a Bitcoin explorer
  learns that address is being looked at, through Tor where Tor is on.
- **A card paid off is your own money moved (2026-12-14):** an Apple Card
  payment, or a bank transfer to a card you linked, is never money in, money
  out, a refund or spending; with both ends read it is one row ("Checking →
  Apple Card"). A paycheck or interest into an Apple Wallet account is
  Received, never Refunded.
- **Watchlist:** tokens you watch, with their price and day's move. It is a row
  of Home and has no page: the row opens to the chart, its windows and
  every token, and a page said the same a second time. Shut, the row names
  the token its figure is about once you watch more than one ("ETH +2.1%").
  A watched token opens a sheet, never a page, and it is the held token's
  own: one you hold shows what you have, where, and its keys; one you
  don't shows its name, its chart and Swap for it as its key. Unwatch
  is the last button in the bar on both, as Unfollow is on a wallet's
  page: the same act is drawn the same way wherever it stands. One word
  each, so four buttons stand on one row; a menu that offers the same act
  says the same word.
  One held only in private places says what is
  there, and its keys are those places' own. Two pictures of one token
  read as two tokens. The sheet has no Make private link: Send is a
  button on it, and Send's To is where the private places are compared.
  A token on All says its day's move only at five percent or more, in
  whole percents ("+13%"): a tenth is noise beside the money. It stands
  at the trailing edge, before the money: after the name it began wherever
  the name ended, and a run of them could not be read down. "You hold" is
  Home's figure for the token, private money included. With two
  or more, each row draws a small line over the box's window (1D, 1W…), in
  the ink of its move over that window; a token with no window draws none,
  and one token alone draws no line under its box's own (2026-12-07). The
  box's window chips trail.
  The head is type over the chart (2026-12-07): the token that moved most
  today and by how much, in its ink ("ETH today", "+2.1%"), the figure
  Home's door shows, never an average; with two or more it adds "Moved
  most of the 4 tokens you watch", and until a price answers it is the
  count. A lone token is named once, in the head: no label by the window
  chips, and its row leaves out the change (2026-12-09). Watch a token leads the
  list, named Tokens (2026-12-24; it ended it); a price is never cut.

### Settings
Where you set things up and look them up; Home is what is happening. It is a
row at the foot of Home's list, and all of it happens in that chat (owner, 2026-12-23: "they
need to be embedded not some separate world of a page you go to"). "What do you
want to change?", then five lines on one plate: You, Security, Privacy, Data,
App. A line you tap becomes your reply and what it holds stands under it; a tap
on an earlier reply, Back, or a swipe right, goes back a step. A switch changes in place, a
choice is the next question, and what you type goes in the field at the foot.
Not backed up, that is said first, "Your account isn't backed up" with "Back up"
as your reply, and the five lines follow.

What each says and holds:
- **You** is your photo and name, the one place both are set. The name greets you
  when the app opens; Settings wears the photo.
- **Security** says "Backed up" in green or "Not backed up" in amber, only as it
  last found, and "Check backup" before that. Inside, Casberi says which, with the
  fix as your reply; then the co-signer and Export keys. Who signs is a line only
  when it is not this device. A key itself shows on its own covered screen.
- **Privacy** says Tor's state, and holds Hide previews, Nodes and Who sees what,
  a sheet over the chat.
- **Data** says where your things live, "This iPhone" or "Syncs with iCloud", never
  a count, and holds iCloud sync, Export, Import and Delete, which asks what, says
  what goes and what stays, then asks once more. Who could read the iCloud copy
  is on the website's privacy page, not here: a line about encryption keys
  explains nothing to someone turning a switch.
- **App** says the version and build, and holds the language, notifications, theme,
  support and Licenses, a sheet over the chat. There is no About step
  (2026-12-23): it held two doors and the version the plate already says.

What left it (owner, 2026-12-23: "as minimal as possible"): Your accounts, since
Move lists every account and copies its address; "How your accounts work", now one
line at the head of each open card in Move (what stays private inside, and that
a payout shows its address and amount, not who sent it); Following and the Safes you sign for,
now under Add's Wallets; Linked accounts, Add's Linked; Hide balances, which a
tap on the balance does. "Privacy and data" was tried as one line and split:
it "sounds like we can't decide".

### Your account
Casberi's own self-custody account: a Safe on Base, Ethereum and Robinhood,
signed by this phone's key with a recovery key and an optional co-signer.
- Anyone with no account gets one, following or adding wallets included
- **First run:** the cover plays the reel itself (2026-12-22, owner, of the
  story drawn in the app: "terrible", "i wanted it to be like the social reel";
  English only, his call), cut for the app to twelve seconds with no sound, in three beats: "Casberi Wallet
  links accounts, shows balances and moves money privately." over the money-app
  bubbles, then Home, then the private accounts, a send to Privacy Pools and the
  moves (it ended on that send, eight seconds in, until the owner ruled the
  ending "doesn't show much"). Under Reduce Motion or a demo it is the
  still cover: "Keep it moving privately." over the bubbles, each with a line
  from its app, then Home's "Make private" line. It lifts by
  itself, or on a tap, into one thread (2026-12-21, it was two pages of
  headlines): "Casberi Wallet links accounts, shows balances and moves money
  privately.", the film's own sentence, a bubble said by Casberi with its mark
  beside it (until 2026-12-22 evening "Your money is scattered across apps and
  your crypto moves in public." stood over it; the owner dropped that line from
  the reel, and the film now plays right before this page)
  (2026-12-22; the row of app faces between them is gone). The account is made
  under them, once, and backed up to iCloud Keychain; while it is made Casberi
  is typing, three dots in a bubble. "Your account is ready."
  arrives next with its two sides: Public ("Get paid. Spend it.") and Private
  ("Keep it. Nobody sees it."). The reply is Add money, which opens Move on
  Receive, with Later under it, as Home's asks are answered.
- The first run asks for no backup key (recovery trusts Apple) and offers no
  co-signer (Security does). Round-ups start on only where nothing was here yet.
- This phone's own account comes back by itself after a reinstall. A recovery
  saved from another phone is never made over, and Home says "Restore account".
- Private money through Privacy Pools, Railgun, Aztec and Tacit.
- Security review (2026-12-18): money and keys ask Face ID wherever it is
  set up, the passcode only on a phone without it; a pairing that arrives
  by link always waits for Pair; the phone never co-signs a Safe
  transaction that pays a gas refund; a page in Casberi's browser never
  calls the account itself. Why: a watched passcode or a tapped link must
  not be enough to move money. A phone whose account keys have no Face ID
  on them (none was set up when it was made) asks the passcode for each
  send. On a phone that already held the account, "Move here" by the
  recovery key opens 48 hours after it is first asked; a new phone moves at
  once. Why: a thief with the passcode can reset Face ID and reach "Move
  here"; the wait gives the owner time to act from another device.
  After the set of enrolled faces changes, private money, key reveals and
  the recovery key wait the same 48 hours, then trust the new set. Why: a
  passcode holder can add their own face, and every Face ID after is theirs.
  Both waits count by Ethereum's latest block, read from Casberi's own nodes
  and never one typed into Settings, and Delete access leaves the faces this
  phone knew. Why: the same person could set the clock ahead, or empty the
  keys and be the first face known. With no answer from the network the wait
  holds.
- Privacy pass (2026-12-18): nothing that
  names an address is read around Tor (a host that refuses Tor simply has no
  answer, so a few long-tail DEX prices may be missing); each transaction's
  receipt, and each wallet's prices, ride their own circuit. Why: one
  provider or exit seeing both sides is the link private money exists to
  break. Bitrefill and Gnosis Chain still go direct after you act there.
- One question to a route, and no lists: a name, a deposit's label, a
  one-time address and each wallet's reads by id are asked on routes of
  their own, and Morpho and 0xBow are never handed several of yours at once.
  A contract watch names every contract Casberi can hold money in, held or
  not. A pasted link to an account or a transaction keeps its address as its
  name, since reading its title would show that site which one you look at.
  A private send's refund goes to an address nobody was given. Why: a list,
  or two things asked from one place, says they are one person's.
- **The fee on the page sets a ceiling on what a private move pays**: three
  times it at Privacy Pools, since gas moves while the proof is made, and a
  fifth more at Tacit. Past that it stops, nothing sent. Why: the one who
  names the fee is the one who is paid it.
- **A name that draws as another is no name to pay.** Letters in another
  style, invisible marks, and names spelled wholly in letters that look
  Latin never resolve. A few honest names go with them. Why: a payment to
  the wrong one never comes back.
- Fable review (2026-12-19): taking Face ID away waits 48 hours like
  adding a face; Shortcuts and Siri reach what Spotlight may hold, never
  wallet rows; a page connected as your co-signer can never call your Safe.
  Why: each was a way round the Face ID the person relies on.
- Money leaves Railgun or Tacit to your account, or to any address or name
  you type (2026-12-14). Tacit pays the address itself; your account never
  claims for someone else, which would tie the two together. The "new
  address of yours" choice (2026-12-10) is gone: it made one address per
  exit that Move could not spend from; one already made keeps its key in
  Export keys. Move warns when an exit's amount or timing matches a deposit.
- A one-time Receive address moves more than ETH and USDC. DAI, USDT,
  WBTC or WETH paid to it on Ethereum, $10 worth or more, goes into Railgun,
  its gas paid from your private ETH. The list is the dollars and wrapped
  coins people are paid in, and it is short because a node cannot list what
  an address holds: each token is a question asked of every address. LINK,
  UNI and AAVE left it; an address already seen holding one still moves it,
  so nothing that arrived is left behind. Any other token paid there is not
  moved. What a private swap inside Railgun buys is its own list.
- Railgun never pays your own one-time Receive address (2026-12-15): what
  reaches it goes into Privacy Pools, which does not take Railgun's money.
  Send leaves Railgun out of From for it, and the send itself refuses.
- Money moved into Railgun says what Railgun's screening says of it
  (2026-12-11): waiting rows count to the shield's block plus Railgun's own
  wait, change from a move of yours waiting on its proof says "Being
  checked" with no clock, and a shield the screening refused says "Not
  approved" in red. Both a waiting and a refused shield offer Take it back,
  which returns it whole to your account (Railgun's unshield-to-origin: your
  account signs Railgun's ownership message, then sends the return). The
  Railgun engine carries Railgun's unreleased sync fix (engine MR !21) until
  a release has it.
- Your Privacy Pools account on Ethereum is the private key 0xBow's keystore
  has registered, whichever key iCloud Keychain brings later. Why: the oldest
  key on the phone was taken for it, so an older one arriving from another
  device stopped every deposit.
- Privacy Pools holds ETH, USDC and USDT, each earning on Aave through
  0xBow's yield pools; USDT on Ethereum only (2026-12-06). For those three,
  Send offers Privacy Pools beside Railgun and you pick. Sends to Base or
  Robinhood and zk.money tags stay ETH and USDC.
- What private money has earned stands beside its rate (2026-12-18, spec
  2026-12-14 item 13): "3.8% on Aave · earned 1.37 USDC", in the token.
  It is 0xBow's own figure (the SDK's `earned.compute`), never Casberi's:
  0xBow fixed it twice in December. When the SDK says it is unsure, when its
  own bound would show at the shown precision, or when it rounds to zero,
  nothing shows: no zero, no dash. Interest only; still no basis or P&L.
- Privacy Pools swaps inside the pool (2026-12-14): private ETH, USDC or USDT
  for another of the three, from Swap's From list or the token's page. 0xBow's
  relayer does it in one transaction and your account never appears. The
  price is LI.FI's, the one exchange 0xBow's swap contract allows; it is asked
  through Tor only and told the two tokens and the amount. The page says what
  you get, the least you can get (0.5% under; below it nothing is swapped),
  the relayer's fee and what LI.FI and the price keep against DeFiLlama's,
  and that the swapped money waits for 0xBow's approval again, as any new
  deposit. What the exchange does not use goes to the relayer, so the engine
  asks for little more than the swap needs (0.3%, 0.1% between dollars).
- Earn's page lists Privacy Pools under Private, a row a token at its
  Aave rate inside the pool with what 0xBow's SDK says it earned, as Aave
  and Tacit are listed: a place that earns and has no card would leave its
  earnings out of Earn's figure, which the month's Earned counts. A token
  with no yield pool earns nothing and is not listed.
- Privacy Pools points are on Earn (since 0xBow's launch on 2026-12-25):
  money held there earns a point a dollar a day, times an early-rate
  multiplier, besides Aave's interest. Earn's Privacy Pools card says "Plus
  points" when you deposit and "About N points" under Withdraw. The figure is
  0xBow's own formula (its SDK's `computePoints`), worked out on the phone from
  your notes and the epochs 0xBow publishes for everyone, so no request says
  what you hold. It says "About" because 0xBow calls it an estimate that can't
  be claimed yet; nothing offers a claim. A spent note whose spend time the
  engine can't tell counts nothing, so the figure is never above 0xBow's. Make
  private's matrix keeps its rate alone: "plus points" does not fit a cell.
- How hidden a Privacy Pools move is, is counted on the phone (2026-12-17,
  after Ambire's reference app): every public v2 deposit is read from
  Routescan through Tor and kept, and 0xBow is never asked, since asking
  would tell it which pool you look at. Send says "Hidden among N deposits":
  other people's deposits of at least that much in 90 days, never your own.
  One amber line, worst first, says what a send gives away, with its fix
  when an amount mends it: an amount only you deposited ("Send 0.01 ETH
  instead"), part of it back to the address that deposited ("Send all of
  it", offered only while no deposit has been sent from), the rest of a deposit
  you already sent from back to that address, or the last of one to anyone,
  since the sends then add up to it (no amount mends either, so neither offers
  one), a deposit under a day old (what a send left is not a new one), fewer than five deposits covering it.
  Move in's quick amounts are 25%, 50% and Max, as on every amount page, and
  it says when nobody else deposited about as much, with a round amount many
  others did ("Use 0.1 ETH"). It advises, never blocks. A deposit still being
  checked can already be taken back (On its way).
- A Railgun send to 0zk addresses pays up to three people in one proof
  (2026-12-11), as Aztec's Add another does: each kept payment stands as
  its own To in Send's well, with its ×, and "You have" counts what is
  already spoken for. A circuit carries five outputs: the people, the
  change and the broadcaster's fee.
- An address no name in your book stands for has a Name · Save line under
  Send's well before it goes (2026-12-11), as Railgun's and Aztec's pages
  have; Done's "Name …" row stays for one sent before.
- A Privacy Pools fee quote names no address, yours or the payee's
  (2026-12-08, ETHBEAT's finding): the relayer's fee is the same for any.
  The payee is named once, by the quote the send itself commits to.
- A send from Privacy Pools whose sending fee is over half of the amount is
  not offered: the foot says "Fee is over half of it" where the hold would
  be, and the field adds the least that goes. Refused only after the proof,
  it cost minutes and blamed the quote.
- Aztec apps do not connect to your Aztec account (2026-12-06): an Aztec
  app's link opens as any link does, and nothing stands in Linked for one.
  Authorizations given to an app before stay in Risks, with Revoke, until used.
- A first Aztec payment to an address is sent and said (2026-12-11): Aztec
  v6 marks that the address was contacted, not by whom or for how much, and
  has no private first contact for a stranger's wallet yet, so Send reads
  "A first payment shows they were paid, not by whom or how much"
  until this phone has paid it.
  Every Aztec transaction is padded to shared counts with Aztec's default
  expiry; a deposit waiting to be claimed asks iOS for time while Casberi is
  shut.
- A Tacit deposit is written down as it leaves and followed for two days,
  whatever happens to Casberi in between; one Tacit's leader has lost is
  handed over again from what the phone kept (2026-12-15).
- A Railgun move Ethereum took and has not shown is said as that ("Sent, not
  yet seen") and followed until the chain answers, as a public send is
  (2026-12-15), never called done.
- Nothing moving in or out of Aztec is lost when Casberi closes mid-move
  (2026-12-15): what a claim needs is kept before the money is sent, and a
  move whose receipt was never read is found again on Ethereum.
- A move into Aztec that Shield refuses from this iPhone (its day's limit
  used, or its key tied to another Aztec account) goes on through your
  co-signer when Shield scores it, as a move out does. With none, it says why.
- Send from Aztec waits for gas that is on its way ("Ready in a few
  minutes"), and adding gas is never shown as a sent payment (2026-12-15).
- A payment out of Aztec to an Ethereum address is claimed unlinked
  (2026-12-11, item 51): releasing it shows where it goes and who paid the
  fee, so a one-time address pays the fee, its gas your private ETH, and what
  is left goes back to Railgun. With no private ETH, Send says before it goes
  that the claim shows your public account; a claim never falls back after
  Send said it would not. To your own account it is claimed as before.
- There is no spending-limits setting.
- **Who sees what (2026-12-09, was What this app reaches)** groups every
  service by what it sees, read off the registry (`ReachExposure`): Refuse
  Tor (open, amber), See your IP, Through Tor and Your apps (one row an app),
  the last three folded to a name and a count. A row is one line: its name,
  and what it learns in grey. A tap opens what it does, its route, its hosts
  and its week; an app's row opens its page. No request map. Its one figure is
  how many can see your IP, the two sections that do added up (2026-12-15).
- **Backup and Export are two things (2026-12-08).** Backup is Apple's:
  iCloud Keychain brings every account back inside Casberi. Export is a key
  the person takes and holds, which works without Casberi or Apple. Export
  opens Export keys, one line per account saying what it hands over: Safe a
  private key (made new, added as an owner), Railgun its 24 words (another
  Railgun wallet imports them), Aztec its three keys. Privacy Pools says "In
  Casberi only" (0xBow's app makes its keys from a wallet's signature and
  takes no seed; its way out is a send) and Tacit "Opens with your
  co-signer". Every key is blurred until held. Account creation is unchanged.
- **Chain verification (Ethereum only):** the account's Ethereum reads
  (balance, nonce, code, storage, calls such as the Safe's owners) are proven
  against the beacon chain by Helios, a light client in the app, before they
  are used. The beacon host and the node asked for proofs are reached through
  Tor unless they are your own (Nodes, in Settings, takes a beacon node). A public
  node slow to prove is doubled by a second after 3 seconds, and the first
  checkpoint is used only where Sigma Prime or Attestant gives the same one
  (2026-12-15). Move keeps Helios synced while it is open on Ethereum. A read
  that cannot be proven reads from the node as before, and Nodes says "Not
  verified". Base and Robinhood are not verified: Base's light client trusts
  a16z's sequencer-commitment server and the sequencer's key, and nothing
  verifies Robinhood (Arbitrum Orbit). Two light clients, on purpose: Helios
  for the account's own reads (no proof server, works with your own nodes),
  and Kohaku's verified provider (Colibri) where it already checks private
  notes and holdings inside the privacy engine. The private check compares
  each Privacy Pools tree with the contract's current root at the block its
  logs end, near the proven head, so a node that holds back a deposit is
  caught; a node far behind is "not checked", never a match (2026-12-11,
  after Kohaku's audit found the same in its pools).
- **What the phone sends about you (2026-12-08):** Railgun's screening node
  is asked about your own notes, so it is reached through Tor, as its own
  entry. WalletConnect's SDK sends no analytics: both of its senders are
  switched off before it starts. Its relay is not through Tor, and Connect a
  wallet says so ("WalletConnect, not through Tor"), as Relay and Bitrefill do. Nymis, which is sent an address for the
  privacy scan, is reached through Tor, and only when you tap Scan: it never
  scans on its own (2026-12-08). Human Passport's page, and all it
  loads, goes through Tor on iPhone and iPad, or is not opened. Passport
  refuses Tor today, so the page says so and offers Copy link: opening it
  in your own browser, without Tor, is yours to choose. In Move a
  balance Helios could not prove says "not checked against Ethereum". A pasted address that imitates one you know shows both in full under To,
  the differing characters marked, with "Send to …49a2 instead". A private send
  to an Ethereum address (Privacy Pools, Railgun, Aztec, Tacit) warns the same
  way of a lookalike, a sanctioned address and a first send, from this phone
  alone: it never asks GoPlus or an explorer, which would name the recipient to
  a service moments before the money reaches them, so it cannot say "Reported
  as a scam". The least a swap returns is what Face ID named: if the price moved
  past it, nothing is signed and the page prices it again. Ready, the receipt stands on the foot, its torn edge just over the act. Every act that moves money is a
  well that fills as it is held ("Keep holding"); with Switch Control or VoiceOver it is
  two taps ("Tap again to send"). A move that failed says whether money moved: "Nothing was sent" until a
  network had it, and after that "It may have gone through: check Activity before trying again". A node or bundler that did not answer adds the one step: "Try again in a minute". A status, an error and a notification name the place and say what happened and what to do, never what runs under it (a broadcaster, a relayer, a proof, shielding) or the company behind it: nobody should have to know how a place works to read where their money is. The wait on the phone is "Preparing on this iPhone", what is paid to have a move sent is "Sending fee", and a refusal is the place's ("Privacy Pools is busy. Nothing sent. Retry in a minute."). Public nodes that turn a read away for their load are asked once more, then it says "Ethereum's public nodes are busy", never the node's own words, which name its plans and its website. A public send a bundler took and the chain has not shown says "Not seen yet · checking" on its receipt, never the stamp; it is kept and followed at every wallet pass, and told landed or failed while you are away, as a move that fails while you are away now is (2026-12-10). A row on Home whose check against
  Ethereum could not run says "Not checked against Ethereum", in grey. Balances on Base and Robinhood come from Zerion and Alchemy, said nowhere (2026-12-10, out of Risks: a wrong figure cannot spend what is not there); only a failed Ethereum proof is said inline. Home drops by your own send as it lands, with "After your send of $20 · checking" until the read shows it; the read wins. Robinhood asks Alchemy's bundler when Pimlico's does not answer. No profit or cost basis per token (ruled out 2026-12-09: it may make errors). Privacy Pools' review says how long it
  usually takes, from your own approvals or its usual range. A send
  refused for want of ETH on a network offers "Get ETH on <network>": a
  swap from another network that can pay its own fee, already filled in. A day on Activity says how many of its
  rows had no price; Home's "as of" line says when a read is out. Move's
  menu stands on the page's own colour, Home out of sight: the balance and the verbs are all there is to read. Bitrefill refuses every Tor exit, so
  a gift card order goes direct and its receipt says "Bitrefill, not through
  Tor".

### Linked
The catalogue: one A–Z list of every app and bank you can link, yours marked with
a check and the rest with a +. No balances or map; Home's figure carries the
money. Its search field also finds accounts, people, notes and things. A contact
with an app's name gets no second chip there: the app's stands, and the contact
keeps its row. Reached
from Add's Linked. Tapping an app
you have opens its page; one you don't opens its connect page. Every app's page
says in one line what it reads; a card app (MetaMask Card, Plasma One, ether.fi)
has no page of its own, so its Connect opens the Wallet's, saying it follows the
accounts added there.

**No categories on screen.** Everything Casberi links is money, so
Build, Social, Media, Life and Wallet name nothing a person looks for: no
filter, heading or search result says one. The code still sorts apps by them. In
search only your own name and Contacts have a heading, and they come last, so
no app or token reads as a contact.

**The count.** The catalogue, plus what the
Wallet integrates without a catalogue entry: the protocols it reads (Aave,
Morpho, Uniswap, Hyperliquid, Aerodrome, Spark), the protocols Move runs
through (Across, CoW, Relay, Safe, Railgun, Privacy Pools, Aztec, zk.money,
Olla, Nymis) and the apps Send cashes out to (Venmo, Cash App, Revolut, Zelle,
PayPal). Each list is data on the Wallet offer, and `catalog-sync.sh` pins it.

### Notes
Casberi does not take notes. A wallet is no place to write, and Apple Notes
does it better: the page you wrote on, voice notes, checklists, the sketch,
the scanner, the Notes widget, the New note button in Control Center and the
shortcut are all gone. What you say about your money is the one line on the
thing it is about, below.

**Notes you already wrote stay yours.** While you have any, Notes keeps its
row on Home's plate with how many, and its page lists them: Text · Voice ·
On things · Folders, opening on Text, or on Voice when recordings are all you
have. A note opens to be read, with Share at its foot; a voice note is its
player over its words. A long press still moves or deletes one, and a kept
list still ticks. Nothing locks a note any more: one you locked before still
opens with Face ID, Touch ID or the passcode, and Remove lock gives its words
back. Nothing there writes a new one, and the row goes
with your last note. Typed text never saves anywhere, and nothing handed in
from outside becomes a note: Casberi is not in the share menu, has no
shortcut that saves, and takes nothing dropped onto it.

**A note on a thing (owner, 2026-12-23).** A transaction, a contact and an app
each take one note, written in place on its own sheet or page: one line, "Add
a note" until you write it. It is a field on the thing, kept on this device,
never sent and never on the chain; it is not a memo. A token and your own account
follow the same way. While Notes has its page, it lists them
under one pick, On things (it was Transactions, People and Apps until later that
day: six picks made the bar scroll, and it holds four at most), a
bubble of yours with the thing's name under it, opening the thing. It stands
only while something has a note, before Folders, and Text lists them after the
notes written in Notes. Search finds a thing by its note: "plumber" finds the
payment. A token's note joins them when a token takes one. Folders stay
for the notes you wrote: a note on a thing is sorted by what it is on, and a
note of its own has only the folder you file it in.

### Things
Anything that lands (a payment, a payout, a charge, a note) opens as a sheet
with its own head, the words the app holds, and the doors to its source. Nothing
under a thing is a guess.

## Connecting apps

- **Every app has one account page:** what it is, the one way to connect, and
  its settings once connected. A connect lands you on the app's page.
- **Kinds of door:** a key you paste, a sign-in on the web (read-only), an OAuth
  flow, a file import, a system permission (Apple Wallet, Contacts).
- **A new app** is not done until its hosts are declared and it is on the
  website's catalogue.
- An app that cannot yet prove its reading says what it doesn't know, on its
  own page.

## Notifications and widgets

- **One switch, Notifications** (2026-12-19). Sent as Casberi finds them, one
  per app; no digest. Only what is addressed to you or needs you, never each
  arrival. Your own moves ending are said only while you are away.
  A public send, swap or crossing you leave keeps running in the background
  and says when it lands (2026-12-08).
- **Three widgets:** Wallet (the balance and Home's cards),
  Activity (today's, withheld under Hide balances), Watchlist, each a small tile made of Home's own pieces.

## iPad

The phone, scaled to the iPad (2026-12-05, user: "it needs to fit the
ipad"): the phone's shell laid out 620pt wide and scaled up, type, marks and
spacing together, to fill the screen less a 20pt margin a side (at most
1.6×; `PadPhoneColumn`). Sheets scale the same way (`padSheet`). No rail, no
pane, no card grid; Move is the one circle, pages push. Every phone rule
holds.

The Add thread is the same scaled column: a cover raised past the shell scales
itself.
What a page calls "this iPhone" is "this iPad" there, in every language (the
string catalog's own device variants).

## Not in Casberi

Declined or removed, and not coming back without a new decision:
- **An ask or answer from a model.** The on-device model reads (OCR,
  embeddings); no model answers in a shipping build (Private Cloud Compute
  waits on its entitlement, `AskModel.entitled`).
- **Every app that is not about money,** cut 2026-12-19 (identity and focus):
  social networks and mail (Telegram, X, Bluesky, Instagram, Threads,
  Snapchat, TikTok, Gmail, iCloud Mail), media (YouTube, Twitch, Podcasts,
  Steam, Pinterest, Photos, RSS, Substack, Bookmarks), life (Calendar,
  Reminders, Cal.com, Calendly, Todoist, Notion, Apple Journal, Day One,
  Obsidian, Fileverse, Files, Dropbox), build tools (GitHub, GitLab, Hugging
  Face, Linear, PostHog, Slack, Trello, Jira, Cloudflare, Sentry, Vercel,
  PagerDuty, npm, PyPI, AWS), NerdWallet (a news feed, not your money) and every keyed agent (ChatGPT, Claude, Claude
  Code, Gemini, Venice, OpenRouter, Grok, NEAR AI, Muse, your own model). The
  Day section went with Calendar and Reminders.
- **Writing notes** (the note page, voice notes, the sketch, the scanner, the
  Notes widget and the New note button): a wallet is no place to write. The
  one line on a transaction, a contact, an app or an account stays, and notes
  already written stay readable until you delete them.
- **Taking things in from outside.** Casberi is not offered when you share a
  link, words or a picture from another app, the "Save to Casberi" shortcut
  is gone, and a link, words or a file dropped onto the app is not taken: it
  kept them as reading and notes, and a wallet keeps neither. What came in
  that way before stays where it is.
- **Markets** (prices, alerts, market search) beyond the watchlist.
- **Devnets and testnets** (Frames, Vibenet, Hegotá, Altana, Logos, Aztec's
  testnet).
- **Lifestyle apps,** cut 2026-12-05: Apple Health, Strava, Garmin, Apple Music,
  Spotify, Duolingo, Kindle, Raindrop, Readwise; and Bankr, Radicle, Splits,
  ETH Validators. **Peer as an app** went too; Send's cash-out through Peer
  stays, and Peer trades keep their names in Activity.
- **A demo for users.** The demo is a testing and screenshot tool, and test
  builds draw no "Exit demo" over its pages. A shipped build still does, for
  an old install left in one.
- **Writing through a cookie session,** and a World ID seat (not buildable).
- **A Mac app,** for now.

## Open questions

1. **The private total on Home:** it shows only once the Private card is in front
   (ruled 2026-12-17). The goal above may ask for it.
