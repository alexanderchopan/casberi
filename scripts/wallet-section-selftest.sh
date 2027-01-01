#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The wallet room's SCOPE rules, compiled AS SHIPPED.
#
# `Model/WalletSection.swift` is Foundation-only by design, so this compiles it
# WHOLE and unmodified — no stubs, no copied logic. Every failure it catches
# renders as a perfectly ordinary room, which is the whole reason it exists:
#
#   • a scope that never appears, because `present(…)` dropped its flag —
#     indistinguishable from a wallet that genuinely has no positions
#   • a remembered scope resolving to the WRONG one, so the room opens
#     somewhere nobody picked and nothing on screen can explain why
#   • a conditional scope landing mid-strip, so every chip after it shifts the
#     day an approval is revoked — a control that reflows under you
#   • the strip drawing over a single scope, which is a label wearing a
#     control's clothes
#
# None of that fails a build, a screen sweep or a probe.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/WalletSection.swift"
VERIFY="scripts/verify.sh"
MAIN="Casberi/Casberi/Shell/MainSurface.swift"
# FeedScreen is split across files. Every check reads the room as ONE
# text, so a guard can neither fail nor pass because its code moved next door.
FEED_DIR="$(mktemp -d -t feedscreen)"
FEED="$FEED_DIR/FeedScreen.swift"
cat Casberi/Casberi/Screens/FeedScreen.swift Casberi/Casberi/Screens/FeedScreen+*.swift > "$FEED"
CHROME="Casberi/Casberi/Shell/ShellChrome.swift"
SWITCH="Casberi/Casberi/Design/DSSectionSwitcher.swift"
# The one template the wallet family wears (the box · tiles · menu
# anatomy), and the views it composes. Every guard below reads them
# comment-stripped, because these files DOCUMENT the ruling by naming what
# they replaced. (`DSScopeRows` and `RoomActivityChart` are deleted.)
CHROMEVIEW="Casberi/Casberi/Design/DSRoomScopeChrome.swift"
SCOPEHEAD="Casberi/Casberi/Design/DSScopeTiles.swift"
EMPTYFIG="Casberi/Casberi/Screens/WalletScopeEmptyFigure.swift"
CHASSIS="Casberi/Casberi/Design/DSRoomChassis.swift"
CHIPS="Casberi/Casberi/Design/DSChip.swift"   # DSRangeChips lives beside Chip since a pill became a choice or a fact

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() { print -u2 "✗ $1"; exit 1; }

# ── the assertions, run against the shipped source ───────────────────────────
cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}

// ORDER is a ruling, not an accident of declaration.
// **ONE TILE, SO NONE.** Home is the Wallet's only place: the map,
// then six cards. Activity and Spending are pages reached from
// Home's cards and from Activity's Wallet, each with Home behind its title.
check(WalletSection.order == [.home],
      "Home is the Wallet's one place; Activity and Spending are pages")
let homePages: [WalletSection] = [.activity]
for s in homePages {
    check(!s.isTile && s.parent == .home, "\(s.rawValue) is a page that goes back to Home")
}
// **FOUR TILES.** Security is deleted — its parts are Your
// account, Permissions and Threats, each a page off Home — and Markets is
// deleted. A remembered "security" or "markets" must resolve to Home,
// never to a page that claims to be it.
// Holdings went the same way (2026-12-16): what you hold is on Home.
for gone in ["holdings", "security", "comingUp", "risk", "watch", "cards", "accounts", "markets", "spending"] {
    check(WalletSection(rawValue: gone) == nil, "\(gone) is not a scope")
}
check(WalletSection.order.count == 1, "the wallet draws no tile row: one place is a label, not a control")
check(WalletSection.activity.label == "Activity", "the money's stream reads Activity, the word its door on Home says (2026-12-07)")
// **EVERY OTHER CASE IS A PAGE BEHIND A DOOR.** Home's five, what you
// hold's three and Settings' two; together with the tiles they are every
// case, each once, so a new page cannot be silently unlisted.
// A wallet you follow is a page behind Following.
let watchlistPages: [WalletSection] = [.followedWallet]
// No app has a page of its own: Tacit's went to Holdings, Move and Receive.
let appPages: [WalletSection] = []
let doors = WalletSection.homeDoors + WalletSection.holdingsDoors
    + WalletSection.yourAccountDoors + watchlistPages + appPages
check(Set(WalletSection.order).union(homePages).union(doors) == Set(WalletSection.allCases)
      && WalletSection.order.count + homePages.count + doors.count == WalletSection.allCases.count,
      "Home, its pages and the doors list every case once")
check(WalletSection.homeDoors == [.yourAccount, .needsYou],
      "Home's doors are Your account and Needs you: what waits, the risks and what you allowed are one page")
check(WalletSection.holdingsDoors == [.nfts],
      "what you hold leads to NFTs alone: Linked is a list you set up, never a second page of balances")
// **A DOOR WITH NO PAGE IS NO PAGE.** A line of the month, a row of Home,
// Earn's table and a token's sheet each said their thing a second time as a
// page. They are named apart, so nothing can draw one as a page again.
check(Set(WalletDoor.allCases) == [.subscriptions, .places, .fees, .roundUps, .watchlist, .following, .earned, .watchedToken]
      && WalletDoor.allCases.count == 8,
      "the doors with no page are the month's three lines, Home's two rows, Earned and a watched token")
check(WalletDoor.allCases.allSatisfy { WalletSection(rawValue: $0.rawValue) == nil },
      "a door with no page is a page again")
check(WalletDoor.allCases.filter(\.folds) == [.subscriptions, .places, .fees],
      "the month's lines that fold out are Subscriptions, Places and Fees")
for d in WalletDoor.allCases { check(d.lands == (d.folds ? .activity : .home), "\(d.rawValue) lands on the month if it is a line of it, else Home") }
check(WalletDoor.places.label == "Places", "the month's places are Places")
check(WalletSection.yourAccountDoors == [.recoveryKey],
      "Settings is steps in its thread, Nodes among them; only the recovery check has a page")
check(WalletSection(rawValue: "apps") == nil && WalletSection(rawValue: "nodes") == nil,
      "Linked or Nodes is a wallet page again: no door on the phone opened either")
// A page goes back to the page it opened from.
for s in WalletSection.order { check(s.parent == nil && s.isTile, "\(s.rawValue) is a tile with no parent") }
for s in WalletSection.homeDoors { check(s.parent == .home, "\(s.rawValue) goes back to Home") }
for s in WalletSection.holdingsDoors { check(s.parent == .home, "\(s.rawValue) goes back to Home") }
for s in WalletSection.yourAccountDoors { check(s.parent == .yourAccount, "\(s.rawValue) goes back to Your account") }
check(WalletDoor.following.label == "Following", "what you follow reads Following, never Accounts")
check(WalletSection.followedWallet.parent == .home, "a wallet you follow goes back to Home, where Following is a row")
check(WalletDoor.subscriptions.label == "Subscriptions", "the month's line reads Subscriptions")

