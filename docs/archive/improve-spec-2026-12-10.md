# Improve Casberi — the next pass (2026-12-10)

Four audits of the code on `main` (b4d53b7ba): reliability, privacy and
custody, speed, design and craft. Each finding cites the file; nothing
ruled, parked or already in `best-wallet-spec.md` is repeated. Ranked
by harm first, then by what a person feels. **Decide** marks a product
call that is yours.

Sizes: S an hour or two, M a day, L more.

## 1. Money in flight says the truth (fix first)

1. **A public send not yet seen on chain is stamped "Sent", then never
   followed.** `.pending` counts as finished (`MoveSentence.swift:10239`,
   `PrivateSendSteps.swift:240`); the 2-minute follow-up lives in the view
   and dies with it. Give pending its own slip ("Not seen yet ·
   checking"), save it like `PrivatePending`, settle it in the background
   pass, notify either way. M
2. **A swap or send that fails while you're away sends no notification;
   one that succeeds does.** `MoveSentence.swift:10353-10383` only calls
   `steps.fail`. Notify `.moveFailed` with `MoveFailure`'s words. S
3. **"Nothing was sent" can be said of a send still in a bundler's
   queue.** A refusal as "already known"/AA25 after 30 s is thrown as
   final (`YourAccountChain.swift:2136-2167`). Treat those as pending;
   `moved: .maybe` after `.sending`. S
4. **Home's balance drops a private place with no figure as $0, no
   word.** `FeedScreen+HomeHead.swift:681-704` (`usd ?? 0`); the widget
   already guards this. Keep its last figure, dated, or say "Not counted:
   Railgun · reading". S
5. **Private places keep old figures on Home with no date.** Railgun,
   Pools and Aztec stand on saved readings; only the public reading
   stamps the balance. Add `readAt` to `HomePlace`, date a stale line and
   the headline. S–M
6. **"After your send · checking" can subtract twice.** `before` is taken
   at landing, not at the tap (`OwnSendPendingStore.swift:18`); no timer
   ends it. S
7. **Aztec and Tacit records saved with `try?`.** The only record of an
   Aztec send or a payment in (`FreshReceive.swift:866-901`,
   `PrivateOnEthereum.swift:263`). `do/catch`, keep a pending copy, retry. S

## 2. Private reads that leak (privacy)

8. **Your fresh addresses and your Safe share one Tor exit.** The circuit
   key reads the first address in the request, which in a `balanceOf` is
   the token contract, not the owner (`TorRoute.swift:91-101`). Key on the
   owner from the calldata; add the self-test case. S
9. **Token icons and ENS avatars load outside Tor.** `RemoteImageLoader`
   uses `URLSession.shared`, `WalletFace` uses `AsyncImage`
   (`ShapedRows.swift:1568`, `WalletFace.swift:128`); the icon set
   fingerprints the portfolio, an avatar names the person. Route through
   `TorClient.session`; audit for `URLSession.shared` on a Tor host. S
10. **WalletConnect's socket and identity lookup go direct.** The audit's
    exception text is wrong about what it carries
    (`address-route-audit.py:24`). Give the socket the Tor proxy, as
    `AztecBrowser.swift:176` does; turn off AppKit's lookup. M
11. **Decide: approval reads on Optimism, Polygon and often Base go direct
    from your IP** (hosts refuse Tor), linking every followed wallet.
    Move them to Alchemy's Tor-reachable hosts, or skip and say "not
    read". M
12. **Decide: a Privacy Pools relay can be posted from your IP** when Tor
    is refused (`IngestSupport.swift:658`). Keep the direct fallback for
    the fee quote; for the relay itself, stop and ask, or fail. S
13. **Decide: warn when a private exit matches a deposit** (same amount,
    or soon after): one fact in Move with a suggested amount. M
14. **Decide: Aztec's Finish is claimed from your public account.** Extend
    item 4 of the best-wallet spec (fresh-address exits) to Aztec. M–L
15. Gas and price reads go direct at the same moment as Tor reads
    (`NetworkReach.swift:409-427`); route through Tor or add jitter. Fix
    the stale Nymis comment (`:841`). S

## 3. Yours (custody and fallbacks)

16. **Money at a fresh address can't be exported.** Add each funded
    fresh address to Export keys, blurred until held
    (`MoveSecurity.swift:164`). S–M
17. **A swap's minimum on Base and Robinhood rests on one unchecked
    node.** Compare the quote with the price the holdings read already
    has; warn or refuse past a threshold (`YourAccountChain+Swap.swift`). S–M
18. **What you rely on is missing three single operators:** Shield
    (Aztec), 0xBow's relayer, Tacit's servers. One KnownRisks line each,
    saying what still works without them. S
19. **The old device-only Privacy Pools seed has no reminder to move.**
    A Needs you row while it still holds money (`PrivacyPoolsKey.swift`). S

## 4. Posted (what needs you)

20. **A broken app never reaches Needs you on the phone.** The only signal
    is a ring on a door phone Home doesn't show (`TopDoors.swift:271`).
    Add a "Reconnect" row from `bridges.attention`. S
21. **TikTok and Instagram sessions die as "healthy".** A 200 with
    `status_code` 8 or `login_required` is read as OK
    (`BridgeHealth.swift:83`). Mark attention on refusal. S
22. **Swap's pinned pools are 7 nights stale** (nightly amber since
    12-03; WBTC/ETH, EUROC/USDC, PONS, CASHCAT missing; two dead). Refresh
    with `uniswap-v4-pools.py`; make 3 amber nights a red ship gate. S

