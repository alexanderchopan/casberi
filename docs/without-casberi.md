# Without Casberi

Casberi runs no server, so it cannot hold your money hostage, and neither can its absence. If the app is gone, or you would rather use another wallet, each place your money sits opens without it. This page says how, one place at a time.

Every way out starts in the app: **Settings › Security › Export keys**. Export asks for Face ID (and, for Aztec, your co-signer), makes or reveals the key on this iPhone, and shows it once. The key itself is never sent; for your account, adding it as an owner is one transaction on each network.

*Not yet walked end to end on a real account (the best-wallet spec, check 6). Each step below is what the app's Export page tells you, read from `Casberi/Casberi/Screens/MoveExportKey.swift`.*

## Your account (Base, Ethereum, Robinhood)

Your account is a Safe smart account. The key on your iPhone lives in its Secure Enclave and cannot leave it, so Export **adds a new owner key** to the Safe on each network and shows you that key.

1. **Import it into any wallet** (MetaMask, Rabby, Rainbow…) as a private key. That wallet will show an empty address: the key owns your Safe, it holds nothing itself.
2. **Open app.safe.global with that wallet.** Your Safe, its address and your money are there on Base and Ethereum. Safe's app may not list Robinhood; there the key and your co-signer still own the Safe, and any tool that talks to a Safe reaches it.

If you set a co-signer, the Safe still asks for both keys, as it does in Casberi. Export can also **remove the key** again, network by network, which is one transaction each.

## Railgun

Your Railgun balance opens from **24 words**, a standard BIP-39 recovery phrase (two sets, if this iPhone opened a second Railgun wallet; import each).

1. **Import the words into a Railgun wallet** as a recovery phrase (Railway on desktop, or any wallet built on Railgun's engine).
2. The wallet reads Railgun's history again first. That takes a while; your balance appears when it finishes.

## Aztec

Your Aztec account is a Schnorr account, and Export reveals **its keys**.

1. **Import them into an Aztec wallet** as a Schnorr account: the secret key, the signing key, and salt 0.
2. The account, its address and its private balance are there.

## Privacy Pools and Tacit

Neither has a key to export: Privacy Pools (0xBow) takes no seed, and your Tacit account is opened by your co-signer. **The way out is a send**: withdraw to your account while the app still runs, and your account exports as above.

## What you do not need

- **No Casberi account, email or server.** There is none.
- **No recovery phrase for your account.** Recovery on a new iPhone is through iCloud Keychain; Export is for leaving the app, not for recovering it.
- **No permission from anyone.** Each step above is between you, the other wallet and the network.