check(WalletSection.order.first == .home, "home leads")

check(WalletSection.home.isAlwaysPresent, "home is always present")
check(!WalletSection.home.isConditional, "home is not conditional")
check(!WalletSection.home.isConditional, "home is not conditional")
for s in [WalletSection.activity, .needsYou] {
    check(s.isConditional, "\(s.rawValue) is conditional")
}

// EVERY TILE IS PRESENT, ALWAYS.
let all = WalletSection.present()
check(all == WalletSection.order, "every tile is present, in order")
check(all.count == WalletSection.order.count, "no tile is hidden from anybody")

// Every scope that CAN BE EMPTY teaches its own empty state.
let drawn = WalletSection.allCases
for s in drawn {
    check(!(s.emptyHeadline ?? "").isEmpty, "\(s.rawValue) names its own empty state")
    check(!(s.emptyBody ?? "").isEmpty, "\(s.rawValue) says what it would hold")
    check(s.emptyBody != s.summary, "\(s.rawValue)'s empty state is not its summary restated")
    check((s.emptyBody ?? "").count > 24, "\(s.rawValue)'s empty state teaches rather than labels")
}
let emptyBodies = drawn.compactMap(\.emptyBody)
check(Set(emptyBodies).count == emptyBodies.count, "no two scopes explain themselves the same way")
let emptyHeads = drawn.compactMap(\.emptyHeadline)
check(Set(emptyHeads).count == emptyHeads.count, "no two scopes name the same empty state")
for s in WalletSection.order {
    let words = (s.emptyHeadline ?? "") + " " + (s.emptyBody ?? "")
    let lower = words.lowercased()
    check(!lower.contains("loading") && !lower.contains("still reading")
          && !lower.contains("will appear") && !lower.contains("once the read"),
          "\(s.rawValue)'s empty state never claims a read is in flight")
    check(!lower.contains("tap ") && !lower.contains("top up") && !lower.contains("send "),
          "\(s.rawValue)'s empty state carries no door")
}

// RESOLVE falls back to Home, never to "the first present scope".
check(WalletSection.resolve(nil, present: all) == .home, "nothing remembered resolves to home")
check(WalletSection.resolve(.nfts, present: WalletSection.pages(tiles: all)) == .nfts, "a page resolves to itself")
check(WalletSection.resolve(.nfts, present: [.home, .activity]) == .home,
      "an absent scope resolves to home")
check(WalletSection.resolve(.activity, present: [.activity, .nfts]) == .activity,
      "a present scope resolves to itself even without home")
// The pair that tells "falls back to home" from "falls back to the first
// present scope" — without it, both implementations pass every case above.
check(WalletSection.resolve(.nfts, present: [.activity, .home]) == .home,
      "an absent scope resolves to home, not to the first present scope")
// A page has no tile, but its door opens it: a door that resolves against
// the tiles alone draws Home under its title.
let pages = WalletSection.pages(tiles: WalletSection.present())
for door in doors {
    check(WalletSection.resolve(door, present: pages) == door, "\(door.rawValue)'s door opens its page, a page with no tile")
    check(pages.filter { $0 == door }.count == 1, "pages lists \(door.rawValue) once")
}

check(!WalletSection.shows(present: [.home]), "one scope draws no strip")
check(!WalletSection.shows(present: []), "no scopes draw no strip")
check(WalletSection.shows(present: [.home, .activity]), "two scopes draw a strip")

check(WalletSection.home.label == "Home", "home reads Home")
for s in WalletSection.allCases {
    check(s.label.split(separator: " ").count <= 2, "\(s.rawValue)'s label fits one tile line — the grid must not wrap")
    check(s.label.count <= 13, "\(s.rawValue)'s label is short enough for a tile")
    check(!s.summary.isEmpty, "\(s.rawValue) carries an accessibility summary")
    check(s.summary != s.label, "\(s.rawValue)'s summary says more than its label")
}
check(WalletSection.nfts.id == "nfts", "id is the raw value")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   \(WalletSection.allCases.count) scopes, order, presence, resolve, shows, labels")
SWIFT

build() {
  # `-Onone`, not `-O`: 97% of a pure-logic harness's wall time is the optimizer,
  # and it buys nothing an assertion can see. NOT a blanket rule — `-O` can change
  # a harness's OBSERVABLE behaviour (a trapping one prints NOTHING under `-O`) —
  # so this file was proven equivalent run-for-run by
  # `scripts/support/harness-opt-probe.sh` before the swap (2026-09-05, 1.4x faster).
  # Re-probe before trusting it again after adding mutations.
  # `OwnNode.swift` rides along: the Nodes page's empty word is its
  # `publicWord`, and it is Foundation-only as this file is.
  swiftc -Onone -o "$work/run" "$1" "Casberi/Casberi/Model/OwnNode.swift" "$work/main.swift" 2>"$work/err" || return 1
}

cp "$SRC" "$work/WalletSection.swift"
build "$work/WalletSection.swift" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

# ── mutations ────────────────────────────────────────────────────────────────
# A check that cannot fail proves nothing. Each of these is a silent wrong
# answer that renders as an ordinary room.
mutate() {
  local why="$1" sedexpr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$sedexpr" "$work/m.swift"
  if ! cmp -s "$SRC" "$work/m.swift"; then :; else fail "mutation matched nothing: $why"; fi
  if build "$work/m.swift" && "$work/run" >/dev/null 2>&1; then
    fail "mutation SURVIVED — $why"
  fi
  echo "  ok   catches  $why"
}

mutate "the tile row comes back: Activity is a tile again beside Home" \
  's/static let order: \[WalletSection\] = \[\.home\]/static let order: [WalletSection] = [.home, .activity]/'
mutate "the four tiles come back" \
  's/static let order: \[WalletSection\] = \[\.home\]/static let order: [WalletSection] = [.home, .needsYou, .activity, .nfts]/'
mutate "home no longer leads" \
  's/static let order: \[WalletSection\] = \[\.home\]/static let order: [WalletSection] = [.activity]/'
mutate "resolve falls back to the first present scope instead of home" \
  's/guard let wanted, present\.contains\(wanted\) else \{ return \.home \}/guard let wanted, present.contains(wanted) else { return present.first ?? .home }/'
mutate "the retired Security tile comes back as a scope" \
  's/    case nfts\n/    case nfts\n    case security\n/'