## 5. Speed (Tor kept on every read)

Today, measured on the phone: total 10.1 s; holdings 9–10 s (find 6 s,
price 3–4 s); private places 5–10 s; proofs load 5–8 s.

23. **Price Robinhood's tokens while Zerion is still answering.** The
    unpriced rows are Alchemy's Robinhood arm; start it beside Zerion and
    price at once (`WalletIngest.swift:3530`). Holdings ~9.5 → ~6 s. M
24. **The private places share one cold price read, then Pools reads
    yield after it.** Run them together; keep the 30-minute price cache on
    disk (`MainnetPrices.swift:88`). Pools 7–10 → ~5 s cold, ~1 s warm. S
25. **Cap the private places like `lent`** (stand on the last reading,
    dated, past 5 s). The total stops waiting on engine start-up. S
26. **Start Tor at launch, not activation; poll 50 ms.**
    (`RootShell.swift:2129`, `TorClient.swift:307`). 0.4–1.2 s off every
    first read. S
27. **DeFiLlama builds a new circuit each launch** (random key order);
    reuse the wallet's own circuit. S
    *23–27 together: total ~10 → ~5.5–6 s (estimated; measure).*
28. **Proofs reload the circuits every time.** Memo the bytes in the
    page, hash once a launch, warm the page from `MoveWarm`. Load 5–8 s →
    ~0. M
29. **Move's first read waits for Uniswap's 860 KB list each cold launch**
    (memory-only cache, parsed on main). Keep it on disk; start balances
    beside it. S–M
30. **A swap quote is ~4 Tor round trips in a row.** Fold the impact probe
    into the same multicall; keep pool addresses and fixed fees on disk.
    ~4 → 2 rounds. M
31. **34 Alchemy requests per open:** batch both directions per chain,
    keep NFT collections on disk, start beside Zerion. ~15 fewer. M
32. Named wallets re-resolve ENS before each read; use the saved
    resolution and re-check beside it. S

## 6. Crafted (calm, polished, alive)

33. **Send and Swap show "Reading…" after 10 minutes away.** Draw the
    last reading at any age, dated, as Home does (`MoveWarm.swift:97`). M
34. **VoiceOver hears almost nothing that happens:** toasts, slip steps,
    landings. Announce in `flash()` and on each step. S
35. **"Add money" at $0 has no Receive.** Open Receive, or offer Buy and
    Receive (`WalletStartFigure.swift:52`). S
36. **The first read is a skeleton plus a spinner, saying "Loading…".**
    Drop the spinner; say "Connecting to Tor" / "Reading your accounts". S
37. **A failed read in Move is a dead end** ("Couldn't read Base", no
    Try again, two inks). Use `readFailedWords` everywhere, with Try
    again. S
38. **The hold buzzes success before anything happened**
    (`MoveDeck.swift:909`). A firm impact on the hold; success on the
    stamp. S
39. **Home's "doesn't match Ethereum" line can't be tapped.** Make it a
    door to the mismatched rows. S
40. **At large text the reason for a wait is cut** (Home's stamp lines,
    feed titles at AX sizes). Two lines; titles three at AX. S
41. **One verb, one shape:** "Add" drawn three ways; Copy behaving four
    ways on Receive (and buzzing twice); waiting worded four ways in
    Move. One of each. S–M
42. **"We/us" in shipped copy** (`BridgeHealth.swift:171` on every broken
    app, `ReconnectNotify.swift:38`, `AccountDetailSheet.swift:489`, three
    more). Name Casberi or drop the subject. S
43. **First run says Public before Private** (`MoveKeysWalk.swift:232`).
    Swap them. S
44. Apps search rows: build on `DSFeedRow` (money cut at large text,
    fainter second line). S

## Order

Week one: 1–7 and 20–22 (the truth about money and apps), 8–9 (the two
leaks), 33–38 (the craft a person meets daily). Then speed 23–27 as one
measured pass on the phone. The **Decide** items wait on you.
