#!/bin/zsh
# touched-selftests.sh — before a commit, run the self-tests that read what it
# changes (owner, 2026-12-18: "when a commit touches a file, run the
# self-tests that read that file").
#
# WHY. A self-test pins exact lines of the code it guards, so a refactor that
# moves those lines turns it red, and nothing said so until the next full
# verify: five went red on the 4.0.6 ship (2026-12-18), and the history shows
# about twenty more. Run here, the one who moved the line is told while the
# change is still in their hands.
#
# WHAT. The harnesses `verify.sh` registers, those that name a staged path
# (the same extraction as `support/harness-key.py`, which keys verify's
# cache) or are staged themselves. One whose inputs are unchanged since it
# passed is skipped, as verify skips it; a real pass writes verify's stamp, so
# the next verify skips it too. Run under `selftest-lock.sh`, so it queues
# behind other sessions' self-tests rather than overloading the machine.
#
# Installed as the pre-commit hook (`scripts/install-hooks.sh`). It reads the
# index git commits from, so a temp-index commit (GIT_INDEX_FILE) checks what
# it stages, not the live index. SKIP_TOUCHED=1 skips it for one commit.
#
# Usage: scripts/touched-selftests.sh [--self-test] [path ...]
#   paths default to the staged ones.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# The harnesses a set of paths touches: registered in verify.sh, and naming
# one of the paths (or being one).
select_for() {
  python3 - "$ROOT" "$@" <<'PY'
import os, re, sys
sys.path.insert(0, os.path.join(sys.argv[1], "scripts", "support"))
import importlib.util
spec = importlib.util.spec_from_file_location("hk", os.path.join(sys.argv[1], "scripts/support/harness-key.py"))
hk = importlib.util.module_from_spec(spec); spec.loader.exec_module(hk)
root, paths = sys.argv[1], set(sys.argv[2:])
verify = open(os.path.join(root, "scripts/verify.sh"), encoding="utf-8").read()
registered = re.findall(r'^harness "[^"]*" "[^"]*" "([^"]+)"', verify, re.M)
for h in registered:
    full = os.path.join(root, h)
    if not os.path.isfile(full):
        continue
    if h in paths or paths & set(hk.inputs_for(full, root)):
        print(h)
PY
}

if [[ "${1:-}" == --self-test ]]; then
  bad=0
  got=("${(@f)$(select_for Casberi/Casberi/Screens/CorpusFloor.swift)}")
  (( ${got[(Ie)scripts/feed-seam-selftest.sh]} )) \
    && print "  ✓ a staged source selects the self-test that reads it" \
    || { print "  ✗ CorpusFloor.swift did not select feed-seam-selftest.sh: ${got[*]}"; bad=1; }
  got=("${(@f)$(select_for scripts/dock-selftest.sh)}")
  (( ${got[(Ie)scripts/dock-selftest.sh]} )) \
    && print "  ✓ a staged self-test selects itself" \
    || { print "  ✗ a staged self-test was not selected"; bad=1; }
  got="$(select_for docs/nothing-reads-this.md)"
  [[ -z "$got" ]] \
    && print "  ✓ a path nothing reads selects nothing" \
    || { print "  ✗ an unread path selected: $got"; bad=1; }
  # A failing harness fails the run: a throwaway one, registered nowhere,
  # run through the same runner.
  tmp=$(mktemp -d); print -r -- '#!/bin/zsh
exit 3' > "$tmp/fails.sh"; chmod +x "$tmp/fails.sh"
  if TOUCHED_ONLY="$tmp/fails.sh" "$0" >/dev/null 2>&1; then
    print "  ✗ a failing harness let the commit through"; bad=1
  else
    print "  ✓ a failing harness stops the commit"
  fi
  rm -rf "${tmp:?}"
  print "touched-selftests self-test: $([[ $bad == 0 ]] && print OK || print FAILED)"
  exit $bad
fi

[[ -n "${SKIP_TOUCHED:-}" ]] && { print "touched-selftests: skipped (SKIP_TOUCHED)"; exit 0; }

typeset -a TODO
if [[ -n "${TOUCHED_ONLY:-}" ]]; then
  TODO=("$TOUCHED_ONLY")          # the self-test's own probe
else
  typeset -a PATHS
  if (( $# )); then PATHS=("$@"); else PATHS=("${(@f)$(git diff --cached --name-only --diff-filter=ACMR)}"); fi
  PATHS=(${PATHS:#})
  (( ${#PATHS} )) || exit 0
  typeset -a PICKED
  PICKED=("${(@f)$(select_for "${PATHS[@]}")}")
  PICKED=(${PICKED:#})
  (( ${#PICKED} )) || exit 0

  # Skip what verify's cache already holds as passed with these inputs.
  cache="${VERIFY_CACHE_DIR:-$HOME/Library/Caches/casberi-verify/harness}"
  mkdir -p "$cache"
  typeset -A KEY
  while IFS=$'\t' read -r name k cnt; do
    (( cnt > 0 )) && KEY[$name]="$k"
  done < <(python3 "$ROOT/scripts/support/harness-key.py" ${PICKED[@]/#/$ROOT/} 2>/dev/null || true)
  for h in "${PICKED[@]}"; do
    nm="${h:t}"
    [[ -n "${KEY[$nm]:-}" && -f "$cache/$nm.${KEY[$nm]}" ]] && continue
    TODO+=("$ROOT/$h")
  done
  (( ${#TODO} )) || { print "touched-selftests: ${#PICKED} self-test(s) read this change, all unchanged since they passed"; exit 0; }
fi

OUT=$(mktemp -d)
print "touched-selftests: running ${#TODO} self-test(s) that read this change…"
export OUT
{ for s in "${TODO[@]}"; do print -r -- "$s"; done } \
  | "$ROOT/scripts/selftest-lock.sh" xargs -P 6 -I{} zsh -c '
      s="$1"; b="${s:t:r}"
      "$s" > "$OUT/$b.log" 2>&1; print $? > "$OUT/$b.rc"' _ {}

bad=0
for s in "${TODO[@]}"; do
  b="${s:t:r}" nm="${s:t}"
  rc=$(<"$OUT/$b.rc" 2>/dev/null) || rc=99
  if [[ "$rc" == 0 ]]; then
    print -P "  %F{green}✓ $b%f"
    [[ -n "${KEY[$nm]:-}" ]] && : > "$cache/$nm.${KEY[$nm]}"
  else
    bad=$((bad+1))
    print -P "  %F{red}✗ $b%f"
    grep -m3 "✗" "$OUT/$b.log" | sed 's/^/      /'
  fi
done
rm -rf "${OUT:?}"
if (( bad )); then
  print -P "%F{red}✗ $bad self-test(s) that read this change failed. Fix the code or repin the test, then commit again (SKIP_TOUCHED=1 skips this once).%f"
  exit 1
fi
exit 0