mutate "a door with no page gets one more name nobody listed" \
  's/    case places\n/    case places\n    case spending\n/'
mutate "a line of the month lands on Home, its list shut" \
  's/var lands: WalletSection \{ folds \? \.activity : \.home \}/var lands: WalletSection { .home }/'
mutate "shows() lets a single scope draw a control" \
  's/present\.count > 1/present.count > 0/'
# "Every tile gated again" is retired with the tile row: with Home
# the one place, gating `present()` on `isConditional` changes nothing, and a
# mutation that changes nothing proves nothing. The two mutations above hold
# the row to one.
mutate "an empty page left with nothing to say — the dead control this ruling depends on avoiding" \
  's/Signatures, transfers, bills due, risks and what can spend from you\./ /'
mutate "a door dropped from Home's row, its page unreachable" \
  's/\[\.yourAccount, \.needsYou\]/[.yourAccount]/'
mutate "what you follow is named Accounts again, beside Holdings' Accounts" \
  's/case \.following:       return String\(localized: "Following"\)/case .following:       return String(localized: "Accounts")/'
mutate "home loses its empty copy again, so the wallet room says nothing when nothing came back" \
  's/case \.home:            return String\(localized: "No balance yet"\)/case .home:            return nil/'
mutate "the month's Places is The rest again (the canvas, 2026-12-07)" \
  's/case \.places:          return String\(localized: "Places"\)/case .places:          return String(localized: "The rest")/'
mutate "home's empty copy promises a load state it cannot know" \
  's/What these accounts are worth, and the line it traces\./The balance will appear once the read lands./'

# ── drift guards ─────────────────────────────────────────────────────────────
# The wiring the compiled enum cannot prove. Read from a COMMENT-STRIPPED copy:
# these files DOCUMENT the rules by naming what they must not do, so a guard
# grepping raw source scores prose as compliance (the Obsidian/Cursor lesson).
strip_comments() { perl -pe 's{//.*$}{}g' "$1"; }
WALLETHOME="Casberi/Casberi/Screens/FeedScreen+WalletHome.swift"
SCROLL="Casberi/Casberi/Screens/FeedScreen+Scroll.swift"
WHOSE="Casberi/Casberi/Model/WalletWhose.swift"
WHOSESWITCH="Casberi/Casberi/Screens/WalletWhoseSwitch.swift"
WINDOWED="Casberi/Casberi/Screens/WalletWindowed.swift"
PORTFOLIO="Casberi/Casberi/Model/WalletPortfolio.swift"
for f in "$MAIN" "$FEED" "$CHROME" "$SWITCH" "$CHROMEVIEW" "$SCOPEHEAD" \
         "$SRC" "$CHASSIS" "$CHIPS" "$EMPTYFIG" "$WALLETHOME" "$SCROLL" \
         "Casberi/Casberi/Screens/FeedScreen+Month.swift" \
         "$WHOSE" "$WHOSESWITCH" "$WINDOWED" "$PORTFOLIO"; do
  strip_comments "$f" > "$work/$(basename $f).bare"
done

# **A guard that cannot fire proves nothing**, so both of these hard-fail when
# the file they were pointed at is absent. Written the obvious way first, this
# suite shipped a `deny` against a `.bare` file the loop above never created:
# `grep` failed for want of a file, `&& fail … || true` swallowed the non-zero,
# and the guard reported ok having read nothing at all.
have() { [[ -f "$work/$1.bare" ]] || fail "guard points at a file that was never prepared: $1"; }
guard() { have "$1"; grep -q -- "$2" "$work/$1.bare" || fail "drift: $3"; }
deny()  { have "$1"; if grep -q -- "$2" "$work/$1.bare"; then fail "drift: $3"; fi }

guard MainSurface.swift "extension WalletSection: DSSectionScope" \
  "the conformance moved — it must stay OUT of the Foundation-only model file"

# **THE TILES DRAW THE ORDER ABOVE, NOT A–Z.** Without
# `keepsOrder` the grid sorts them Activity · Holdings · Spending after Home,
# and the order the enum test pins never reaches the screen.
GLYPHS="Casberi/Casberi/Screens/ScopeTileGlyphs.swift"
perl -0ne 'print $1 if /(extension WalletSection: DSTileScope \{.*?\n\})/s' "$GLYPHS" \
  | perl -pe 's{//.*$}{}g' > "$work/WalletTileScope.bare"
guard WalletTileScope "static var keepsOrder: Bool { true }" \
  "the Wallet's tiles sort A–Z again — Home · Holdings · Activity · Spending is the order"

# Markets is deleted: no door, tile or landing names it.
PAGES="Casberi/Casberi/Screens/FeedScreen+WalletPages.swift"
WROOM="Casberi/Casberi/Screens/FeedScreen+WalletRoom.swift"
SHAPED="Casberi/Casberi/Screens/FeedScreen+ShapedSections.swift"
for f in "$PAGES" "$WROOM" "$SHAPED"; do strip_comments "$f" > "$work/$(basename $f).bare"; done
deny MainSurface.swift "chrome.walletSection = .markets" \
  "a Markets door lands on a Markets tile again — Markets is deleted"

# BELOW THE SPARKLINE, IN THE CONTENT (user ruling, 2026-08-26: "we need to have
# those toggles be below the sparkline", "we cannot have four rows of chips").
# It mounted in roomControls for one build, which made it the FOURTH pinned strip
# and pushed the crown to about 45% down the screen.
deny MainSurface.swift "walletSectionSwitcher" \
  "the switcher is back in roomControls — it belongs in the room's content, under the crown"
# THE GUARD FOLLOWED ITS SUBJECT, TWICE (2026-09-15). It asked
# for `DSSectionSwitcher(` in FeedScreen until the switcher became the slab's
# lower deck, then for `DSRoomRailSlab(` until the slab was deleted outright.
# The RULE is unchanged and is the only thing this ever meant — the control that
# scopes the room is drawn in the room's own content, not pinned in
# `roomControls` (the `deny` directly above is its other half).
guard FeedScreen.swift "DSRoomScopeChrome(" \
  "the scope control is not drawn in the room's content"
# **THE OVERVIEW ROWS AND THE ACTIONS BLOCK ARE DELETED.** The
# rows said the tiles a second time; the verbs are the last tiles now. Home
# is box · tiles · menu · list, as in every room, and neither block returns.
deny DSRoomScopeChrome.swift "DSScopeRows(" \
  "the Overview rows are back — they repeat the tiles as rows"
deny DSRoomScopeChrome.swift 'String(localized: "Actions")' \
  "the Actions block is back on Home — the verbs are the last tiles"
deny DSRoomScopeChrome.swift 'String(localized: "Overview")' \
  "the Overview block is back on Home"
