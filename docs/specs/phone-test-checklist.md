# Phone test checklist

Every way Casberi moves money, tried once on a real phone with a real account.
Written 2026-12-22 from the app's own list of actions that ask for Face ID.

**How it runs.** `scripts/phone-tests.sh --install` puts a debug build on the
phone over the app there: same account, keys and co-signer, private money on
Ethereum, iCloud sync off. Settings › App › **Tests** lists the tests
(`Shell/PhoneTests.swift`); no TestFlight or App Store build has them. Put the
App Store app back over it afterwards. Tap one and the real page opens filled
in: the token, the amount, who it goes to. You read the slip, hold, and use Face
ID (and your co-signer where it asks). Nothing in the list holds, signs or sends.
A move that fails marks its own row Failed with the reason; hold a row down to
mark it Passed, Failed or Not tried.

**Before we start**
- [ ] The Tests build, installed over your Casberi. Your account and money stay.
- [ ] Every row is filled with the least that goes through, read when the list opens (`Shell/PhoneTestLeast.swift`): $0.10 where the place allows it, else its minimum, or its fee and a dime. Fees follow Ethereum's gas, so the same row costs more in a dear week.
- [ ] Starfish is the dear one. On 2027-01-01 it took $3.05 in and $3.07 out, for every move; the week this list was written it took $0.25. Its rows close while that is over $1 and open again when it falls; taking back a link, and a stuck take-out, stay open.
- [ ] Privacy Pools takes no less than 0.004 ETH or $10.10 of USDC, and a claim link holds at least $5. That money stays yours: take the link back.
- [ ] Your co-signer's wallet to hand. Tests send to its address unless you paste another at the top of the list.
- [ ] Read every fee on the slip. If one looks silly for the amount, skip that test.

Amounts are small, and the money goes between your own places unless a line says
otherwise. A test passes when the money lands, the amount matches the slip, and
Home and Transactions both say so.

## 0. What the Tests list holds

Only what needs a person: a real bridge, a private place's own servers, a
co-signer. The list opens with one numbered run, in the order that needs the
least money at once (`PhoneTests.order`), and keeps the rest under "Not today".
By place:

1. **Your account:** 2 USDC to ETH on Base for the rows after it, a swap to Ethereum, a limit order (then cancel it), a send on Robinhood
2. **Starfish:** USDC in, a link, the link taken back, a send to a Starfish address, take out, a swap inside, TAC moved in, a stuck one sent through Ethereum
3. **Tide Pool:** ETH in, all of it back
4. **Tacit:** TAC in, back to public, to a Tacit address, a swap into private TAC, a farm joined and left
5. **Privacy Pools:** ETH in, ETH in from Base, a claim link, a send out, a swap inside, a send to Base, a zk.money tag
6. **Railgun** and **Aztec:** in, out, to a private address there; Railgun's swap and take-back too
7. **Earn:** the AZTEC Olla released, once it has
8. **Other people:** a payment app, a gift card

A way in is listed even where the nightly covers it, because the row under it
spends that money. Round-ups has no row: it goes with your next send.

**Run every night with pretend money instead, so not in the list**
(`scripts/money-forks-check.sh`, on private copies of Ethereum, Base and
Robinhood): send on each, swap, swap across networks, limit order, sweep, lend,
take back, stake AZTEC and ask it back, ETH and USDC into Privacy Pools, USDC
into Aztec, and a move into Railgun. It can't answer for Pimlico or a bridge.
**Rehearsed every night too, and still in the list:** every private move, in
Starfish, the Tide Pool, Tacit, Privacy Pools, Railgun and Aztec, held and
followed in the app with a stand-in for the place's servers. That says Casberi's
side works. Only a small real move says the place's does.
The self-test fails if any kind of transaction has no line in that run, or is not
named there as done by hand (`BYHAND`: in from Base, out to Base, a zk.money tag,
and claiming from Olla).
The same run then opens every test's page on the copies and checks the one no
move makes, the limit order, reaches a slip.
Last come Tacit's own moves on the copy of Ethereum: Starfish deposits from an
account in ETH, TAC, DAI and wstETH, its any-wallet address, a swap inside it in
all six pairs, and the Tide Pool in, given back and out (`ONLY=tacit` runs them
alone, no simulator). Claiming staked AZTEC waits about a day for Olla, so only
the list tests it.

**Opened every night on the real networks, nothing sent** (`scripts/money-dry-run.sh`):
every test in the list, with the test account and nobody holding. A page that
reaches a slip it could hold has had its quote, fee and route answered by the
real servers. It can't say the money lands.

**Made for real by the test account** (`scripts/money-real-run.sh`, started by
a person): sends, swaps, a lend, a limit order, Across, Privacy Pools, Aztec and
Railgun, in the order that reuses the same money. `--list` says what is left
and what it needs. A limit order it places stays open until it ends. Tide Pool
and Tacit's farm are signed by a test co-signer the run has on those rows alone
(`TestCoSigner`). Starfish is not in the run yet.

