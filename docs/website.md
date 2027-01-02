# Website rules — the long form

CLAUDE.md keeps one line per rule. This file keeps each rule in full, verbatim as it stood in CLAUDE.md.

## Moved from CLAUDE.md (2026-09-14)

Verbatim. CLAUDE.md now carries a one-line index entry for each, pointing here.

- RULE (user, 2026-07-08): every app added to the catalog ALSO lands on the website in the same session — (1) a tile in the hero marquee (`website/index.html`, the `.rain` div; continue the animation-delay sequence and keep `ai-more` last), (2) a `.mini-cell` in the `#catalog` section's matching shelf (rebuilt 2026-07-14 as packed shelf cards mirroring `AppsScreen.categories`; since 2026-10-26 a grid of category cards, largest first, each card's apps in the catalogue's order; ruling 2026-07-14: the website lists NO "Soon" apps — an offer the app can't connect simply isn't on the site), (3) an `.ai-<name>` brand background in `website/styles.css`. Then deploy: FIRST bump the `?v=` cache-busters on every page that links `styles.css`/`app.js` (index/features/docs) whenever those files changed — shipping new CSS/JS under an old `?v=` serves returning browsers yesterday's files against new markup (bare single-column catalog, invisible hero cards; paid for 2026-07-14). Then commit: since 2026-11-10 a push to main that touches `website/` publishes it to casberi.app through GitHub Pages (`.github/workflows/pages.yml`, which leaves out `mock-*.html` and any stray `.zip`), so the site changes only by a commit. The cPanel upload and the `~/Downloads/website-deploy.zip` rule (2026-07-14) are retired with the hosting. The domain is registered at Namecheap on BasicDNS (four A records to GitHub Pages, `www` CNAME to `casberi-app.github.io`, CAA for Let's Encrypt, DNSSEC on); `privacy@` is Namecheap email forwarding. Check the run with `gh run list --workflow pages.yml` — never leave the site trailing the app catalog.
- RULE (user, 2026-07-14): the app catalog, the website catalog, and the onboarding tiles stay in sync as ONE set, with **`BridgeCatalog.offers` (`Model/BridgeCatalog.swift`) the single source of truth**. Enforced by `scripts/catalog-sync.sh` (runs FIRST in `verify.sh`, exits non-zero on drift; pure static text check, no build needed — run it after any catalog/website/onboarding edit): (1) the website `#catalog` shelf lists EXACTLY the connectable offers, name-for-name — a connectable app missing from the site, OR a site tile that isn't a connectable offer (e.g. a removed app's leftover tile), fails; (2) the onboarding CONNECT rows are GONE (prd 96, 2026-07-16 — the connect screen died; connecting happens in the code-derived catalog); (3) the two DECORATIVE marquees — the website hero rain (`.rain`) and the onboarding rain (`IntroCover.marqueeApps`; it was `HowItWorksSheet.marqueeApps` until that sheet was deleted) — stay hand-curated SUBSETS (ruling 2026-07-14: NOT forced complete — the hero has never shown Photos/Wallet/etc.; omissions are reported as info only), but every name they list MUST resolve to a real offer so a rename/removal can't leave a dead tile (this caught a leftover Telegram hero tile + an "Apple Podcasts"/"Podcasts" label mismatch on 2026-07-14). A marquee tile's `alt`/name must equal the offer name exactly (`"Podcasts"`, not `"Apple Podcasts"`).
- RULE (user, 2026-07-08): website icons are ALWAYS inlined as base64 data URIs in `website/index.html` — NEVER hot-link an external `<img src="https://cdn.simpleicons.org/…">` (or any remote image host). External icon hotlinks intermittently render as blank slots when the CDN hiccups / is rate-limited / is ad-blocked. To add an icon: fetch it from `cdn.simpleicons.org/<name>/ffffff` (or wherever), then inline the bytes as `data:image/svg+xml;base64,…` (or PNG base64). Every `<img>` on the site must be self-contained; there should be zero remote image requests.

## The catalog is three named lists (2026-12-22)