# **NO VERB TILES.** The Wallet's Watch and the devnets'
# Create/Send/Top up left the tiles for the Accounts list and the rows; the
# chrome hands the grid its scopes and nothing else.
deny DSRoomScopeChrome.swift "verbs: Set(verbs)" \
  "the chrome hands the grid verb tiles again — the room's acts are the Accounts list's and the rows'"
# **THE HEADER BECAME TILES, UNDER THE FIGURE** (user: "i don't want
# the app to have controls at the top of the screen anywhere"). The chrome draws
# the scopes as a grid, and nothing brings the strip back.
guard DSRoomScopeChrome.swift "DSScopeTiles(" \
  "the chrome no longer draws the scope tiles — a pushed scope must offer the rest"
deny DSRoomScopeChrome.swift "DSScopeHeader(" \
  "the scope header is back — a control at the top of the screen"
# **THE ACCOUNTS ARE THE SHELL'S FACE RAIL, NOT A DECK** (user: "put
# the wallets row of accounts on a third row above the tab bar like we do for
# socials"). The deck is deleted; the chrome publishes its accounts and the
# shell draws them where the social faces are. Both halves, because a chrome
# that stops publishing leaves the shell's rail silently empty.
guard DSRoomScopeChrome.swift "chrome.accountRail = rail" \
  "the chrome no longer publishes its accounts — the rail above the dock is empty"
# The phone picks the account from the menu under the tiles,
# so the rail mounts only where the iPad/Mac rail stands (`showsRail`).
# A later change moved the social, GitHub and Pinterest rails under the same `if
# showsRail {` block, so the mount is read inside `roomFaces`, not off one line.
# **THE ACCOUNT STRIP LEFT THE BAND.** On the rail layout the
# accounts are a menu on the room's title (`FeedScreen.accountTitleMenu`,
# read off the rail the chrome publishes); the band keeps the social faces
# only. A strip back in `roomFaces` is the floating band that was deleted.
awk '/private var roomFaces: some View/{on=1} on&&/^    }$/{exit} on' Casberi/Casberi/Shell/MainSurface.swift \
       | grep -qE '^ +accountRail$' \
  && fail "the account rail is back in the band's faces (it moved to the title's menu)"
grep -q "var accountTitleMenu: some View" Casberi/Casberi/Screens/FeedScreen+RoomTitle.swift \
  && grep -q "chrome.accountRail, rail.source == source, rail.slots.count > 1" Casberi/Casberi/Screens/FeedScreen+RoomTitle.swift \
  || fail "the title's account menu no longer reads the rail the chrome publishes"
deny DSRoomScopeChrome.swift "DSAccountDeck(" \
  "the account deck is back — the faces over the figure read as a contacts header"
# THE SWIPE IS THE ROOM'S, NOT THE SCOPES' (user ruling: "inside can't
# be swipe bc swipe is for rooms but can be a scroll header"). A header that
# grew a DragGesture would make one gesture mean two things by depth.
deny DSScopeTiles.swift "DragGesture" \
  "the scope tiles take a swipe — the swipe is the room's and the pick is a tap"
# Off Home the figure leads and the tiles follow it, and now the
# CHROME draws that figure, in the same lead box Home's crown takes — so the
# tiles land at one height on every page. A figure drawn as a sibling Section
# above the chrome takes its own insets and the List's section spacing, and the
# tiles walk up and down as you pick (user, 2026-09-15).
chrome_bare=$(sed -e 's://.*$::' Casberi/Casberi/Design/DSRoomScopeChrome.swift)
# The lead stands only where the box draws: beside a pane the
# column leaves it to the pane, so the line is gated — same place, one gate.
lead_at=$(print -r -- "$chrome_bare" | grep -nE "^            (lead|if boxPlace != \.listWithoutBox(, !boxless)? \{ lead \})$" | head -1 | cut -d: -f1 || true)
tiles_at=$(print -r -- "$chrome_bare" | grep -n "DSScopeTiles(" | head -1 | cut -d: -f1 || true)
[[ -n "$lead_at" && -n "$tiles_at" ]] && (( lead_at < tiles_at )) \
  || fail "drift: the chrome's lead box is not drawn before its tiles — controls at the top, or a moving bar"
[[ "$chrome_bare" == *"figure(active)"* && "$chrome_bare" == *"height: DSRoomChassis.visualSlot"* ]] \
  || fail "drift: the chrome no longer draws the section figure in the fixed lead box — the tiles move between pages"
wallet_fn=$(sed -n '/func walletScopeChromeSection(/,/^    }$/p' "$work/FeedScreen.swift.bare")
[[ "$wallet_fn" == *"figure: { scope in"* && "$wallet_fn" == *"walletScopeVisualSection(scope"* ]] \
  || fail "drift: the wallet no longer hands its section figure to the chrome"
guard FeedScreen.swift "WalletSection.resolve(" \
  "the room reads chrome.walletSection raw instead of resolving it"
guard FeedScreen.swift "WalletSection.pages(tiles:" \
  "the room resolves against the tiles alone, so Subscriptions (no tile) draws Home under its title"

# The crown and its chart belong to NO scope, so the switcher must come AFTER
# them: above it, the toggle would appear to scope the balance it does not scope.
# **`|| true` IS LOAD-BEARING, and its absence made this guard fail SILENTLY**.
# Under `set -e` an assignment takes the exit status of its command
# substitution, so a `grep` that matches nothing kills the script THERE —
# before reaching the `|| fail` written two lines below to explain it. The
# whole harness then exited 1 having printed every check as ok and no reason
# at all, which is the "a check that cannot say why is not a check" failure
# this repo bans, arriving in the checker rather than the code.
#
# The anchor itself had also drifted: the crown's call gained `streamTotal:`
# and `drawsChart:` and lost `latest:`, so it had been matching nothing
# for several commits. Anchored on the FUNCTION NAME plus its first argument,
# which is what this guard actually cares about — the crown's position — and
# not on a signature that will keep changing.
# **The anchor moved with its subject again**. The slab and its
# switcher are deleted: the crown is the `crown:` argument of
# `DSRoomScopeChrome`, drawn inside the account deck's card, and the scopes are
# `DSScopeRows` BELOW that deck. Source order in FeedScreen no longer says draw
# order (a closure argument follows its call), so the guard reads both halves:
# the wallet passes its sparkline as the chrome's crown, and the chrome draws
# it first (see the order check below).
chrome_fn=$(sed -n '/func walletScopeChromeSection(/,/^    }$/p' "$work/FeedScreen.swift.bare")
# **Box, then tiles** (after the earlier head · Actions · Readings).
# Read in the chrome, where the order is the source order.
CHROME="Casberi/Casberi/Design/DSRoomScopeChrome.swift"
# The crown is drawn by `lead`, the one box both arms share, so the
# head's place in the order is the `lead` call and `lead` must draw the crown.
grep -q "if let showing { crown(showing) }" "$CHROME" \
  || fail "drift: the chrome's lead box no longer draws the crown on Home"