The test account (`0x23cd62DA9098cA5C53f28Fe5168d42f9eA5E529a`) is a throwaway
whose keys live in one simulator on the Mac, "Casberi Test Money". The app
holds by itself for that account alone, on a simulator alone.

## 1. Public account

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Send $0.10 USDC on Base to an address of yours | Hold | It lands on Base |
| [ ] | Send a little ETH on Ethereum to an address of yours | Hold | It lands on Ethereum |
| [ ] | Swap a little ETH to USDC on Base | Hold | You get at least the slip's figure |
| [ ] | Swap across networks | Hold | The bought token arrives on the other network |
| [ ] | Limit order, then cancel it | Hold twice | It shows open, then cancelled, and nothing moved |
| [ ] | Sweep small tokens | Hold | The small ones are gone, one token is left |

## 2. Tacit and Starfish

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Read Starfish | Co-signer signs | Its tokens show under Tacit |
| [ ] | Add a stablecoin (0.90 USDC) | Hold | It shows as DAI in Starfish |
| [ ] | Add 10 TAC of yours, then take it all out | Hold, twice | Starfish shows TAC, then it is back in your account less two fees |
| [ ] | Add a little ETH | Hold | It shows in Starfish |
| [ ] | Buy TAC or wstETH with ETH on the way in | Hold | The bought token shows in Starfish |
| [ ] | Send with a link (0.90 DAI), claim it on another device | Hold | Claimed; you are told |
| [ ] | Send with a link, take it back | Hold, then Take back | Back in Starfish, less the fee |
| [ ] | Send to another Starfish address | Hold | It lands there |
| [ ] | Take DAI out to your public account | Hold | DAI lands on Ethereum |
| [ ] | Move TAC to private | Hold | It shows as private TAC |
| [ ] | Send TAC back to public | Hold | TAC lands in your account |
| [ ] | Move TAC from Tacit to Starfish, both steps | Hold twice | It shows in Starfish |
| [ ] | Swap privately on Tacit | Hold | The bought token shows in Tacit |
| [ ] | Join a Tacit farm, then leave it | Hold twice | In, then out with what it earned |

Can't be tried on demand: **Send through Ethereum** (only offered on a move stuck
for hours) and **Get back from Starfish** (only offered on a deposit it refused).
Both passed in simulation.

## 3. Privacy Pools and Round-ups

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Move USDC in | Hold | It shows as waiting, then as ready |
| [ ] | Move ETH in | Hold | The same |
| [ ] | Send from Privacy Pools to an address of yours | Hold | It lands, and not from your account |
| [ ] | Send with a claim link, open it on another device | Hold | Claimed there; you are told |
| [ ] | Send with a claim link, take it back | Hold twice | The money is back |
| [ ] | Swap inside Privacy Pools | Hold | The bought token shows there |
| [ ] | Move Round-ups in (open Round-ups on Home; not in the Tests list) | Hold | The month's round-ups go to $0 and show as private |

## 4. Railgun

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Move a token in | Hold | It shows as waiting, then as ready |
| [ ] | Send to an address of yours | Hold | It lands |
| [ ] | Send to a Railgun address | Hold | It lands inside Railgun |
| [ ] | Swap inside Railgun | Hold | The bought token shows there |
| [ ] | Send back to your public account | Hold | It lands |

## 5. Aztec

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Move in through Shield | Co-signer signs | It shows as private on Aztec |
| [ ] | Send to another Aztec account | Hold | It lands |
| [ ] | Send out to Ethereum, then claim it | Hold twice | It lands on Ethereum |

Needs a co-signer with a high enough Human Passport score.

## 6. Earn

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Lend on Aave, then withdraw | Hold twice | In, then back |
| [ ] | Aave through Privacy Pools, then withdraw | Hold twice | In, then back |
| [ ] | Olla, then withdraw and claim | Hold | In, then back once Olla releases it |

## 7. Paying other people

These can't be undone, so each one needs a person or a purchase you really want.

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Send to a payment app handle (Venmo, Cash App…) | Hold | They get the dollars |
| [ ] | Start a payment app send, then cancel | Hold twice | The money comes back |
| [ ] | Pay a zk.money tag | Hold | They get it |
| [ ] | Buy a gift card | Hold | The code shows |
| [ ] | Buy crypto with a card or bank | You do it all in the seller's page | It lands in your account |

## 8. Keys and permissions

Not in the Tests list: open these from Settings. Last, and only if you want them: these change who can use your account.

| | Test | You | Passes when |
|---|---|---|---|
| [ ] | Check your recovery key | Face ID | It says it works |
| [ ] | Connect a site as your account, sign in, disconnect | Hold | Signed in, then gone |
| [ ] | Give a token permission, then revoke it | Hold twice | It leaves the Permissions list |
| [ ] | Require your co-signer, then stop requiring it | Hold and co-signer, twice | On, then off |

Left out on purpose: removing a key, and revealing a recovery phrase.

## 9. After every section

- [ ] Home's total moved by the fees and nothing else.
- [ ] Transactions names each move in plain words.
- [ ] No notice is left saying a finished move still needs you.
- [ ] Reinstall Casberi from the App Store when all is done.
