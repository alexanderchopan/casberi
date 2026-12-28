#!/bin/zsh
# fresh-open.sh — does a brand-new install open and stay open? Nobody holding.
#
#   fresh-open.sh <Casberi.app> [<opens>]   (3 opens, about two minutes)
#   fresh-open.sh --self-test
#
# On 2026-12-23 a fresh install could close itself seconds after its first
# open, and no nightly could have seen it: verify.sh reinstalls over the data
# already there, and the journeys open straight into the demo. So each open
# here starts from nothing: the app, its app group and its keychain are
# removed, then it is installed, opened and watched, then opened once more.
# Odd opens arrive as a person does, through the first screen; even ones skip
# it (`-onboarded YES`), which on a simulator also lays the sample rows.
#
# It fails when the app closes or a crash report names this simulator. That
# crash was a race, so a clean run is evidence, not proof.
#
# IT EMPTIES THE SIMULATOR IT RUNS ON, so it takes no udid: only the nightly's
# own, found by name. "Casberi Test Money" holds the only keys to real money.
set -uo pipefail
cd "$(dirname "$0")/.."
SIM="Casberi Nightly"
BUNDLE=com.casberi.app
FIRST="${FRESH_FIRST:-25}"    # the first screen's film, its lift, and Home filling
AGAIN="${FRESH_AGAIN:-8}"

# only_nightly: the udid of the one simulator named exactly $SIM, from `simctl list devices -j` on stdin.
only_nightly() { python3 -c '
import json, sys
hits = [d["udid"] for ds in json.load(sys.stdin)["devices"].values() for d in ds if d["name"] == sys.argv[1] and d.get("isAvailable")]
print(hits[0]) if len(hits) == 1 else sys.exit(1)' "$SIM"; }

# reports <folder> <marker file> <udid>: crash reports newer than the marker that name this simulator.
reports() { find "$1" -maxdepth 1 -name 'Casberi-*.ips' -newer "$2" -exec grep -l -- "$3" {} + 2>/dev/null; }

# stays <pid> <seconds>: whether the process is still there after all of them.
stays() { local i; for (( i = 0; i < $2; i++ )); do kill -0 "$1" 2>/dev/null || return 1; sleep 1; done; kill -0 "$1" 2>/dev/null; }

if [[ "${1:-}" == --self-test ]]; then
  T=$(mktemp -d); bad=0
  list() { print -r -- "{\"devices\":{\"r\":[$1]}}"; }
  dev() { print -r -- "{\"name\":\"$1\",\"udid\":\"$2\",\"isAvailable\":true}"; }
  [[ $(list "$(dev 'Casberi Test Money' M),$(dev 'Casberi Nightly' N)" | only_nightly) == N ]] || { echo "✗ the nightly's simulator was not found"; bad=1; }
  list "$(dev 'Casberi Test Money' M),$(dev 'Casberi Nightly backup' B)" | only_nightly >/dev/null && { echo "✗ another simulator would have been emptied"; bad=1; }
  list "$(dev 'Casberi Nightly' N),$(dev 'Casberi Nightly' O)" | only_nightly >/dev/null && { echo "✗ two of the name, and one was picked"; bad=1; }
  echo "Devices/OLD/data" > "$T/Casberi-old.ips"; touch -t 202001010000 "$T/Casberi-old.ips"; touch -t 202101010000 "$T/mark"
  echo "Devices/THEIRS/data" > "$T/Casberi-theirs.ips"
  [[ -z $(reports "$T" "$T/mark" MINE) ]] || { echo "✗ another simulator's crash was counted"; bad=1; }
  echo "Devices/MINE/data" > "$T/Casberi-mine.ips"
  [[ $(reports "$T" "$T/mark" MINE) == *mine.ips ]] || { echo "✗ this simulator's crash was missed"; bad=1; }
  [[ -z $(reports "$T" "$T/mark" OLD) ]] || { echo "✗ an old crash was counted"; bad=1; }
  sleep 30 & P=$!; stays $P 1 || { echo "✗ an open app read as closed"; bad=1; }
  { kill $P; wait $P; } 2>/dev/null; stays $P 1 && { echo "✗ a closed app read as open"; bad=1; }
  rm -rf "$T"
  (( bad )) || echo "✓ fresh-open: every planted case caught"
  exit $bad
fi

APP="${1:-}"; OPENS="${2:-3}"
[[ -d $APP ]] || { echo "✗ no app at \"$APP\""; exit 1; }
U=$(xcrun simctl list devices -j | only_nightly) || { echo "✗ there is not exactly one simulator named \"$SIM\""; exit 1; }
OUT="scripts/output/fresh-open-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$OUT"
touch "$OUT/started"
"${0:A:h}/sim-turn.py" hold $$ "$U" || exit 1
xcrun simctl bootstatus "$U" -b >/dev/null 2>&1

empty() {
  local group
  xcrun simctl terminate "$U" $BUNDLE >/dev/null 2>&1
  # The app group outlives an uninstall, as does the keychain, with the account in it.
  group=$(xcrun simctl get_app_container "$U" $BUNDLE group.com.casberi.app 2>/dev/null)
  xcrun simctl uninstall "$U" $BUNDLE >/dev/null 2>&1
  [[ "$group" == *"/Devices/$U/"*/AppGroup/* ]] && rm -rf "$group"
  xcrun simctl keychain "$U" reset >/dev/null 2>&1
}

fail=0
for (( n = 1; n <= OPENS; n++ )); do
  empty
  xcrun simctl install "$U" "$APP" || { echo "✗ open $n: the app did not install"; exit 1; }
  how="through the first screen"; args=()
  (( n % 2 )) || { how="past the first screen"; args=(-onboarded YES); }
  for turn in first again; do
    secs=$FIRST; [[ $turn == again ]] && secs=$AGAIN
    PID=$(xcrun simctl launch "$U" $BUNDLE $args 2>/dev/null | awk '{print $2}')
    if [[ -z $PID ]] || ! stays "$PID" "$secs"; then
      echo "✗ open $n ($how, $turn): the app closed"; fail=1; break
    fi
    xcrun simctl io "$U" screenshot "$OUT/open-$n-$turn.png" >/dev/null 2>&1
    xcrun simctl terminate "$U" $BUNDLE >/dev/null 2>&1
  done
done
sleep $(( fail ? 15 : 3 ))   # a crash report took 12 s to land, measured
for r in ${(f)"$(reports ~/Library/Logs/DiagnosticReports "$OUT/started" "$U")"}; do echo "✗ crash report: $r"; fail=1; done
(( fail )) || echo "✓ a fresh install opened and stayed open, $OPENS of $OPENS"
echo "Fresh installs: shots in $OUT"
exit $fail