# **WATCH IS THE ACCOUNTS LIST'S FIRST ROW, NOT A TILE.** The
# wallet hands the chrome an account act that raises the Watch tray,
# hands it no verbs, and the menu draws the act before every account (user:
# "it shouldn't go at the bottom b/c someone may have tons of things there").
[[ "$chrome_fn" == *"accountAction:"* && "$chrome_fn" == *"homeAdd(.follow)"* ]] \
  || fail "drift: Follow a wallet is not handed to the Accounts pill, or no longer raises Home's thread"
[[ "$chrome_fn" != *"verbs:"* ]] \
  || fail "drift: the wallet hands the chrome verb tiles again — Watch is the Accounts list's first row"
# The Wallet's Follow is raised from any room through
# `walletFollowPending`, which the Wallet room answers; a typed address in
# Library's field (the tray's search until then) is the way in.
grep -q "chrome.walletFollowPending = true" Casberi/Casberi/Shell/LibrarySearch.swift \
  && grep -q "chrome.walletFollowPending = false" Casberi/Casberi/Screens/FeedScreen+WalletRoom.swift \
  || fail "drift: the search's Follow this account no longer reaches the Wallet room"

# ── the rows stand on nothing, and Home reserves no box ────────────────
# **THE PLATES** (user, 2026-09-15: "they should not have cards"). Actions and
# Readings drew on `dsWidgetSurface`, the elevated card — the one thing a ruling
# took off every row in the app ("i made a mistake by adding cards to rows") and
# a later ruling off every account page ("nothing on an account page is boxed but the
# entry well"). This was the last surface in the app drawing rows on plates.
#
# The rows ruling kept the HEAD's plate on the grounds that a head card is what every room
# draws. A day later the user said the same thing about a room head ("again
# here, we don't want cards that are like this"), so it was taken off the head
# template and off this crown: NOTHING on Home stands on a plate, and the guard
# is a plain `deny` on both files.
deny DSRoomScopeChrome.swift "dsWidgetSurface" \
  "a block on the wallet family's Home is on a plate again — the head, the acts and the readings are all content on the page"

# `padded: false` is not decoration: Home's crown sets no horizontal padding of
# its own, so the scope slot's pad would set these words 16pt right of the
# balance they stand in for. The HEIGHT is not switched — the 300pt box was put
# back on Home, and this empty state fills it like every other scope's.
guard WalletScopeEmptyFigure.swift "var padded: Bool = true" \
  "the empty figure lost its pad switch — Home's crown would take the scope slot's 16pt and sit off the balance's edge"

# **THE 300pt BOX ON HOME, AND THE DECK THAT IS NOT THERE.** `DSRoomSlot` pins
# every scope figure to `visualSlot` so the scopes align and the drawings sized
# off that constant get their height. A ruling gave HOME the same box for a second
# reason — the account deck paged sideways — and later rulings deleted the deck. All
# it reserved afterwards was 200pt of black under a balance whose second reading
# has not landed yet.
# THE DROP WAS REVERSED: every room's lead is held to this height, and Home is
# where it was taken from, so no slot may opt out of the box again.
deny DSRoomChassis.swift "reservesBox" \
  "a slot can opt out of the fixed box again — every room's lead is held to Home's height (reversing the earlier drop)"
deny FeedScreen.swift "reservesBox" \
  "a Home crown drops the fixed box again — the height every other room's lead copies"
guard DSRoomChassis.swift "minHeight: DSRoomChassis.visualSlot" \
  "DSRoomSlot no longer pins its floor to visualSlot — the Home crown shrinks below every other room's lead"
# The slot that may hug is NFTs', whose box is the switch alone; every
# other page's figure keeps the fixed box, so the call names it and no other. Since 2026-12-07
# Statement and its pages hug too (`statementHugs`): the slip is its own
# height, teeth and all, and the slot clipped its last 10pt; Transactions'
# slip and Linked's typed head hug with it (`walletHeadHugs`).
perl -0ne 'exit(/DSRoomSlot\(headline: nil, reservesHeadline: false,\s*hugs: scope == \.nfts\s*\|\| walletHeadHugs\(scope\)\) \{/ ? 0 : 1)' "$work/FeedScreen.swift.bare" \
  || fail "drift: the wallet's OFF-Home figure lost the fixed slot — a drawing sized for the whole box is clipped along its bottom"

# EVERY empty-state gate must be the section's OWN render gate, spelled the same
# way (a later change moved these from presence flags to `walletScopeIsEmpty`; the
# rule is unchanged). Reported from the device as "we can't do this" — the Risk
# chip opening an empty page, because presence read `!= nil` while the section
# needs non-empty. Now the failure would be a scope drawing its figure AND its
# empty state, or neither.
guard FeedScreen.swift "WalletSection.present()" \
  "the strip is deriving its scopes from evidence again — five chips vanish on the wallet that most needs to learn what they are"
deny  FeedScreen.swift "WalletSection.present(holdings:" \
  "present() is being handed evidence again — the removed gate"
guard FeedScreen.swift "var walletNothingHeld: Bool { portfolioShown?.isEmpty ?? true }" \
  "what is held is no longer read from the portfolio shown — a page could say empty over money"
# One page and one count for what needs you: the asks, the risks not yet seen
# and what you have allowed. Home's row, the door and the page's head read the
# same parts, and Home says one ask with no line counting the rest.
guard FeedScreen.swift 'walletRisksOpening[(]asks [+] fresh.count [+] fakes.count[)]' \
  "the Needs you page no longer opens on the asks and the unseen risks as one number"
guard FeedScreen.swift 'var homeNeedsYouCount: Int [{] NeedsYouBoard.shared.asks [+] homeRisksUnseen [}]' \
  "Home's Needs you row no longer says the number its page opens on"
deny FeedScreen.swift "more need you" \
  "Home counts the asks behind its bubble again, a second number beside the row's"
deny FeedScreen.swift "case [.]permissions|case [.]threats" \
  "Permissions or Risks is a page of its own again, beside Needs you"
guard FeedScreen.swift "defer { holdingsReads -= 1 }" \
  "a holdings read no longer ends its count on every path — the box would spin forever"
guard WalletScopeEmptyFigure.swift "if reading {" \
  "the reading form is gone — a cold read says \"Nothing held\" over money not yet read"

guard FeedScreen.swift "chrome.walletSections = " \
  "the room no longer publishes its present scopes"