- RULING (owner): the home page's `#catalog` has no category cards and no Wallet / Build / Social / Media names; the app is money only. It is three plain lists, **Links** (every connectable offer, a `.mini-cell`), **Moves through** and **Sends to** (`.also-cell`), and every app shows its tile AND its name, because an icon alone made people guess. Familiar names lead (Apple Wallet, Coinbase, Kraken…), not the catalogue's order. The docs page's "Every app, one line" is one list in the same order, with no category headings. `catalog-sync.sh` still gates the names; it never read the headings.

## The hero marquee is gone (2026-12-22)

- The `.rain` div of app tiles in `website/index.html` is removed. It had been hidden (`display: none`) since the film took the hero, and its 27 inlined tiles were 43% of the page's bytes. So a new app no longer needs a marquee tile on the website (rule of 2026-07-08, part 1): it needs its `#catalog` cell and its `.ai-<name>` background. The tap confetti takes its icons from the catalog. `catalog-sync.sh` no longer reads a website marquee.
- The home page is the hero, "What it works with." (the catalog) and the close. The eleven-row "What's inside." list is gone, and so is the three-block "What it does." that replaced it for an hour: the owner found neither useful beside the one-liner and the film. Under Links, one line says a bank or card the list doesn't name connects through SimpleFIN. A link shared anywhere shows `website/og-<date>.png` (1200×630); rename the file when it changes, so no service serves an old one.

## The docs are an index and short pages (2026-12-28)

- RULING (owner): direct voice, super clear, concise, and the technical details stay. Say what to press, in short sentences. Limits, fees, key types and contracts go in tables and one-line facts, never in paragraphs. No pictures: the words and tables cover the steps, and shots go stale with every redesign.
- RULING (owner): no Features beside How to use, because they are the same thing. One list, in the app's order and the app's names. Never "Move" alone as a heading, because nobody outside the app knows what it means: say Move money, and name Buy, Earn, Receive, Send, Swap and Make private.
- `website/docs.html` is the index. `website/guide/*.html` are the pages, edited by hand, with one sheet, `guide/guide.css`. After an edit, or a new page listed in the index, run `python3 scripts/website-docs-audit.py --write`: it writes every page's menu and its next and back links from the index, `website/llms-full.txt`, the questions' structured data and the version. `llms.txt` stays a hand-written summary.
- A page that moves money has a Fees table and a What others see table. A table stays a table on a phone: five columns or more scroll sideways, and none turns into stacked lines.
- The audit fails the pass when a copy differs, a page is missing from the index, a link or its #anchor doesn't land, or a retired word stands on any page or text file under `website/`. The words are `RETIRED` in the script, each with its reason: add one there when the app stops saying a word.
- The app list is in `guide/link.html` (`#every-app`), and `catalog-sync.sh` holds it to the catalog. The index sends the old one-page anchors (`docs.html#simplefin`) to the pages that took them.
- `website/source.html` is `casberi.app/source`, the short link to the repository. It is the one to print or post: if the repository moves, this page is the only thing to change.

- What the audit cannot do is say the docs are true. After a ruling that changes what a person sees, read the page.

## The claim page (2026-12-11)

- `website/claim.html` is where a Casberi claim link is claimed
  (`docs/specs/claim-links-spec.md`). Its script is `website/claim/claim.js`,
  built by `tools/claim-page/build.sh` from `tools/claim-page/claim.js` (the
  file to read) and viem from the privacy-pools engine's `node_modules`. The
  build writes the bundle's SHA-384 into the page's `integrity`.
- It reaches `ethereum-rpc.publicnode.com` and `base-rpc.publicnode.com` only,
  held by its own Content-Security-Policy; ENS names are on-chain only
  (`ccipRead: false`, so a `*.base.eth` name asks for the address instead).
- The page wears Casberi's look: the logo and Privacy Pools' tile rain as inlined base64 CSS backgrounds (CSP `img-src data:`, no font, so the system font), the rain off under reduced motion. A bare visit lands on a field to paste the whole link, a Claim button and a separate Get Casberi button.
- A USDC link (2026-12-18): the page reads the link address's USDC beside
  its ETH on the same node, and claims both, the USDC then the ETH its gas
  left; the line before Claim and the line after say both figures.
- Once a claim is done, the page offers a film of the app (a payment arriving, the four private places, a hold into Privacy Pools) and Get Casberi. The film is the page's own file and loads only when pressed (`preload="none"`, its poster inlined), so until then the page still talks to nothing but the node. The policy allows media from the site itself for it.
- No analytics, cookies or storage; the key leaves the address bar on load.
  `scripts/claim-links-selftest.sh` holds all of this.

