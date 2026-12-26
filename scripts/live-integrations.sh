#!/bin/zsh
# Casberi live-integrations heartbeat — KEYLESS host-liveness check.
#
# Verifies the third-party hosts the wallet / approval / Peer / prepare paths
# depend on still BEHAVE: the public RPCs still serve the fee + receipt methods,
# and Peer's orchestrators still emit fills on Base. This catches DEPENDENCY
# DRIFT — an endpoint moved, a method dropped, a contract migrated, a rate-limit
# tightened — the one failure class the deterministic verify.sh can't see
# (it never leaves the device).
#
# CONTRACT (read before editing):
#   * WARN-ONLY. Always exits 0. A red row is INFORMATION, not a build failure:
#     a transient third-party 500 must never fail a nightly. Read the table.
#   * ZERO Alchemy credits. Every request here is keyless — there is no key in
#     any URL. It deliberately hits the same public hosts the app chose to dodge
#     Alchemy's 10-block eth_getLogs cap (see WalletApprovals). The credit-
#     spending metadata / holdings / activity calls (alchemy_getTokenMetadata,
#     Portfolio) live in the IN-APP pre-release probes, never here — so this can
#     run nightly without touching the shared-key budget.
#   * No build, no sim, no computer-use — safe for scheduled/non-interactive runs.
#   * SCHEDULED since 2026-09-08: `scripts/nightly-live.sh` runs this
#     at 02:45 via `com.casberi.nightly-live` and writes one ledger row per night
#     to scripts/output/nightly-live.log, which verify.sh reads back and REPORTS.
#     Before that, every drift row here printed to a terminal nobody opened.
#
# Pairs with (does NOT replace): the heavy in-app end-to-end probes
# (-peerProbe / -approvalProbe / -prepareProbe) that land real things and DO
# spend Alchemy credits — run those by hand before cutting a build.
#
# Usage: scripts/live-integrations.sh
set -u

TIMEOUT=15
RED=0            # hard failures (unreachable / method rejected / contract silent)
AMBER=0          # soft flags (reachable but unexpectedly quiet)

hr()   { print -P "%F{240}────────────────────────────────────────────────────%f"; }
pass() { print -P "  %F{green}✓%f $1"; }
warn() { print -P "  %F{yellow}⚠%f $1"; (( AMBER++ )); }
fail() { print -P "  %F{red}✗%f $1"; (( RED++ )); }

# POST a JSON-RPC call; echo the raw response (empty on transport failure).
raw() { curl -s --max-time "$TIMEOUT" -X POST "$1" \
          -H 'Content-Type: application/json' --data "$2" 2>/dev/null; }

