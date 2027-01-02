#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Service identity (one identity per service), compiled AS SHIPPED.
#
# `Model/ServiceIdentity.swift` is Foundation-only and compiles WHOLE. It says
# which mark a shop wears and which site is an app's own, and a wrong answer
# looks exactly like a right one:
#
#   • "Netflix.com" / "CLAUDE.AI" no longer matched, because the web suffix
#     stopped coming off
#   • a provider an app merely reads THROUGH opened as the app's website
#   • a mailbox provider naming a service
#   • a domain two apps share handed to whichever was listed last
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/ServiceIdentity.swift"
SITES="Casberi/Casberi/Model/AppHomepages.swift"
MARK="Casberi/Casberi/Screens/MerchantFace.swift"
VERIFY="scripts/verify.sh"
for f in "$SRC" "$SITES" "$MARK"; do
  [[ -f "$f" ]] || { print -u2 "✗ $f not found"; exit 1; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() { print -u2 "✗ $1"; exit 1; }

cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}

typealias S = ServiceIdentity

// The catalogue, as `AppHomepages.derived` builds it: every offer's name,
// and the hosts its bridge reaches, by the same name (`NetworkReach`).
let offers = ["Claude", "Linear", "Notion", "Apple Music", "Markets", "Gmail", "Wallet",
              "Hugging Face", "GitHub", "ETHBEAT", "Walletbeat", "Cal.com", "Binance",
              "Polar", "Polar.sh"]
let hosts: [String: [String]] = [
    "Linear": ["api.linear.app"],
    "Notion": ["api.notion.com"],
    "Markets": ["query1.finance.yahoo.com", "api.coinpaprika.com"],
    "Gmail": ["imap.gmail.com"],
    "Wallet": ["api.zerion.io", "eth-mainnet.g.alchemy.com"],
    "Hugging Face": ["huggingface.co"],
    "GitHub": ["api.github.com", "github.com"],
    "ETHBEAT": ["ethbeat.org", "raw.githubusercontent.com"],
    "Walletbeat": ["raw.githubusercontent.com", "walletbeat.eth.limo"],
    "Cal.com": ["api.cal.com"],
    "Binance": ["api.binance.com", "api.binance.us"],
    // Two apps both named for one domain.
    "Polar": ["api.polar.sh"],
    "Polar.sh": ["polar.sh"],
    "Saved links": ["the site you saved"],
]
let byDomain = S.domains(offers: offers, hosts: hosts)

// ── Names: whole and exact ────────────────────────────
check(S.names("  CLAUDE.AI ") == ["claude.ai", "claude"], "a name is trimmed, lowercased, and tried again without a web suffix")
check(S.names("Netflix.com") == ["netflix.com", "netflix"], "Netflix.com is also netflix")
check(S.names("iCloud+") == ["icloud+"], "a name with no suffix has one form")
check(S.names("Plan v1.2") == ["plan v1.2"], "a dot before digits is not a web suffix")

// ── Domains ──────────────────────────────────────────────────────────────
check(S.registrable("api.linear.app") == "linear.app", "a host reduces to its registrable domain")
check(S.registrable("changelog@Mail.Linear.App") == "linear.app", "a mailbox reduces to its domain's")
check(S.registrable("https://www.netflix.com/account?x=1") == "netflix.com", "a link reduces to its host's")
check(S.registrable("news.shop.co.uk") == "shop.co.uk", "a two-level suffix keeps three labels")
check(S.registrable("co.uk") == nil, "a bare suffix is nobody's")
check(S.registrable("mail.thing.co.il") == "thing.co.il" && S.registrable("x.com.ph") == nil,
      "a suffix this file does not list reduces to nothing, never to the suffix")
check(S.registrable("the site you saved") == nil, "prose is not a host")
check(S.registrable("192.168.1.10") == nil && S.registrable("localhost") == nil, "an address or one label is not a domain")
check(byDomain["linear.app"] == "Linear" && byDomain["notion.com"] == "Notion",
      "an app is known by its own domain")
check(byDomain["huggingface.co"] == "Hugging Face", "spacing in the app's name does not hide its domain")
check(byDomain["cal.com"] == "Cal.com", "an app named for its site is known by it")
check(byDomain["binance.com"] == "Binance" && byDomain["binance.us"] == "Binance",
      "an app may be known by more than one domain")
check(byDomain["yahoo.com"] == nil && byDomain["zerion.io"] == nil
          && byDomain["alchemy.com"] == nil && byDomain["coinpaprika.com"] == nil,
      "a provider a seat reads through never names the seat")
check(byDomain["gmail.com"] == nil, "a mailbox provider's domain names nobody")
check(byDomain["githubusercontent.com"] == nil, "a host two apps reach names neither")
check(byDomain["polar.sh"] == nil, "a domain two apps are both named for names neither")

if failures > 0 { print("\(failures) assertion(s) failed"); exit(1) }
print("  ok   names, domains")
SWIFT

build() { swiftc -Onone -o "$work/run" "$1" "$work/main.swift" 2>"$work/err" || return 1 }

cp "$SRC" "$work/ServiceIdentity.swift"
build "$work/ServiceIdentity.swift" || { cat "$work/err"; fail "the shipped source does not compile"; }
"$work/run" || fail "assertions failed against the shipped source"

mutate() {
  local why="$1" expr="$2"
  cp "$SRC" "$work/m.swift"
  perl -0pi -e "$expr" "$work/m.swift"
  cmp -s "$SRC" "$work/m.swift" && fail "mutation matched nothing: $why"
  # A mutation that no longer compiles proves nothing about the assertions.
  build "$work/m.swift" || { cat "$work/err"; fail "mutation does not compile: $why"; }
  if "$work/run" >/dev/null 2>&1; then
    fail "mutation SURVIVED — $why"
  fi
  echo "  ok   catches  $why"
}

mutate "the web suffix not stripped" \
  's/\n\s*out\.append\(String\(name\[\.\.<dot\]\)\)/\n            _ = dot/'
mutate "a provider a seat reads through names the seat" \
  's/own\.contains\(compact\(label\(ofDomain: domain\)\)\)/own.count >= 0/'
mutate "a mailbox provider's domain names a service" \
  's/!(ServiceIdentity\.)?mailboxDomains\.contains\(domain\)/domain.count > 0/g'
mutate "a shared domain handed to the last app listed" \
  's/for domain in shared \{ byDomain\[domain\] = nil \}/_ = shared/'
mutate "an unlisted two-level suffix reduced to the suffix" \
  's/if genericSecondLevels\.contains\(labels\[labels\.count - 2\]\) \{ return nil \}//'

# Wiring: the Website button and a shop's mark read this one rule.
grep -qF "ServiceIdentity.domains(offers: BridgeCatalog.allOffers" "$SITES" \
  || fail "drift: an app's own site no longer comes through ServiceIdentity"
grep -qF "ServiceIdentity.names(" "$MARK" \
  || fail "drift: a shop's mark no longer matches through ServiceIdentity.names"
grep -q "service-identity-selftest.sh" "$VERIFY" \
  || fail "not wired into verify.sh — the completeness guard requires it, with its reason"

echo "✓ service identity: names, domains, 5 mutations"