## The home page says its one line, a part at a time (2026-12-23)

- RULING (owner): the page is the hero with a large film and no words over it, then **Links accounts.**, **Shows balances.** and **Moves money privately.**, then the close. This replaces "What it works with." as a heading; the three lists (Links, Moves through, Sends to) stay, every app with its tile and its name.
- **Shows balances** lists every account by name under the total, Apple Cash included, because the accounts are what the balance is. The rows must add up to the figure for All, Linked, Private and Public; `home.js` sums the rows, so change the figure in `index.html` with them.
- **Moves money privately** is the app's Make private thread on the left and the app's receipt on the right (see 2026-12-28 below; the list of five facts each place hides is gone). The answers are copied from `Model/PrivatePlaces.swift`; when it changes, change `F` in `home.js`. Live rates and fees are never quoted. Tacit is not in the thread: nothing written says what it hides.
- The page has its own `home.css` and `home.js`; `styles.css` is the docs page's. So an app added to the catalog needs its `.ai-<name>` in BOTH sheets, and a bump of both `?v=`. The font is `figtree-20261223.woff2`, served from the site.
- RULING (owner): every section fits the screen. On a wide window each one is exactly one screen tall, its type, icons and rows sized by the window's height (`svh`) as well as its width; Moves through and Sends to are a screen of their own. Check 1280×640, 1390×712, 1440×900 and 1920×1080 after changing one, with the receipt showing.
- Set the film column's width outright. Safari otherwise reserves the video's own width and squeezes the headline, which Chrome does not show.
- The film is `videos/story-91b-quiet.mp4` (poster `story-91-quiet.jpg`), rendered from `mockups/reel-styles/social/film-v91-quiet.html` (local only). Its music is Cypher, the dark track the owner approved for the reels (`score-v91-cypher.py`); the first v91 file carried the older bright band by mistake, and the file was renamed so no cache keeps that sound. It follows the page's own line: accounts, balances, moves, then private, and ends on the wordmark, lit to the last frame so the loop turns on the name. The cut for social has the words on it (`film-v91.html`). Both are brisk: no hold in them outlasts what it shows. After the one full Make private, three more holds (Privacy Pools, Railgun, Tacit) end as their colour fills the receipt, so the run never rests on an empty page.

## Every card on the home page is dark (2026-12-28)

- RULING (owner): the home page takes the app's dark cards. No card on it has a colour of its own, because the app's no longer do. The places under **Moves money privately** are dark cards known by their logos. The receipt takes its place's colour as it prints (`HUE` in `home.js`, the values of `Design/HomePlaceBand.swift`) and the colour sinks in before the stamp lands. The balance is white, the four keys are one plate with the pressed one lifted, and every account is a dark card.
- The apps under **Links accounts** are dealt from the first one's place when the list comes on screen. The three lists stay, every app with its tile and its name: on a dark page the logos are the colour.
- RULING (owner): the right side of **Moves money privately** is the receipt and nothing else. The owner saw the list of what anyone can see (who paid, what you hold, who got it, how much, what you did, with its pink bars and its caption) and said the receipt belongs there, not that. It is the app's receipt: Make private, the token and the place, the amount, then From, To, Ready and Fee, with a torn foot. Touch Aztec, Privacy Pools or Railgun and it prints for that place: the paper takes the place's colour, the colour sinks in, and the Private stamp lands. There is no Send button. Ready and Fee are the place's own answers in `F`.
- A card you hold (an account under Shows balances, a place in Make private) is the app's own card grey, `--held`, the grey a list stands on in the app. The receipt and the keys' plate keep `--card`. When the app's card grey changes, change `--held`.
- RULING (owner): the film stays in the hero. For an hour the hero was the wallet itself (the balance, four cards and a key to hold, which spread Aztec's lime over the page) with the film at the foot; the owner saw it live and said it did not look good there. Do not put a drawn wallet in the hero again.

## The wordmark (2026-12-27)

- RULING (owner): the tentacle cursive wordmark heads every page and closes the home page at full width, in place of the big arm. Pink on black with its suckers at both sizes. The rules and the source are in `docs/brand.md` section 5.