# One method → OK / ERROR:<msg> / UNREACHABLE / BAD.
rpc() {
  # A keyless host drops single requests in streaks of a few seconds
  # (rpc.mevblocker.io, measured 2026-10-12 and red on a different method
  # each night since); the app asks again or asks its second host, so one
  # dropped request is not drift. Three tries, three seconds apart.
  local resp try
  for try in 1 2 3; do
    resp=$(raw "$1" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"$2\",\"params\":$3}")
    [[ -n "$resp" ]] && break
    (( try < 3 )) && sleep 3
  done
  [[ -z "$resp" ]] && { echo "UNREACHABLE"; return; }
  [[ "$resp" == *'"result"'* ]] && { echo "OK"; return; }
  [[ "$resp" == *'"error"'* ]]  && { echo "ERROR:$(print -r -- "$resp" | sed -E 's/.*"message":"([^"]*)".*/\1/' | cut -c1-48)"; return; }
  echo "BAD"
}

# A neutral 0-value self-transfer estimates to 21000 on any chain without needing balance.
NEUTRAL='0x0000000000000000000000000000000000000001'
GASTX="[{\"from\":\"$NEUTRAL\",\"to\":\"$NEUTRAL\",\"value\":\"0x0\"}]"
ZEROTX='["0x0000000000000000000000000000000000000000000000000000000000000000"]'

# The prepare / approval fee+receipt methods, per keyless host (WalletApprovals + WalletPrepare).
check_rpc_host() {   # $1 label  $2 host
  local g p r
  g=$(rpc "$2" eth_gasPrice '[]')
  p=$(rpc "$2" eth_estimateGas "$GASTX")
  r=$(rpc "$2" eth_getTransactionReceipt "$ZEROTX")   # valid host answers null, not error
  if [[ "$g" == OK && "$p" == OK && "$r" == OK ]]; then
    pass "$1 — gasPrice / estimateGas / getTransactionReceipt"
  else
    fail "$1 — gasPrice:$g  estimateGas:$p  getReceipt:$r"
  fi
}

print -P "%F{cyan}Casberi live-integrations heartbeat%f  ($(date '+%Y-%m-%d %H:%M'))  — keyless, warn-only"
hr
print -P "%BPrepare / approval RPC hosts%b  (fee + receipt methods)"
check_rpc_host "eth-mainnet · mevblocker"  "https://rpc.mevblocker.io"
check_rpc_host "eth-mainnet · tenderly"    "https://gateway.tenderly.co/public/mainnet"
check_rpc_host "base-mainnet"              "https://mainnet.base.org"
check_rpc_host "arb-mainnet"               "https://arb1.arbitrum.io/rpc"
check_rpc_host "opt-mainnet"               "https://mainnet.optimism.io"
check_rpc_host "matic-mainnet · tenderly"  "https://gateway.tenderly.co/public/polygon"

hr
print -P "%BPeer%b  (IntentFulfilled fills still emitting on Base)"
# Orchestrators + topic from PeerBridge — if these drift, the whole seat goes silent.
# Logs come off publicnode (~10k blocks back): `mainnet.base.org` refuses every
# getLogs since October 2026, and Tenderly caps a call at 1,000 blocks.
BASE="https://base-rpc.publicnode.com"
FTOPIC="0xd50b3b21bc45b85ddfaec58dbf56fe9b88754d08f47dcf5143b63258a57ad944"
O1="0x88888883ed048ff0a415271b28b2f52d431810d0"
O2="0x888888359e981b5225ca48fbcdceff702fc3b888"
O3="0x014025fde093f8701d86e9f38e2c3a9b779cb5c7"
headhex=$(raw "$BASE" '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' \
            | sed -E 's/.*"result":"([^"]*)".*/\1/')
if [[ -z "$headhex" || "$headhex" != 0x* ]]; then
  fail "Peer — Base head unreadable (host down?)"
else
  fromhex=$(printf '0x%x' $(( $((headhex)) - 9000 )))   # ~5h window
  resp=$(raw "$BASE" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_getLogs\",\"params\":[{\"fromBlock\":\"$fromhex\",\"toBlock\":\"$headhex\",\"address\":[\"$O1\",\"$O2\",\"$O3\"],\"topics\":[\"$FTOPIC\"]}]}")
  if [[ "$resp" == *'"error"'* ]]; then
    fail "Peer — getLogs rejected: $(print -r -- "$resp" | sed -E 's/.*"message":"([^"]*)".*/\1/' | cut -c1-48)"
  else
    count=$(print -r -- "$resp" | grep -o '"transactionHash"' | wc -l | tr -d ' ')
    if (( count >= 1 )); then
      pass "Peer — $count fills in the last ~5h (orchestrators + topic live)"
    else
      warn "Peer — reachable but 0 fills in ~5h (unusually quiet; not proof of breakage)"
    fi
  fi
fi

hr
print -P "%BKeyless discovery APIs%b  (used across bridges — no key, no credits)"
http_ping() {   # $1 label  $2 url
  local code; code=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" \
    -H 'User-Agent: Casberi-heartbeat' "$2" 2>/dev/null)
  if [[ "$code" == 2* ]]; then pass "$1 ($code)"
  elif [[ -z "$code" || "$code" == 000 ]]; then fail "$1 (unreachable)"
  else fail "$1 (HTTP $code)"; fi
}
http_ping "Dexscreener"    "https://api.dexscreener.com/latest/dex/tokens/0x912CE59144191C1204E64559FE8253a0e49E6548"
http_ping "GeckoTerminal"  "https://api.geckoterminal.com/api/v2/networks/eth/trending_pools"
http_ping "Jupiter"        "https://lite-api.jup.ag/tokens/v2/search?query=SOL"
http_ping "Bluesky public" "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=bsky.app"
# Privacy Pools' deposits (2026-12-17): every v2 deposit, read from
# Routescan, behind "Hidden among N deposits" and Move in's amounts
# (PoolHistory). The ETH router has had deposits every day since October.
# (Blockscout until 2026-12-22, when it put a Cloudflare challenge up.) Ask as
# the app does (PoolHistory.retryDelays): three tries, 2 s then 5 s apart.
pplogs=""
for ppwait in 0 2 5; do
  sleep $ppwait
  pplogs=$(curl -s --max-time "$TIMEOUT" "https://api.routescan.io/v2/network/mainnet/evm/1/etherscan/api?module=logs&action=getLogs&fromBlock=26600000&toBlock=latest&address=0x77613d670bb9fd48a9898d0eac8ebf21b566f960&topic0=0x8bab6aed5a508937051a144e61d6e61336834a66aaee250a00613ae6f744c422&page=1&offset=1000" 2>/dev/null)
  [[ "$pplogs" == *'"transactionHash"'* ]] && break
done
if [[ "$pplogs" == *'"transactionHash"'* && "$pplogs" == *'"timeStamp"'* ]]; then pass "Privacy Pools — Routescan still lists the pool's deposits"
else warn "Privacy Pools — Routescan no longer lists router deposits: Move stops saying how hidden a send is (PoolHistory, PoolCover.parse)"; fi
# NEAR Intents' 1Click (2026-12-09): a round-up on another network asks it
# for a deposit address, keyless. Its token list must still name the
# account's three networks, or every such round-up waits.
ni=$(curl -s --max-time "$TIMEOUT" -H 'User-Agent: Casberi-heartbeat' "https://1click.chaindefuser.com/v0/tokens" 2>/dev/null)
missing=()
for want in 'nep141:eth.omft.near' 'nep141:base-0x833589fcd6edb6e08f4c7c32d4f71b54bda02913.omft.near' 'nep141:hood.omft.near'; do
  [[ "$ni" == *"\"$want\""* ]] || missing+=("$want")
done
if [[ -z "$ni" ]]; then warn "NEAR Intents 1Click (unreachable) — round-ups to another network wait"
elif (( ${#missing} )); then warn "NEAR Intents 1Click no longer lists ${missing[*]} — NearIntents.chainCode"
else pass "NEAR Intents 1Click (Ethereum, Base and Robinhood listed)"; fi
# Human Passport: every "Human Passport ›" door opens this one
# page (`HumanPassport.site`). A move shows as a redirect to another host.
hp=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time "$TIMEOUT" -H 'User-Agent: Casberi-heartbeat' "https://app.passport.xyz" 2>/dev/null)
case "$hp" in
  2*) pass "Human Passport (${hp%% *})" ;;
  3*) [[ "${hp#* }" == https://app.passport.xyz* ]] && pass "Human Passport (${hp%% *}, same host)" \
        || warn "Human Passport moved: ${hp#* } — change HumanPassport.site and NetworkReach" ;;
  *) warn "Human Passport (${hp:-unreachable}) — the doors open a dead page" ;;
esac

# YouTube (FeedFollowBridges) — the bridge whose every read is a SCRAPE or an
# undocumented feed, i.e. the one with no contract behind it at all. Three
# single points of failure, each asserted on its own because each fails
# silently and differently:
#
#   * the handle page's `<link rel="canonical" …/channel/UC…>` — how
#     `resolveYouTubeChannelID` learns which channel an @handle IS. This check
#     exists because reading the WRONG field here shipped: the resolver took
#     the first `"channelId"` in the page, which belongs to another channel
#     entirely (measured 2026-08-05, wrong for 3 of 3 handles), so following an
#     @handle followed a stranger — with real videos landing under that
#     stranger's real name, so nothing looked broken anywhere.
#   * `feeds/videos.xml?channel_id=…` still serving `<entry>` — the whole
#     bridge.
#   * `media:statistics views=` on an entry — the only per-video number any
#     feed this app follows carries. Nothing renders it since the in-app
#     moment bus was removed (2026-08-19); it is still parsed, and still
#     watched here, because it is the one number a YouTube row could ever
#     show and its disappearance would be silent.
#
# A 404 here is AMBER, not red, and that is measured rather than lenient:
# YouTube answers a client it has decided to throttle with a plain 404 (not a
# 429), so a nightly that goes red on one would cry wolf. The two readings are
# named in the row so a real removal isn't mistaken for a throttle.
YT_HANDLE='MrBeast'
ythtml=$(curl -s --max-time "$TIMEOUT" -A 'Mozilla/5.0 (compatible; Casberi/1.0; +https://casberi.app)' \
  "https://www.youtube.com/@$YT_HANDLE" 2>/dev/null)
YTID=$(print -r -- "$ythtml" | grep -o 'rel="canonical" href="https://www.youtube.com/channel/UC[A-Za-z0-9_-]\{22\}' | head -1 | grep -o 'UC[A-Za-z0-9_-]\{22\}')
if [[ -z "$ythtml" ]]; then
  fail "YouTube channel page @$YT_HANDLE (unreachable)"
elif [[ -z "$YTID" ]]; then
  fail "YouTube @$YT_HANDLE — no rel=canonical channel link: every @handle follow resolves to nothing"
else
  pass "YouTube @$YT_HANDLE — canonical channel link resolves ($YTID)"
  # The naive read the resolver used to make. Informational: it is EXPECTED to
  # disagree, and a row saying so is what keeps the fix from being quietly
  # reverted by someone who finds `"channelId"` and assumes it means this
  # channel.
  YTNAIVE=$(print -r -- "$ythtml" | grep -o '"channelId":"UC[A-Za-z0-9_-]\{22\}"' | head -1 | grep -o 'UC[A-Za-z0-9_-]\{22\}')
  if [[ -n "$YTNAIVE" && "$YTNAIVE" == "$YTID" ]]; then
    warn "YouTube — first \"channelId\" now AGREES with canonical ($YTNAIVE); the 2026-08-05 measurement may no longer hold"
  fi
  ytfeed=$(curl -s --max-time "$TIMEOUT" "https://www.youtube.com/feeds/videos.xml?channel_id=$YTID" 2>/dev/null)
  if [[ -z "$ytfeed" ]]; then
    fail "YouTube videos.xml $YTID (unreachable)"
  elif [[ "$ytfeed" != *'<entry>'* ]]; then
    warn "YouTube videos.xml $YTID — no <entry>: either the endpoint moved, or this host is being throttled (YouTube answers a throttled client 404, not 429)"
  elif [[ "$ytfeed" != *'media:statistics'* ]]; then
    warn "YouTube videos.xml $YTID — entries serve, but no \`media:statistics views\`: the view-doubling moment stops firing silently"
  else
    pass "YouTube videos.xml — entries + media:statistics views serve ($YTID)"
  fi
fi

# YouTube Shorts (YouTubeShorts) — the discriminator the Shorts tag rides.
# There is no field anywhere in videos.xml that says a video is a Short (the
# feed's media:content is a fixed 640x390 flash placeholder and its thumbnail a
# fixed 480x360, on every entry), so the only keyless read is what
# `/shorts/<id>` answers: 200 for a Short, 303 to /watch for a regular video —
# measured 4/4 on 2026-08-05. If that ever collapses to one status, every video
# reads as the same thing and the tag becomes noise rather than a filter.
yt_shorts_status() {   # $1 video id → status code, redirects NOT followed
  curl -s -o /dev/null -I --max-time "$TIMEOUT" \
    -A 'Mozilla/5.0 (compatible; Casberi/1.0; +https://casberi.app)' \
    -w '%{http_code}' "https://www.youtube.com/shorts/$1" 2>/dev/null
}
#
# Both samples are DERIVED, never pinned — a hardcoded video id goes red the
# day it is deleted and says nothing about the app. The channel's own Shorts
# tab names the Shorts; the regular video is the newest feed entry that ISN'T
# one of them. (The naive version of this — "first entry in the feed" — read
# amber on its very first run: MrBeast's newest upload was itself a Short, so
# the two samples were the same video.)
YTSHORTIDS=$(curl -s --max-time "$TIMEOUT" -A 'Mozilla/5.0 (compatible; Casberi/1.0; +https://casberi.app)' \
  "https://www.youtube.com/@$YT_HANDLE/shorts" 2>/dev/null \
  | grep -o '"videoId":"[A-Za-z0-9_-]\{11\}"' \
  | sed -E 's/.*:"([A-Za-z0-9_-]{11})"/\1/' | sort -u)
YTSHORT=$(print -r -- "$YTSHORTIDS" | head -1)
YTLONG=''
for cand in $(print -r -- "${ytfeed:-}" | grep -o '<yt:videoId>[A-Za-z0-9_-]\{11\}' | sed 's/.*>//'); do
  print -r -- "$YTSHORTIDS" | grep -qx "$cand" && continue
  YTLONG="$cand"; break
done
if [[ -z "$YTSHORT" || -z "$YTLONG" ]]; then
  warn "YouTube Shorts probe — couldn't sample one of each (short:${YTSHORT:-none} long:${YTLONG:-none}); check skipped"
else
  sc=$(yt_shorts_status "$YTSHORT"); lc=$(yt_shorts_status "$YTLONG")
  if [[ "$sc" == 200 && "$lc" == 30* ]]; then
    pass "YouTube Shorts probe — short=200, regular video=$lc (discriminator holds)"
  else
    warn "YouTube Shorts probe — short=$sc regular=$lc: /shorts/<id> no longer separates the two, every video would classify alike"
  fi
fi

# Telegram (FeedFollowBridges + TelegramChannel) — the SCRAPE with the
# weakest contract of anything in this file. YouTube at least serves a real
# feed document; `t.me/s/<channel>` is somebody's WEB PAGE, and every rule the
# parser follows is a class name or an attribute measured on 2026-08-23 rather
# than published anywhere. So this is the strongest block here: six assertions,
# each naming the silent failure it catches, because when any of these move the
# room does not break — it goes QUIET, which from outside is indistinguishable
# from a channel that stopped posting.
#
# @durov is the sample for the same reason MrBeast is YouTube's: it is the
# platform founder's own channel, so it is the last public channel on Telegram
# that will ever go away, and it posts often enough that an empty read means the
# read, not the channel.
TG_CHANNEL='durov'
TG_UA='Mozilla/5.0 (compatible; Casberi/1.0; +https://casberi.app)'
tgcode=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" -A "$TG_UA" \
  "https://t.me/s/$TG_CHANNEL" 2>/dev/null)
tghtml=$(curl -s --max-time "$TIMEOUT" -A "$TG_UA" "https://t.me/s/$TG_CHANNEL" 2>/dev/null)
if [[ -z "$tghtml" || "$tgcode" == 000 ]]; then
  fail "Telegram t.me/s/$TG_CHANNEL (unreachable)"
elif [[ "$tgcode" != 200 ]]; then
  # 1. A 302 on a channel that HAS a preview is the whole live half going dark:
  #    `parse` returns nil for a redirect body, so every followed channel would
  #    report itself as "not a channel" and no post would ever land again.
  fail "Telegram — t.me/s/$TG_CHANNEL answered http $tgcode, not 200: the web preview is the entire live read, and without it every followed channel goes silent"
else
  pass "Telegram — t.me/s/$TG_CHANNEL serves its web preview (http 200, ${#tghtml} bytes)"

  # 2. `data-post="<channel>/<id>"` is the ONLY stable identity on the page —
  #    not the DOM order, not the text — and it is what every `sourceRef` is
  #    built from. Lose it and `parsePost` drops every message: the page still
  #    200s, the channel still parses, and the room lands nothing.
  tgposts=$(print -r -- "$tghtml" | grep -o "data-post=\"$TG_CHANNEL/[0-9]\{1,\}\"" | wc -l | tr -d ' ')
  if (( tgposts >= 1 )); then
    pass "Telegram — $tgposts posts carry data-post=\"$TG_CHANNEL/<id>\" (the only per-post identity)"
  else
    fail "Telegram — no \`data-post=\"$TG_CHANNEL/<id>\"\` on the page: every post is dropped and the room lands nothing, with the channel still reading as reachable"
  fi

  # 3. The date. Asserted as a `datetime` ATTRIBUTE rather than as a `<time>`
  #    tag, and that distinction is a real measured bug: a video post opens with
  #    `<time class="message_video_duration">` carrying a clip's running time and
  #    NO datetime, so reading the first `<time>` blindly left 15 of 20 posts
  #    undated (@telegram, 2026-08-23) — and an undated post falls back to "now",
  #    filing a four-month-old broadcast as today's news. A row here that finds
  #    `<time>` but no `datetime=` is that bug arriving from their side.
  tgtimes=$(print -r -- "$tghtml" | grep -o '<time[^>]*datetime="[0-9]\{4\}-' | wc -l | tr -d ' ')
  if (( tgtimes >= 1 )); then
    pass "Telegram — $tgtimes <time> elements carry a datetime attribute (the parser's only date)"
  elif print -r -- "$tghtml" | grep -q '<time'; then
    fail "Telegram — <time> is present but NONE carries \`datetime\`: every post falls back to now, and months-old broadcasts file as today"
  else
    fail "Telegram — no <time> element at all: every post lands undated"
  fi

  # 4. The words. Without this container `parsePost` sees no text, and a post
  #    with no text, no photo and no video is DROPPED by design — so a rename
  #    here empties the room for every text-only channel while photo channels
  #    keep working, which reads as one channel being broken rather than a parse.
  if print -r -- "$tghtml" | grep -q 'tgme_widget_message_text'; then
    pass "Telegram — tgme_widget_message_text still wraps the post body"
  else
    fail "Telegram — no \`tgme_widget_message_text\`: posts land wordless and a text-only channel's rows are dropped entirely"
  fi

  # 5. The pictures, and the decoy. A real photograph is on `telesco.pe` and
  #    every emoji is a sprite on `telegram.org/img/emoji` — so the naive
  #    "first background-image" read files an emoji as the post's photograph.
  if print -r -- "$tghtml" | grep -qF "telesco.pe"; then
    pass "Telegram — photographs still come off telesco.pe"
  else
    warn "Telegram — no \`telesco.pe\` URL on the page: either this channel posted no pictures this week, or the media CDN moved and every photo post lands pictureless"
  fi
  # The anti-regression tell, mirroring the naive-`channelId` row above: the
  # emoji host exclusion (rule 5) is only worth its cost while the decoy is
  # really there. If Telegram ever stops serving sprite emoji, the exclusion is
  # guarding nothing and the measurement behind it should be re-taken before
  # anybody "simplifies" `isPhotograph` into a `contains`.
  if ! print -r -- "$tghtml" | grep -qF 'telegram.org/img/emoji'; then
    warn "Telegram — \`telegram.org/img/emoji\` has GONE from the page; the emoji-sprite exclusion in isPhotograph may now be guarding nothing (re-measure before removing it — it is what keeps an emoji from landing as a post's photograph)"
  fi

  # 6. The 302 DISCRIMINATOR — the one thing that lets an empty room explain
  #    itself. `/s/<name>` refusing to serve has three different causes and the
  #    landing page is the only place they are distinguishable: "subscribers" is
  #    a real channel with its preview switched off, "members" is a GROUP (which
  #    has no public preview and never will), and no counter at all is a name
  #    nobody has claimed. If those two words ever read alike, `standing(_:)`
  #    collapses to `.unknown` and the app can no longer tell somebody whether
  #    their name was wrong. @python is a group, and has been since 2013.
  #
  #    Redirects are deliberately NOT followed: it is the 302 itself that says
  #    "not a followable channel", and following it would answer 200 off the
  #    landing page and invert the test.
  TG_GROUP='python'
  tggroup=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" -A "$TG_UA" \
    "https://t.me/s/$TG_GROUP" 2>/dev/null)
  if [[ "$tggroup" != 30* ]]; then
    warn "Telegram — t.me/s/$TG_GROUP answered http $tggroup, not a redirect: a group now serves a /s/ preview, so 'not a channel' is no longer detectable by status alone"
  else
    tgextra_g=$(curl -s --max-time "$TIMEOUT" -A "$TG_UA" "https://t.me/$TG_GROUP" 2>/dev/null \
      | grep -o 'tgme_page_extra[^<]*' | head -1)
    tgextra_c=$(curl -s --max-time "$TIMEOUT" -A "$TG_UA" "https://t.me/$TG_CHANNEL" 2>/dev/null \
      | grep -o 'tgme_page_extra[^<]*' | head -1)
    if [[ -z "$tgextra_g" || -z "$tgextra_c" ]]; then
      fail "Telegram — no \`tgme_page_extra\` on a landing page: standing() reads .absent for every refused name, so a real channel with its preview off is reported as a typo"
    elif [[ "$tgextra_g" == *member* && "$tgextra_c" == *subscriber* ]]; then
      pass "Telegram — the 302 discriminator holds (group says \"members\", channel says \"subscribers\")"
    else
      fail "Telegram — the landing counters no longer separate a group from a channel (group:\"$(print -r -- "$tgextra_g" | cut -c17-48)\" channel:\"$(print -r -- "$tgextra_c" | cut -c17-48)\"); an empty room can no longer say why"
    fi
  fi
fi

# Morpho (MorphoDeFi) — POST GraphQL, so http_ping can't cover it. This sends
# the SAME field/enum shape the app's position + activity queries use against a
# neutral address, so schema drift (the class already caught once: market txs
# order by `Timestamp`, vault txs by `Time`) turns a row red before it turns
# the seat silent. Keyless by contract, like everything here.
MORPHO_Q='{"query":"{ marketPositions(first: 1, where: { userAddress_in: [\"0x000000000000000000000000000000000000dEaD\"], chainId_in: [1] }) { items { healthFactor state { collateralUsd supplyAssetsUsd borrowAssetsUsd } market { loanAsset { symbol } collateralAsset { symbol } morphoBlue { chain { id } } } } } vaultPositions(first: 1, where: { userAddress_in: [\"0x000000000000000000000000000000000000dEaD\"], chainId_in: [1] }) { items { state { assetsUsd } vault { name chain { id } asset { symbol } } } } marketTransactions(first: 1, orderBy: Timestamp, orderDirection: Desc, where: { chainId_in: [1] }) { items { txHash type data { __typename } } } vaultV1Transactions(first: 1, orderBy: Time, orderDirection: Desc, where: { chainId_in: [1] }) { items { txHash type assets } } }"}'
mresp=$(raw "https://blue-api.morpho.org/graphql" "$MORPHO_Q")
if [[ -z "$mresp" ]]; then
  fail "Morpho GraphQL (unreachable)"
elif [[ "$mresp" == *'"errors"'* ]]; then
  fail "Morpho GraphQL — schema drift: $(print -r -- "$mresp" | sed -E 's/.*"message":"([^"]*)".*/\1/' | cut -c1-64)"
elif [[ "$mresp" == *'"marketPositions"'* && "$mresp" == *'"vaultV1Transactions"'* ]]; then
  pass "Morpho GraphQL — position + activity query shapes serve"
else
  warn "Morpho GraphQL — reachable but unexpected body"
fi

hr
# Walletbeat — the bundled directory still matches what they publish.
#
# `Model/WalletbeatDirectory.swift` is a SNAPSHOT: 32 wallets' rating counts,
# generated at ship time because fetching every wallet's ~342KB report to draw a
# list is 11MB for a screen that must open instantly and offline. So the whole
# directory ages silently — Walletbeat re-rates a wallet, our row keeps drawing
# yesterday's counts under their name, and nothing on the device can tell.
#
# It is HERE and not in verify.sh because `--check` regathers from
# `walletbeat.eth.limo` — that pass is all-local and deterministic by
# contract. The generator's PURE half (`--self-test`) runs there instead.
#
# Amber, never red, and never a build failure: stale is a REGENERATE ERRAND for
# the next ship (docs/testflight-handoff.md), not a broken app — the snapshot in
# the tree is still Walletbeat's real judgment, just an older one.
#
# BOUNDED, unlike every curl row above. Those carry `--max-time`; this is a
# python walk of 32 documents with a 60s per-request timeout of its own, so a
# hung host could hold an unattended nightly for minutes. macOS ships no
# `timeout(1)` (verify-mac.sh's own lesson), so the watchdog is spelled out, and
# a signal death (> 128) is read as unreachable — which is what a hang means.
WB_OUT=$(mktemp)
"${0:h}/walletbeat-snapshot.py" --check >"$WB_OUT" 2>&1 &
WBPID=$!
( sleep 180; kill -9 $WBPID 2>/dev/null ) >/dev/null 2>&1 &
WBDOG=$!
wait $WBPID; WBRC=$?
kill $WBDOG 2>/dev/null
wb=$(<"$WB_OUT"); rm -f "$WB_OUT"
if (( WBRC > 128 )); then
  warn "Walletbeat snapshot — check timed out after 180s (their host is slow or hung); the bundled directory is unverified this run"
elif [[ "$wb" == *"walletbeat directory is current"* ]]; then
  pass "Walletbeat snapshot — the bundled directory matches what they publish today"
elif [[ "$wb" == *"STALE"* ]]; then
  # Split from the unreachable case on purpose. Stale is a fact about OUR tree
  # and is acted on; unreachable is a fact about THEIR host and is not, and a
  # single row for both would have somebody regenerating against a site that is
  # down (which `gather` refuses to do anyway — a partial snapshot would drop
  # wallets from the directory, reading as "Walletbeat doesn't rate it").
  warn "Walletbeat snapshot — STALE: their ratings moved since it was generated; run scripts/walletbeat-snapshot.py before the next ship"
else
  warn "Walletbeat snapshot — couldn't check (host or index unreachable): $(print -r -- "$wb" | tail -1 | cut -c1-80)"
fi

hr
# ---------------------------------------------------------------------------
# ETHBEAT — its documented, keyless API since 2026-12-15, when the
# site's own `/api/scaling/*` began to answer 410. Three single fields carry the
# whole room, and a rename to any of them empties it SILENTLY — a room with no chains and a room whose parse stopped
# matching render identically. Nothing else in this tree can see that.
# ---------------------------------------------------------------------------
print -P "%F{244}ETHBEAT — the keyless API the room rests on%f"
L2B=$(curl -s --max-time 30 "https://api.ethbeat.org/v1/projects?isArchived=false" 2>/dev/null)
if [[ -z "$L2B" ]]; then
  fail "ETHBEAT — the projects endpoint is unreachable"
else
  # 1. The list, read as the app reads it: entries with a layer. None and the
  #    directory reads as empty.
  n=$(print -r -- "$L2B" | python3 -c '
import json,sys
try: d=json.load(sys.stdin)
except Exception: print(-1); raise SystemExit
p=[v for v in d if v.get("layer") in ("layer2","layer3")] if isinstance(d,list) else []
print(len(p) or -1)' 2>/dev/null)
  if [[ "$n" == "-1" || -z "$n" ]]; then
    fail "ETHBEAT — no project with a \`layer\` in the list; the API's shape changed"
  elif (( n < 50 )); then
    warn "ETHBEAT — only $n projects (87 measured 2026-12-15); the walk may be truncating"
  else
    pass "ETHBEAT — $n projects in one keyless request"
  fi
  # 2. The stage, which is the one composite this feature is allowed to show.
  # 3. The five axes and their sentiment, which is the whole strip.
  shape=$(print -r -- "$L2B" | python3 -c '
import json,sys,collections
d=json.load(sys.stdin); p=[v for v in d if v.get("layer") in ("layer2","layer3")]
staged=sum(1 for v in p if v.get("stage"))
five=sum(1 for v in p if len(v.get("risks") or [])==5)
axes={r["name"] for v in p for r in (v.get("risks") or [])}
sent={r.get("sentiment") for v in p for r in (v.get("risks") or [])}
want={"Sequencer Failure","State Validation","Data Availability","Exit Window","Proposer Failure"}
print(staged, five, int(want <= axes), "|".join(sorted(s for s in sent if s not in ("good","warning","bad","neutral"))))' 2>/dev/null)
  staged=${shape%% *}; rest=${shape#* }; five=${rest%% *}; rest2=${rest#* }
  hasaxes=${rest2%% *}; oddsent=${rest2#* }
  if [[ "$staged" == "0" || -z "$staged" ]]; then
    fail "ETHBEAT — no project carries a \`stage\`; the ladder this room cites is gone"
  else
    pass "ETHBEAT — $staged projects still carry a stage"
  fi
  if [[ "$hasaxes" != "1" ]]; then
    fail "ETHBEAT — one of the five risk axes was renamed; the strip drops a cell silently"
  else
    pass "ETHBEAT — all five risk axes still named as the app matches them"
  fi
  if [[ "$five" != "$n" ]]; then
    # Not fatal: a project with fewer than five is still a real chain and still
    # lands. But the five-cell strip is drawn WITHOUT a coverage gate on the
    # measured fact that every project has five, so this is the day that gets
    # revisited (see the L2BEAT note).
    warn "ETHBEAT — $five of $n projects carry all five risks; the strip's no-gate assumption is weakening"
  else
    pass "ETHBEAT — every project still carries all five risks"
  fi
  if [[ -n "$oddsent" && "$oddsent" != " " ]]; then
    warn "ETHBEAT — unrecognised sentiment(s): $oddsent (they read as 'not read', never as good)"
  fi
  # 4. Is the BUNDLED snapshot still what L2BEAT publishes? Warn-only and here
  #    rather than in `verify.sh`, which is all-local by contract. A stale
  #    bundle is not a bug — it is exactly as current as the last ship, and the
  #    room says so — but it is the signal to regenerate before cutting a build.
  if python3 scripts/l2beat-snapshot.py --check >/dev/null 2>&1; then
    pass "ETHBEAT — the bundled directory still matches what they publish"
  else
    warn "ETHBEAT — the bundled directory is STALE; run scripts/l2beat-snapshot.py before shipping"
  fi
  # 5. The milestone door, joined on the REPO ID and not the slug — the ten
  #    divergent projects are why. OP Mainnet is one of them, so it is
  #    the right canary: if this 404s, the join has been flipped back.
  #    GitHub's raw host answers a passing 503 some nights, so a 5xx is asked
  #    again before it counts; a 404 is not retried.
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" --retry 3 --retry-delay 5 \
    "https://raw.githubusercontent.com/l2beat/l2beat/main/packages/config/src/projects/optimism/optimism.ts" 2>/dev/null)
  if [[ "$code" == "200" ]]; then
    pass "ETHBEAT — the milestone file resolves by repo id (optimism, whose slug is op-mainnet)"
  elif [[ "$code" == "404" ]]; then
    fail "ETHBEAT — the milestone file for OP Mainnet answered http 404; the repo layout moved"
  else
    fail "ETHBEAT — the milestone file for OP Mainnet answered http $code, retries included; GitHub may be down, or the layout moved"
  fi
fi

hr
# ── web3.bio ──────────────────────────────────────────────────────
# The resolver behind `ENS` since 2026-09-24, keyless. When it stops answering
# the app resolves NO names (the ensideas fallback went with the on-chain resolver) and goes
# QUIET for Base/Linea/Lens names — no row breaks, the linked rows simply never draw
# (the wallet-riding seats' shape). Pinned to a name whose ENS record cannot lapse quietly.
print -P "%Bweb3.bio%b  (keyless name lookup, api.web3.bio/ns)"
w3b=$(curl -s --max-time "$TIMEOUT" "https://api.web3.bio/ns/vitalik.eth" 2>/dev/null)
if [[ -z "$w3b" ]]; then
  warn "web3.bio — /ns/vitalik.eth did not answer; no name resolves, linked names go quiet"
elif [[ "$w3b" == \[* && "$w3b" == *'"platform":"ens"'* && "$w3b" == *'0xd8da6bf26964af9d7eed9e03e53415d37aa96045'* ]]; then
  pass "web3.bio — /ns answers an array with the ENS record at the measured address"
else
  fail "web3.bio — /ns/vitalik.eth answered in a shape the app does not parse: $(print -r -- "$w3b" | cut -c1-80)"
fi
# ENSv2: ENS's own integration name answers 0x2222… through the v2
# Universal Resolver and 0x1111… through an outdated one. web3.bio answered the
# old one from 2026-10-29, so ENS names resolve ON CHAIN now, and
# web3.bio keeps only gateway names (Basenames, Linea) and reverse names, which
# the chain verifies. Its stale answer is amber now; the chain's is red.
urt=$(curl -s --max-time "$TIMEOUT" "https://api.web3.bio/ns/ens/ur.integration-tests.eth" 2>/dev/null)
if [[ -z "$urt" ]]; then
  warn "web3.bio — ur.integration-tests.eth did not answer"
elif [[ "$urt" == *'0x2222222222222222222222222222222222222222'* ]]; then
  pass "web3.bio — resolves through ENSv2 (ur.integration-tests.eth → 0x2222…)"
else
  warn "web3.bio — still answers ur.integration-tests.eth with an outdated address; ENS names resolve on chain, so only its reverse names are affected"
fi
hr

# ── ENS on chain ─────────────────────────────────────────────────
# `ENS.resolve`'s own read: the Universal Resolver's resolve(dns, addr(namehash))
# for ur.integration-tests.eth, through the eth-mainnet hosts `WalletApprovals`
# asks. The calldata is `ENSName.Universal.calldata(for:)`'s, pinned in
# ens-selftest.sh.
print -P "%BENS Universal Resolver%b  (on chain, the eth-mainnet nodes)"
UR_DATA="0x9061b92300000000000000000000000000000000000000000000000000000000000000400000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000001a02757211696e746567726174696f6e2d7465737473036574680000000000000000000000000000000000000000000000000000000000000000000000000000243b3b57de0d568aa97357167ff455f59b93f8a4fd9e4d1c25c340fed31ea35cca22a2d86600000000000000000000000000000000000000000000000000000000"
ur_ok=0
for ur_host in https://rpc.mevblocker.io https://gateway.tenderly.co/public/mainnet; do
  ur=$(curl -s --max-time "$TIMEOUT" -H 'content-type: application/json' \
    -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_call\",\"params\":[{\"to\":\"0xeEeEEEeE14D718C2B47D9923Deab1335E144EeEe\",\"data\":\"$UR_DATA\"},\"latest\"]}" \
    "$ur_host" 2>/dev/null)
  if [[ "$ur" == *'2222222222222222222222222222222222222222"'* ]]; then
    pass "${ur_host#https://} — ur.integration-tests.eth → 0x2222…, ENSv2's answer"; ur_ok=1
  elif [[ -z "$ur" ]]; then
    warn "${ur_host#https://} — did not answer the Universal Resolver read"
  else
    fail "${ur_host#https://} — the Universal Resolver did not answer 0x2222…: $(print -r -- "$ur" | cut -c1-80)"; ur_ok=1
  fi
done
(( ur_ok )) || fail "ENS — no eth-mainnet node answered; no ENS name resolves"
hr

# ── ENS expiry (metadata.ens.domains) ─────────────────────────────
# Every expiry row reads this service. It stopped answering by NAME the day
# ENSv2 activated (400 "Invalid token id") and the rows went dateless with no
# error anywhere; the app keys it by labelhash since. Pinned to vitalik's
# labelhash, which `ens-selftest.sh` pins `ENSName.labelhash` to.
print -P "%BENS expiry%b  (keyless, metadata.ens.domains by labelhash)"
ensm=$(curl -s --max-time "$TIMEOUT" "https://metadata.ens.domains/mainnet/0x57f1887a8BF19b14fC0dF6Fd9B2acc9Af147eA85/0xaf2caa1c2ca1d027f1ac823b529d0a67cd144264b2789fa2ea4d63a67c7103cc" 2>/dev/null)
if [[ -z "$ensm" ]]; then
  warn "ENS metadata — did not answer; expiry rows keep their last reading"
elif [[ "$ensm" == *'"Expiration Date"'* ]]; then
  pass "ENS metadata — a labelhash answers with its Expiration Date"
else
  fail "ENS metadata — vitalik's labelhash answered without an Expiration Date: $(print -r -- "$ensm" | cut -c1-80)"
fi
hr

# ── ENS renewal (ETHRenewerV1) ────────────────────────────────────
# The renew card prices through `getRenewPrice(label, duration, USDC)` on
# ETHRenewerV1. ENS moved renewals once already (the v1 controller lost
# its seat and every prepared transaction reverted after gas). A revert or a
# zero here means the card's next quote is gone, and its door falls back to
# ENS's own app. vitalik.eth is unmigrated, so the renewer is the contract that
# renews it; the calldata is `ens-renew-selftest.sh`'s viem vector.
print -P "%BENS renewal%b  (keyless, ETHRenewerV1 price in USDC)"
ensr=$(curl -s --max-time "$TIMEOUT" -X POST "https://ethereum-rpc.publicnode.com" \
  -H 'content-type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"eth_call","params":[{"to":"0x56c447F308F463A01121C41E72b0E7e7557fCb68","data":"0xddf0effc00000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000001e13380000000000000000000000000a0b86991c6218b36c1d19d4a2e9eb0ce3606eb480000000000000000000000000000000000000000000000000000000000000007766974616c696b00000000000000000000000000000000000000000000000000"},"latest"]}' 2>/dev/null)
if [[ -z "$ensr" ]]; then
  warn "ENS renewal — the mainnet host did not answer"
elif [[ "$ensr" =~ '"result":"0x0{40,}[1-9a-f][0-9a-f]*"' ]]; then
  pass "ENS renewal — ETHRenewerV1 prices a year of vitalik.eth in USDC"
else
  fail "ENS renewal — ETHRenewerV1 did not price vitalik.eth in USDC: $(print -r -- "$ensr" | cut -c1-120)"
fi
hr

# ── Wei / Gwei name services ─────────────────────────────────────
# The drift class `wei-names-selftest.sh` structurally cannot see: that harness
# proves the ENCODING is right against fixtures, never that the two contracts
# still answer or still answer in that shape. And when a name service stops
# answering the app does not break, it goes QUIET — every row still draws, no
# name ever appears, which from outside is indistinguishable from "this address
# set no name" (the wallet-riding seats' shape, and the reason this row exists).
#
# Pinned to REGISTERED names measured on 2026-09-04, and the expected answers
# are pinned with them: `vitalik.wei` → vitalik's own address, `donnoh.gwei` →
# 0xc046…f1a3. A registration cannot be un-made, so a changed answer here means
# the read moved, not that somebody let a name lapse.
print -P "%BWei / Gwei name registries%b  (keyless eth_call, Ethereum mainnet)"
WNS_C='0x0000000000696760E15f265e828DB644A0c242EB'
GNS_C='0x9D51D507BC7264d4fE8Ad1cf7Fe191933A0a81d6'
ETH_RPC='https://gateway.tenderly.co/public/mainnet'
# computeId("vitalik.wei") and computeId("donnoh.gwei"), byte for byte what the
# app builds — see the harness's pinned fixtures.
name_check() {   # $1 label  $2 contract  $3 computeId-calldata  $4 expected 0x address
  local idr addr
  idr=$(raw "$ETH_RPC" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_call\",\"params\":[{\"to\":\"$2\",\"data\":\"$3\"},\"latest\"]}" \
        | sed -nE 's/.*"result":"0x([0-9a-fA-F]{64})".*/\1/p')
  if [[ -z "$idr" ]]; then
    warn "$1 — computeId did not answer; the registry is unreachable tonight"
    return
  fi
  addr=$(raw "$ETH_RPC" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_call\",\"params\":[{\"to\":\"$2\",\"data\":\"0x4f896d4f$idr\"},\"latest\"]}" \
         | sed -nE 's/.*"result":"0x0{24}([0-9a-fA-F]{40})".*/0x\1/p')
  case "$addr" in
    "") warn "$1 — resolve did not answer in the shape we parse" ;;
    0x0000000000000000000000000000000000000000)
        fail "$1 — a name that WAS registered now resolves to the zero address; either the registry moved or resolve() changed" ;;
    "$4") pass "$1 — computeId → resolve still answers $4" ;;
    *)  fail "$1 — resolves to $addr, not the measured $4; the read has drifted" ;;
  esac
}
name_check "WNS · vitalik.wei" "$WNS_C" \
  "0xfb0219390000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000b766974616c696b2e776569000000000000000000000000000000000000000000" \
  "0xd8da6bf26964af9d7eed9e03e53415d37aa96045"
name_check "GNS · donnoh.gwei" "$GNS_C" \
  "0xfb0219390000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000b646f6e6e6f682e67776569000000000000000000000000000000000000000000" \
  "0xc04689227fa24785609b1174698dbe481437f1a3"
# reverseResolve, the half the address book draws. `0x1c0a…5a20` answered
# `ross.wei` when measured; an empty answer here would silently empty every
# name row in the book.
revname=$(raw "$ETH_RPC" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_call\",\"params\":[{\"to\":\"$WNS_C\",\"data\":\"0x9af8b7aa0000000000000000000000001c0aa8ccd568d90d61659f060d1bfb1e6f855a20\"},\"latest\"]}" \
          | python3 -c '
import sys, json, binascii
try:
    r = json.load(sys.stdin).get("result") or ""
    s = r[2:]
    off = int(s[0:64], 16) * 2
    ln = int(s[off:off+64], 16)
    print(binascii.unhexlify(s[off+64:off+64+ln*2]).decode())
except Exception:
    print("")' 2>/dev/null)
case "$revname" in
  ross.wei) pass "WNS · reverseResolve still names 0x1c0a…5a20 as ross.wei" ;;
  "")       warn "WNS — reverseResolve did not answer in the shape we parse; the book's name rows would be empty" ;;
  *)        warn "WNS — reverseResolve now answers '$revname' for 0x1c0a…5a20 (the owner may have changed their primary name)" ;;
esac

hr
# ── Uniswap v4's pinned pools ───────────────────────────────────
# Swap's v4 venues ask the four standard keys for every pair and a measured
# list for their own pair; a pool that came to hold money since
# the list was measured is reached only through a standard key, so its swaps
# fill worse. This names each such pool, and each pinned key that stopped
# quoting, with the line to paste. It asks third parties, which is why it lives
# here and not in verify.sh.
print -P "%BUniswap v4 pools Swap pins%b  (pools holding ≥ \$500K, by key)"
v4out=$(python3 "${0:A:h}/uniswap-v4-pools.py" --check 2>&1); v4rc=$?
case $v4rc in
  0) pass "Uniswap v4 — every pool holding ≥ \$500K is pinned or standard, every pinned key quotes" ;;
  1) warn "Uniswap v4 — $(print -r -- "$v4out" | grep -cE 'is not pinned|no longer quotes') pool(s) drifted from YourAccountSwap.swift's lists:"
     print -r -- "$v4out" | grep -v '^uniswap-v4-pools:' | sed 's/^/      /' ;;
  *) warn "Uniswap v4 — the pool list could not be checked:"
     print -r -- "$v4out" | grep -v '^uniswap-v4-pools:' | tail -4 | sed 's/^/      /' ;;
esac

# ── Aztec, in step ──────────────────────────────────────────────
# The engine pins Aztec's SDK and one rollup version; v5 → v6 moved both under
# it (2026-11). aztec-drift.py asks the node and npm: a `network:` line means
# the chain moved and sends stop until the engine is rebuilt; `upgrade:` is a
# new major, the warning before it; `sdk:` a release worth taking.
print -P "%BAztec%b  (node_getNodeInfo · npm @aztec-labs)"
azout=$(python3 -I "${0:A:h}/aztec-drift.py" 2>&1); azrc=$?
case $azrc in
  0) pass "Aztec — $(print -r -- "$azout" | tail -1 | sed 's/^aztec-drift: //')" ;;
  1) if print -r -- "$azout" | grep -q '^network:'; then
       fail "Aztec — the network moved under the engine:"
     else
       warn "Aztec — a newer SDK is out:"
     fi
     print -r -- "$azout" | grep -v '^aztec-drift:' | sed 's/^/      /' ;;
  *) warn "Aztec — not checked: $(print -r -- "$azout" | tail -1)" ;;
esac

# ── zk.money's resolver ──────────────────────────────────────────
# Move's Send pays a tag through the resolver ENS names for zk.money, pinned in
# ZkMoneyWire.swift. zk.money moved it once (2026-11-03's pin was refused by the
# gateway eight days later, found by hand on 2026-11-11): every tag then read
# "zk.money's resolver didn't answer" and nothing said why. This asks ENS's
# registry each night whether the pinned one is still the one it names.
print -P "%Bzk.money's resolver%b  (ENS registry · resolver(namehash(zk.money)))"
zkpin=$(grep -oE 'static let resolver = "0x[0-9a-f]{40}"' "${0:A:h}/../Casberi/Casberi/Model/ZkMoneyWire.swift" | grep -oE '0x[0-9a-f]{40}')
zkens=$(curl -s --max-time "$TIMEOUT" -X POST "https://ethereum-rpc.publicnode.com" -H 'content-type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"eth_call","params":[{"to":"0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e","data":"0x0178b8bff605999a299a7229da9f2a3c65acf5cb829ae965cfe467f053e1b97c50b0eec2"},"latest"]}' 2>/dev/null \
  | grep -oE '"result":"0x[0-9a-f]{64}"' | grep -oE '[0-9a-f]{40}"$' | tr -d '"')
if [[ -z "$zkpin" ]]; then
  fail "zk.money — no resolver is pinned in ZkMoneyWire.swift (the line this reads moved)"
elif [[ -z "$zkens" ]]; then
  warn "zk.money — ENS's registry did not answer; the pinned resolver was not checked"
elif [[ "0x$zkens" == "$zkpin" ]]; then
  pass "zk.money — ENS still names the pinned resolver ($zkpin)"
else
  warn "zk.money — ENS names 0x$zkens, ZkMoneyWire.swift pins $zkpin: paying follows ENS; re-pin and recapture the fixtures so the fallback and the self-test match"
fi

hr
if (( RED == 0 && AMBER == 0 )); then
  print -P "%F{green}All live-integration hosts healthy.%f"
elif (( RED == 0 )); then
  print -P "%F{yellow}$AMBER soft flag(s), 0 failures — likely fine, glance at the ⚠ rows.%f"
else
  print -P "%F{red}$RED host issue(s)%f (+$AMBER soft) — a dependency may have drifted; investigate the ✗ rows."
fi
# Warn-only by contract: always green exit so a third-party hiccup never fails the run.
exit 0