guard FeedScreen.swift "chrome.walletSections = \[\]" \
  "the room no longer CLEARS its scopes — the toggle would draw over the next room"
guard FeedScreen.swift "walletLive.warnings" \
  "the dot no longer rides warnings — presence-lighting is the overclaim that retired 'Needs attention'"
guard FeedScreen.swift "case .apps:" \
  "the wallet block no longer switches on the scope"
# What is ahead is Needs you's: its page and Home's count read
# the same groups, so the door and the page cannot disagree.
guard FeedScreen.swift "walletComingUpDays(upcoming)" \
  "Needs you no longer lists what's ahead"
# The month's lines are groups' sums through Hide balances, never one purchase.
# Round-ups is Home's own line, never part of what you spent.
guard FeedScreen.swift 'walletMonthLine(WalletDoor.fees.label, mask ?? Self.statementMoney(page.feesTotal)' \
  "the month's Fees line no longer leads with its sum, through Hide balances"
# One month, one figure: the page reads the whole month whatever window a page
# under it picked, and Home's row and the bars add up the same reading.
guard FeedScreen.swift "let page = reading.monthly.page" \
  "the month's page reads a picked window again: a week's sum under the month's name"
guard FeedScreen.swift "let month = reading.roundUpsMonth" \
  "Home's Round-ups line no longer says what this month rounded up"
guard FeedScreen.swift ': mask ?? (month < 0.005 ? "$0" : AppleWalletRoom.money(month, "USD")),' \
  "Home's Round-ups line no longer goes through Hide balances"
# What your money earned is Home's own row, and the month never says it too.
deny FeedScreen.swift 'walletMonthLine(WalletDoor.earned.label' \
  "December says what you earned again — Home's list has a row for it"
deny FeedScreen.swift "SpendingReading.shared.latest" \
  "a Spending door is one purchase again — the same row and figure as Activity's"
# The Wallet's own Home, with its doors and cards, stood only on the Mac: the
# phone and the iPad always turn to the feed's Home, an account's transactions
# or a wallet's page before it draws.
deny FeedScreen.swift "func walletHomeDoors|func walletHomeCards|func walletDoor[(]" \
  "the Wallet's older Home doors are back, with no way to reach them"
deny FeedScreen.swift "func walletHomeSections(" \
  "Home's lists are back — the stream is Activity's, the readings Spending's"
guard FeedScreen.swift "walletStream(moves, cap: nil)" \
  "Activity's list is capped again — the page is the list"
deny FeedScreen.swift "ahead: upcoming" \
  "what's ahead is back on Home — Home is only what happened"
guard FeedScreen.swift "let all = visible.live.filter { !promoted.contains(\$0.id) }" \
  "Home's stream no longer drops the rows Coming up holds — a deadline would read as a move"
guard FeedScreen+WalletPages.swift "walletAccountOlder.live.filter" \
  "one account's list stops where the room's read ends, with nothing saying so"
guard FeedScreen+Month.swift "Self.walletMoves(Self.yourMoney(page)).first" \
  "the month before is a followed wallet's, so the page it turns to is empty"
guard FeedScreen+Month.swift "{ walletPickMonth(month) }" \
  "the foot of a month no longer turns the page to the one before"

# ── the card seats' rows, Subscriptions and NFTs under Holdings
# The Wallet's query carries the card seats, and three places must agree on
# which rows those are: the query, the row filter and the safety-net probe. If
# the probe forgets them, every pass reads the card rows as rows the query
# invented and swaps in a Wallet-only fetch, and Home loses every card spend
# with nothing failing (measured on the simulator, 2026-10-01).
guard FeedScreen.swift "RoomAccounts.roomSources(source)" \
  "the Wallet's query or its probe no longer reads RoomAccounts.roomSources — Home loses the card spends"
guard FeedScreen.swift "RoomAccounts.rides(room: source, source: thing.source)" \
  "the room filter drops the card seats' rows — Home loses the card spends"
# Subscriptions reads its OWN fetch (the room's is bounded), runs it from a
# task, and its tile holds subscriptions and nothing else: the
# renewals on its calendar, every plan in its list. What waits on you and the
# dated rows lead Home.
guard FeedScreen.swift ".task(id: walletSubscriptionsKey) {" \
  "Subscriptions no longer refreshes its reading — it stands on whatever was read first"
# What a line of the month is made of comes out under it: a page each said
# the month's own list twice.
guard FeedScreen.swift "MonthRows.shared.toggle(section)" \
  "a line of the month no longer folds out in place"
guard FeedScreen.swift "WalletSubscriptionRow(item: item, renews: true)" \
  "the month's subscriptions no longer say the day each renews: no calendar stands over them"
deny FeedScreen.swift "walletSubscriptionsSections" \
  "Subscriptions is a page again — it is a line of the month"
python3 - "$work/FeedScreen.swift.bare" <<'PY' || fail "drift: Activity no longer reads the moves alone"
import re, sys
src = open(sys.argv[1]).read()
# Activity is the stream (`walletActivitySections`), which
# reads the moves alone (`walletMoves`), never a balance.
act = re.search(r"func walletAccountActivity\(.*?\n    }\n", src, re.S)
# Your own month reads the same moves, the month's alone.
month = re.search(r"func walletMonthSections\(.*?\n    }\n", src, re.S)
ok = act and month \
    and "Self.walletMoves(all + walletAccountOlder" in act.group(0) and "walletStream(moves, cap: nil)" in act.group(0) \
    and "walletStream(Self.walletMoves(walletMonthThings(all)), cap: nil)" in month.group(0)
sys.exit(0 if ok else 1)
PY
# A repeating bill lives on ONE tile: Coming up and Home leave it to Subscriptions.
guard FeedScreen.swift "!SubscriptionsSource.isBill(\$0, now: now)" \
  "Coming up lists a repeating bill again — the same charge on two tiles"
guard FeedScreen.swift ".union(visible.filter { SubscriptionsSource.isBill(\$0) }" \
  "Home's stream lists a repeating bill again — it belongs to Subscriptions"

# **WHAT YOU HOLD IS ON HOME, WITH NO SECOND PAGE (owner, 2026-12-16).** All is
# Linked, then the tokens, the small fold, "N more", then the rest; a place or
# a token opens where it stands; the card is shut when you come back; and it stands
# between the balance and the places, as money that adds up.
python3 - Casberi/Casberi/Screens <<'PY' || fail "drift: Home's holdings card is not Linked, then its tokens, then Positions, NFTs and the goal, or it stands open (2026-12-16)"
import re, sys
d = sys.argv[1]
src = open(d + "/FeedScreen+HomeHoldings.swift").read()
def body(name):
    m = re.search(r"func " + name + r"\(.*?\n    }\n", src, re.S)
    return m.group(0) if m else ""
