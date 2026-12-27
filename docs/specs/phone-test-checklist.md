# Phone test checklist

Every way Casberi moves money, tried once on a real phone with a real account.
Written 2026-12-22 from the app's own list of actions that ask for Face ID.

**How it runs.** Settings › App › **Tests** lists these tests, in every
TestFlight build and every debug one (`Shell/PhoneTests.swift`); a build for the
App Store has none of it. `scripts/phone-tests.sh` puts a debug build on the
phone instead: its private money is on Ethereum, not the test network, and its
iCloud sync is off. Tap one and the real page opens filled
in: the token, the amount, who it goes to. You read the slip, hold, and use Face
ID (and your co-signer where it asks). Nothing in the list holds, signs or sends.
A move that fails marks its own row Failed with the reason; hold a row down to
mark it Passed, Failed or Not tried.

**Before we start**
- [ ] A TestFlight build, or a debug one installed over your Casberi. Your account and money stay.
- [ ] Amounts are about $0.10 where the place allows it, and under $1 where its fee or its bridge needs more, except Privacy Pools, which takes no less than 0.004 ETH (about $6) or $10.10 of USDC; that money stays yours. A claim link there holds at least $5 of it: take it back. On Ethereum, about $5 of USDC and $20 of ETH, fees included; on Base, about $3 of each.
- [ ] Your co-signer's wallet to hand. Tests send to its address unless you paste another at the top of the list.
- [ ] Read every fee on the slip. If one looks silly for the amount, skip that test.

Amounts are small, and the money goes between your own places unless a line says
otherwise. A test passes when the money lands, the amount matches the slip, and
Home and Transactions both say so.

## 0. These 17 first

One way in and one way out of each place, with real money, for whenever the
owner wants to try them (2026-12-22: none is owed). The Tests list opens
with them, in this order, because each takes out what the one before put in:

1. Send 0.10 USDC on Base
2. Swap 0.00035 ETH to USDC on Ethereum
3. Limit order, 0.10 USDC to ETH, then cancel it
4. Starfish: add 0.90 USDC (twice, if it holds under about 1.20 DAI after), send 0.90 DAI with a link, take the link back, then take out 0.10 DAI
5. Tacit: make 1 TAC private, join a farm with 0.00007 ETH, leave it, then send 1 TAC back to public
6. Privacy Pools: move 0.0042 ETH in, then send 0.0004 ETH out
7. Railgun: move about $0.40 in, then send about $0.10 out
8. Aztec: move 0.30 USDC in, then send 0.10 USDC out

Everything below is the full list, for when one of these needs a closer look.

**Run every night with pretend money** (`scripts/money-forks-check.sh`, on private
copies of Ethereum and Base): send on Base, send on Ethereum, swap, sweep, lend,
take back, and USDC into Privacy Pools. It can't answer for Pimlico, a bridge or a private place's servers.
The same run then opens every test's page on the copies and checks that seven
more reach a slip: the limit order, Sweep, ETH and USDC into Privacy Pools,
Railgun in, Aztec in, Lend.
Last come Tacit's own moves on the copy of Ethereum: the Tide Pool in, given back
and out, Starfish's any-wallet address, and a swap inside Starfish in all six
pairs (`ONLY=tacit` runs them alone, no simulator). Making TAC private, a farm, a
private send and a link need Tacit's servers, so they stay on the phone.

**Opened every night on the real networks, nothing sent** (`scripts/money-dry-run.sh`):
every test in the list, with the test account and nobody holding. A page that
reaches a slip it could hold has had its quote, fee and route answered by the
real servers. It can't say the money lands.

**Sent for real before a ship** (`scripts/money-real-run.sh`): a dime on Base,
a lend and its take-back, by the test account: the real bundler and the
paymaster that takes the fee in USDC. First run 2026-12-23: sent in 48 seconds
for under a cent.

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