rows, cards, rest, extras = body("homeAllRows"), body("homeAllCards"), body("homeRestRows"), body("homeHoldingExtras")
def runs(text, keys):
    order = [text.find(k) for k in keys]
    return all(i >= 0 for i in order) and order == sorted(order)
ok = runs(rows, ("homeTokenRows(assets.prefix(shown)", "if fold.more {", "homeRestRows("))
ok = ok and runs(rest, ("drawn.count).dropFirst(shown)", "under $10", "ForEach(extras)"))
# On the money card each of the biggest is a card, and the rest are one card of
# rows: never a card for every token.
ok = ok and runs(cards, ("ForEach(Array(big.enumerated())", "if more {", "homeMoreLine(", "homeRestRows("))
ok = ok and "assets.prefix(shown)" in cards and "HomePlaceCard(" not in rest
# One line stands for the rest, and shuts it again. With cards it is one grey
# card, shut and open, so it never changes from page to card as it opens; as
# rows it stands under them and never among them.
door = body("homeAllDoor")
ok = ok and "homeMoreLine(" in door and "\"Less\"" in door and " more\")" in body("homeMoreLine")
ok = ok and "homeMoreLine(" not in rows and "\"Less\"" not in rows and "HomePlaceCard(band: HomePlaceBand.rest, open: fold.more, last: true, group: true)" in cards and "homeAllDoor(" not in cards
order = [extras.find(k) for k in ("String(localized: \"Positions\")", "WalletSection.nfts.label", "\"Hidden\"")]
ok = ok and all(i >= 0 for i in order) and order == sorted(order)
ok = ok and "openPlace = openPlace == id ? nil : id" in src and "openToken = openToken == id ? nil : id" in src and "chrome.walletScope =" not in re.sub(r"private func homeOpenLinked\(.*?\n    }\n", "", src, flags=re.S)
# Linked is a row of Home's list with its own total, never among the cards or
# in the balance: All is what is in Casberi. A Linked account's line is the one
# door out, its app's transactions.
chat = open(d + "/FeedScreen+HomeChat.swift").read()
head = open(d + "/FeedScreen+HomeHead.swift").read()
ok = ok and "homeLinked" not in cards and "homeLinked" not in rows and "homeAppsUSD" not in body("homeMoreLine")
ok = ok and "ForEach(holders) { homeLinkedAccountRow($0, mask: mask) }" in chat and "case .linked: homeLinkedModule(mask: mask)" in chat
# Back from its page stands on the row again: the place is noted before the
# page opens, or Home comes back at its top.
out = re.search(r"private func homeOpenLinked\(.*?\n    }\n", src, flags=re.S)
ok = ok and out is not None and -1 < out.group(0).find("HomeChat.shared.leaving(.linked)") < out.group(0).find("PageGrow.shared.open(")
ok = ok and "let sum = sides.publicUSD + sides.privateUSD\n" in head and "wallet.offerBalance([.all: pub + priv, .privately: priv, .publicly: pub])" in head
ok = ok and "if !homeApps.isEmpty || !homeLinkedSources.isEmpty { out.insert(.linked) }" in head and "case linked, contacts" not in chat and "homeLandedThreads()" in head
ok = ok and "max(0, shown.totalUSD - homeAppsUSD)" in head and "HomeHoldingLine(name: String(localized: \"Linked\")," in chat
chips = " ".join(open(d + "/FeedScreen+HomeChips.swift").read().split())
ok = ok and "if !active, screen.homeHeadShown { HoldingsFold.shared.land()" in chips
# A chip changes the rows in place: its one scroll is under the veil, still.
ok = ok and chips.count("scrollTo(") == 1 and "withTransaction(instant) { proxy.scrollTo(" in chips
head = open(d + "/FeedScreen+HomeHead.swift").read()
order = [head.find(k) for k in ("homeMoneyWidget()", "homeMoneyCard\n", "homeList(adding")]
ok = ok and all(i >= 0 for i in order) and order == sorted(order)
sys.exit(0 if ok else 1)
PY
# Home's card is one list row, so a context menu on a line inside it answered
# for the whole card: Tacit's ETH offered "Send TAC" (owner, 2026-12-19).
strip_comments "Casberi/Casberi/Screens/FeedScreen+HomeHoldings.swift" > "$work/FeedScreen+HomeHoldings.swift.bare"
deny FeedScreen+HomeHoldings.swift "row.contextMenu" \
  "A token on Home's card long-presses for the whole card again — wear WalletRowMenu"
# A long list is bounded (`homeTokenCap`), past which the searchable sheet.
deny FeedScreen.swift "ForEach(portfolio.positions)" \
  "Holdings lists every token again — on a wallet of forty, Positions are forty rows down"

# The Foundation-only promise: this file must stay compilable without SwiftUI,
# or the harness above cannot run at all.
deny WalletSection.swift "import SwiftUI" "WalletSection imports SwiftUI — it must stay compilable without it, or this harness cannot run at all"

# The shared control must stay generic — a Wallet-shaped assumption inside it
# is the fork a second room asked us to avoid before either shipped.
deny DSSectionSwitcher.swift "WalletSection" \
  "DSSectionSwitcher names WalletSection — it must stay generic over DSSectionScope"

# This harness must stay in verify.sh's hand list (that guard fails the build
# until it is named WITH its reason, which is the part that gets skipped).
# The door, its page's title and its card take the one name (#609): a door
# named Places must not open a page titled The rest.
grep -q 'walletMonthLine(WalletDoor.places.label,' \
  Casberi/Casberi/Screens/FeedScreen+Month.swift \
  || fail "drift: the month's places line no longer takes its name from what stands beside it (#609)"
# Places has no page: its names come out under its line, each opening its
# charges, and the month's own list under the card is the history.
grep -q 'PlaceWords(places: page.places, total: page.rest, mask: mask) { feedSheet = .spendingPlace($0) }' \
  Casberi/Casberi/Screens/FeedScreen+Month.swift \
  || fail "drift: the month's Places line no longer opens its places under it"
if grep -q 'String(localized: "History")' Casberi/Casberi/Screens/FeedScreen+WalletPages.swift; then
  fail "drift: Places lists its charges on a page again — the month lists them already"
fi

grep -q "wallet-section-selftest.sh" "$VERIFY" \
  || fail "not wired into verify.sh — the completeness guard requires it, with its reason"


deny FeedScreen.swift "balanceRange" \
  "the window is back on FeedScreen as balanceRange — the box, keyed on its total, never saw it change"

# ── two windows, 7d and 30d ──────────────────────────────────────
# The whole-record window ("Followed") is deleted; 30d is offered only once
# the record reaches past the week, so the two chips never draw one line.
deny WalletPortfolio.swift "case watched" \
  "the whole-record window is back in WalletRange — 7d and 30d only"
guard WalletPortfolio.swift 'case month = "30d"' \
  "WalletRange lost its 30d window"
guard WalletPortfolio.swift "first.at < Date.now.addingTimeInterval(-WalletRange.week.span)" \
  "30d is offered over a record the week already shows whole — two chips, one line, a dead choice"
# (The activity chart's own guard went with the chart.)
# (The chart's `chartHeight(chips:)` budget, and the guard that its predicate
# stayed the chips' own gate, went too: a flexing drawing reserves
# nothing, so there is no second answer for the chips to disagree with.)
guard DSChip.swift "if ranges.count > 1" \
  "the chips' own draw gate moved — every budget above spells this predicate and would now be asking the wrong question"

# **ACCOUNTS LEADS OVERVIEW AND ADDS FROM ITS HEADER (user: "we
# need a way while in wallet to be able to add accounts there same way like in
# feed you can add stuff to follow").** The Wallet's one add door was the
# accounts menu's first row, in the tray behind the face on the phone. Now
# Overview's first row counts the accounts, the Accounts list stands under
# Overview, and its header's + is the Feed's with two rows — Follow a wallet
# (the tray) and Connect an app (the catalogue on its Wallet card) — the same
# two the Feed's Wallet section offered (it grew; that section is deleted,
# and the menu is the Accounts header's alone). The list
# is Following, a door on Home: your own account apart (it is Your account's),
# every other account a row with its Rename and Unfollow.
# Following is a row of Home that opens in place, and each wallet has its own
# page. A page listing them said the row a second time.
deny FeedScreen.swift "walletFollowingPage" \
  "Following is a page again, beside Home's row that lists the same wallets"
grep -q -- 'guard stage == .follow else { return false }' Casberi/Casberi/Screens/HomeAddChat.swift \
  && grep -q -- 'close { chrome.landOnAccount(address) }' Casberi/Casberi/Screens/HomeAddChat.swift \
  || fail "drift: a wallet you follow no longer opens from the +'s Wallets, the one list of them (2026-12-23)"
grep -q -- 'id: "stop", word: String(localized: "Unfollow"), glyph: "minus.circle")' Casberi/Casberi/Screens/FeedScreen+Followed.swift \
  || fail "drift: a followed wallet's page lost Unfollow"
# The switch: three words, Following lit for any wallet you follow, its lit
# word a way back (a second tap on Following leaves one wallet for all).
guard WalletWhose.swift "case yours, following, everything" \
  "the switch lost a word"
guard WalletWhose.swift 'case .everything: return String(localized: "All")' \
  "the switch says Everything again; it is All"
# No followed wallet, no switch: All alone, unlabelled.
guard WalletWhose.swift "guard hasFollowing else { return \[.everything\] }" \
  "the switch offers Yours · All with nothing followed again"
guard WalletWhose.swift "guard hasFollowing else { return nil }" \
  "a launch with nothing followed opens on Yours again, leaving out cash and exchanges"
guard FeedScreen+WalletRoom.swift "if none { WalletWhoseSwitch.settleUnfollowed(chrome) }" \
  "unfollowing the last wallet strands the Wallet on Yours with no switch"
# Nothing draws a Yours, Following, All choice, and no scope stands for every
# wallet you follow at once: Home is your money, Following is Home's row.
deny FeedScreen.swift "walletOnFollowing" \
  "a Following scope is read again, with nothing that can turn it on"
# A door is a section's name with a figure: the glyph in the head
# column, the name at the section rung, the figure at its peer rung, one pitch,
# no line. Every page's doors come from this one row, so the rule is held here
# and nowhere else.
guard FeedScreen.swift ".frame(width: DSRoomChassis.headGlyph)" \
  "the door's glyph left the header's column"
guard FeedScreen.swift ".dsText(.heading24)" \
  "a door's name is no longer the section rung"
deny FeedScreen.swift "lineTone:" \
  "a door carries a line again (a door has no line; its state is the figure's ink)"
# Each row says what the wallet did since you looked and opens
# the wallet's own page (`followed-since-selftest.sh` holds the words).
grep -qF 'HomeChatMore(items: quiet) { slot in walletFollowedRow(slot) {' Casberi/Casberi/Screens/FeedScreen+HomeChat.swift \
  || fail "drift: Home's Following row no longer lists the accounts you follow"
guard FeedScreen.swift "chrome.openFollowedWallet(address)" \
  "a followed wallet's row no longer opens its page"
# A follow landed on the Wallet's Home picked to the account, which the phone
# draws as the rail's six cards (2026-12-16).
grep -q 'chrome.landOnAccount(landOn)' Casberi/Casberi/Screens/WalletFollowSheet.swift \
  && grep -q 'if followedPickOnHome { chrome.landWallet(on: .followedWallet)' Casberi/Casberi/Shell/MainSurface.swift \
  || fail "drift: a followed account lands on the Wallet's old Home again, not its own page"
guard FeedScreen+WalletHome.swift "glyph: ScopeTileGlyph.wallets) { homeAdd(.follow) }" \
  "the Accounts header's + no longer raises Follow a wallet"
guard FeedScreen+WalletHome.swift "route.present(.apps)" \
  "Connect an app no longer lands on the catalogue"
# Following is wallets only, and what rode a wallet leaves with it (
# user: "i'm nto following any wallets so why would it show Safe").
guard FeedScreen+WalletPages.swift "!Self.isYourAccount(slot.id) && !RoomAccounts.isSeat(slot.id)" \
  "Following lists the apps the Wallet folded in again — a connected Safe reads as followed"
WATCHING="Casberi/Casberi/Screens/WalletWatching.swift"
strip_comments "$WATCHING" > "$work/WalletWatching.swift.bare"
guard WalletWatching.swift "let dropped = dropRiders(of: gone, context: context, bridges: bridges)" \
  "an unfollow no longer drops what rode the wallet — Privy and Safe outlive it"
guard WalletWatching.swift "SafeBridge.forgetUnfollowed(context: context)" \
  "an unfollow leaves the Safes it led to until the next launch again"
guard FeedScreen+Scroll.swift "if category == Self.accountsName {" \
  "the Accounts header lost its +"
guard FeedScreen+Scroll.swift "adds = walletAccountAdds" \
  "the Accounts header's + draws its own rows instead of the one menu"

echo "  ok   drift guards: mount, gate, publication, clear, dot, scopes, generic control, crown chip budget, accounts"
echo "✓ wallet sections: order, presence, resolve, shows, labels, 11 mutations, drift guards"
