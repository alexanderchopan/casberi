# The verification pipeline — audits, harnesses, perf

Moved out of `CLAUDE.md` on 2026-09-05 so the always-loaded file stays a rule sheet.
Every entry below is **verbatim** as it was written — nothing was summarised, shortened or dropped.
`CLAUDE.md` carries a one-line index pointing here, keyed by the hook flag or the entry title.

- **Mac parity gate (`verify.sh` step 1b, 2026-08-12):** after the iOS build, `verify.sh` COMPILES Mac Catalyst and hard-fails on any error. Until this landed the pass built iOS Simulator alone, so a mobile change that broke Catalyst went out green and was caught only by `verify-mac.sh` — a **LaunchAgent driving a real GUI app, so a closed lid means the night is SKIPPED, not queued** — or by a failing archive at ship time. Twenty-two files carry a `#if targetEnvironment(macCatalyst)` branch no iOS build ever compiles, and the ReownAppKit `platformFilter = ios` in the pbxproj (without it Catalyst dies on `'NSColor' is not a member type of class 'ReownAppKit.AppKit'`, measured 2026-08-01) is one careless project edit from gone with nothing else asserting it. **COMPILE ONLY, and that ceiling is the point** — it proves the Mac still BUILDS, never that it still WORKS; running it stays `verify-mac.sh`'s job and none of that script's plumbing transfers. Its OWN derivedData (`CasberiCatalystDD`), never `$DD`: a shared dir makes the two builds evict each other's module cache so every pass goes cold. Gates on xcodebuild's own exit, not on a bundle existing (verify-mac's 2026-08-01 lesson — an incremental dir keeps yesterday's bundle around). **Deliberately NOT spelled `xcodebuild … | grep error:` the way `verify-mac.sh` spells it**: that script runs `set -uo pipefail` and this one `set -euo pipefail`, so there a SUCCESSFUL build is what kills the run — grep matches nothing, exits 1, pipefail hands it to `set -e`. Measured 2026-08-12: **101s cold from an empty dir, 72s warm** (the warm number is the per-run cost). `SKIP_CATALYST=1` skips it, the `LAUNCH_CYCLES=0` hatch; it sits BEFORE the `--build-only` exit, so that flag is now a both-platform compile gate. Proven able to fail, since a check that cannot fail proves nothing: a `#if targetEnvironment(macCatalyst)` type error builds iOS clean (exit 0, 0 errors) while this goes red — green on iOS, broken on Mac, the entire class it exists for.

- **`verify.sh` runs `verify-mac.sh` IN PARALLEL and gates on it (user rule, 2026-08-21 — the two passes being separate was discovered, not chosen).** Launched in the background at the top of the pass (log: `<out>/verify-mac-parallel.log`), waited on as the LAST step: a red Mac run fails `verify.sh`, so one green now means BOTH platforms RUNNING, not just the Catalyst compile above. Wall time is max(iOS, Mac) and the Mac side (build + cold launches + probes + perf) is usually the long pole. Safe concurrently by construction, not hope: the derivedData dirs never overlap (`CasberiDD`/`CasberiCatalystDD` vs `CasberiMacDD`), every harness scratches through `mktemp`, and `verify-mac.sh` never touches the simulator; `LAUNCH_CYCLES`/`SKIP_LIVE`/`VERIFY_NO_CACHE` propagate through the environment, so one knob tunes both. `SKIP_MAC=1` opts out; `--build-only` never launches it (that flag is the compile gate and already covers the Mac half). Two edges handled and SAID rather than silent: if a `verify-mac.sh` is already running (the nightly, another session) the launch is skipped — a second run against the same `CasberiMacDD` would fight its build DB — and the closing line states the pass did NOT certify the Mac, repeated at the end because the launch-time note scrolled away fifteen minutes earlier; and an iOS failure REAPS the parallel Mac run (pid-scoped kill, never a bare pkill — `nightly-mac.sh`'s person-is-using-the-app lesson) since its verdict would describe a tree about to change. Proven able to fail before landing: a scratch mirror of the exact plumbing ran green-green, mac-red-fails-the-pass, iOS-red-reaps-no-orphan, and both skip paths. `nightly-mac.sh` still calls `verify-mac.sh` directly and is unaffected.

- **Mac parity audit (`scripts/mac-parity-audit.py`, 2026-08-12):** the drift a Catalyst COMPILE cannot see, and the answer to "must I flag new features for Mac parity" — **no**. Three checks, each derived from a REGISTRY IN THE SOURCE rather than a hand list, so a new screen/capability/shortcut is covered the day it lands. Static, self-tested (11 fixtures), in `verify.sh`; `verify-mac.sh` picks it up with no line of its own, because it is named `*-audit.py` and that script now discovers. **(1) Swept screens** — every `case "<host>"` in `RootShell.route(_:)` is a screen a deep link reaches, so both sweeps must open it or it goes in `KNOWN_UNSWEPT` with a reason. Found on its first run that **`casberi://settings` was swept on the Mac and never on iOS**: the screen carrying the privacy copy, the sync toggle and both delete verbs had no iOS screenshot in any automated pass (fixed by sweeping it, not exempting it). Three hosts are exempt with reasons: `brief` (it STREAMS for ~20-25s, so a 4s shot photographs a skeleton and certifies it as the screen), `person` (needs a handle already in the corpus) and `thing` (needs a real id; `-openThing` is its headless door). **Hosts on ONE `case` line are ONE screen** — `case "account", "apps":` is the catalog by its old name and its new one — and the first cut counted spellings instead, reporting `casberi://apps` unswept on both platforms while both sweeps were opening it as `casberi://account`; that false positive is now pinned by a self-test, since a lint that cries wolf gets turned off within a week. **(2) Entitlement decisions** — every key in a target's iOS entitlements must have a DECISION in its Catalyst sibling, present or in `KNOWN_IOS_ONLY` with a reason. NOT "must match": HealthKit/HomeKit/FinanceKit are unavailable on macOS by Apple's own declaration, so demanding equality demands a lie. This is the check with the longest fuse — an undecided capability costs nothing until a **signed Catalyst archive fails at ship time**, weeks later. **(3) The digit shortcuts** — ⌘1–⌘9 must stay positional against `chipOrder` (what the strip SHOWS, folded) and must resolve a folded category before writing `FeedFilter.source`; the raw write lands a category name where no predicate matches it, so the room is empty forever while the chip lights up as if it worked. **Mutation-proven against the real tree, not just fixtures**: one `case "vault":` added to the router is flagged on BOTH platforms, and one new key in `Casberi.entitlements` is flagged as undecided. **What it deliberately does NOT check** (compile parity plus these three is not "the Mac works"): a screen pushed via `HomeRoute.Node` rather than a deep link, a touch-only gesture with no pointer/keyboard path, and whether a swept screen actually looks right — the sweep proves a window mounted and painted >20KB, never that it painted the correct thing.

- **Slow self-tests run in the batch, not at each commit (`scripts/touched-selftests.sh`, 2026-12-23, owner: "i'd rather run it for all in a batch for sessions not each session separately").** The commit hook (2026-12-18) ran every self-test that reads a staged file, so each session touching a private-money file waited eleven minutes for the same harness. It now leaves any self-test whose last recorded wall time is over 120 s to the nightly (cache off) and to the verify before a ship, and names it as it does; the rest still run at the commit, so a moved line is still told to whoever moved it. The time is the harness's own, in the cache's `durations/`, written by verify and by the hook: no list by hand, and a harness never timed is run. Nine of 228 were over the line that day. The cost is that a slow self-test broken in the afternoon is found that night or at the ship. `TOUCHED_SLOW=<s>` moves the line, `TOUCHED_ALL=1` runs them at the commit.
- **The two verify scripts each ran checks the other didn't, and both are now provably complete (2026-08-12).** Found while answering "does verify.sh keep Mac in parity"; the answer was no, and the drift ran BOTH ways because each script hand-copied the other's list. `verify-mac.sh` hand-listed **7** static audits while `verify.sh` ran 15, so `cloudkit-schema`, `design-motion`, `design-ramp`, `face-ramp`, `localization`, `prd-index`, `query-count-signal`, `setup-copy` and `demo-selftest` had **never run on that platform** while the pass printed "static audits ✓". It DISCOVERS them now — `scripts/*-audit.{py,sh}` is the registry, so the naming convention wires a new check in the day it lands (3 pre-convention names are listed explicitly; name a new one `*-audit.py` and it needs no line at all), and `--self-test` is REQUIRED of every discovered one rather than optional, since a check that can't demonstrate it catches anything certifies nothing. 16 audits, 9.5s. Conversely **7 self-tests had never run in `verify.sh`** — `address-safety`, `chatimport`, `claudecode`, `cursor-room`, `frontpage`, `keccak256`, `wallet-viz` — so the MAC pass had strictly more logic coverage than the iOS one; all seven now run, each with the comment saying what silent wrong answer it catches. **`verify.sh` keeps a HAND LIST on purpose and guards it instead of globbing** (step "Self-test completeness"): the comment above each harness is the only written record of why it exists, and a glob would run the same checks while throwing all of that away — so it is `catalog-sync.sh`'s shape, a curated set that must be provably complete. A new `*-selftest.sh` fails the pass until it is named WITH its reason, which is the point, because the reason is the part that gets skipped when nothing enforces it.

- **The pure-logic harnesses run at once, and an unchanged one is not re-run (PERF, 2026-08-19). Measured on full green passes: 32.8min → 15.2min → 3.6min.** Asked why a pass takes so long, the answer was not "the standard cost of good tests": the 51 harnesses in `verify.sh` are ~600 optimizing `swiftc` runs (each compiles its file WHOLE and mutation-tests it by editing a scratch copy and recompiling), and they ran **strictly one at a time on one core of eight**, with no caching — a phase that grew linearly with every harness added and had never been revisited since it was a handful. **(1) They run concurrently now** (`run_harnesses`, `xargs -P $(sysctl -n hw.ncpu)`), which is safe as a MEASURED property rather than a hope: every harness allocates its scratch through `mktemp`, so no two can collide on a path. **It is STILL A HAND LIST** — each `harness "…" "…" "scripts/x-selftest.sh" "…"` line names its script literally, so the "Self-test completeness" guard still finds it by grep and the comment above each line (the only written record of why that check exists) is untouched; a glob would run the same checks while throwing all of that away. **THE TRAP, paid for and worth remembering for any zsh script: job control is OFF in a non-interactive zsh, so `jobs -r` reports NOTHING** — the first cut used a `jobs -r` slot loop, which therefore degraded silently to "launch all 51 at once" and on 8 cores thrashes to SLOWER than serial while every check still passes. Green, and wrong; caught by measuring the wall clock, not by reading the code. `xargs -P` needs no job control. Output is now KEPT for every harness (generalizing the lesson `category-fold` bought on 2026-08-13 — two ~20-minute runs died having printed nothing but a ✗ because stdout went to `/dev/null`), and ALL failures are reported rather than the first, since under `fail`'s exit-on-first a second broken harness costs another full pass to discover. **(2) The skip cache** (`scripts/support/harness-key.py`): these harnesses are PURE, so one whose script and whose every named input are byte-identical to a run that PASSED has nothing new to say. The key is the harness whole + every repo file it NAMES whole + the swift version, and it is **the entire safety argument, because the failure mode is a FALSE GREEN** — a source that changed, a harness that was skipped, a ✓ printed over it. **Not just `.swift`**: `notify-selftest` reads both entitlements files, and the §383 rule it guards ("the code may claim the level only while the key is there") lives in the entitlements, not in Swift. **`scripts/` is in the set too** — `x-selftest` and `journal-room-selftest` carry drift guards that grep `scripts/verify.sh` ITSELF, so an edit to the room-head map there must re-run them; found by looking for the shape, not assumed absent, and the first pattern missed it entirely. Extraction is permissive and then filtered by what exists on disk, because **over-hashing is free and under-hashing is the bug**; measured, all 52 harnesses name their inputs as literal paths, and a harness yielding an EMPTY set is run unconditionally rather than trusted. **STATED CEILING, asserted as a self-test so it can never be mistaken for coverage:** this proves the harness's INPUTS are unchanged, never that the input SET is complete — a harness reading a source it never names would be under-covered. A failing harness is never stamped and its stale key is removed; the key's own `--self-test` runs FIRST every pass, because the cache decides which checks get skipped and so needs the proof this repo demands of every check. `VERIFY_NO_CACHE=1` disables it and **`nightly-mac.sh` exports it** — an unattended green is the one nobody re-reads — though note it is a BELT there rather than a fix: `verify-mac.sh`'s logic self-tests are its OWN DISCOVERED loop — deliberately a glob, not a hand list, so a harness added today runs tonight — which reads no cache and never will, since the whole point of that pass is that nobody is watching it. **That loop runs concurrently too now** (same `xargs -P`, same day): 52 harnesses, ~6–7min wall, long pole `wallet-rooms-selftest.sh` at ~3min, which is the floor no amount of parallelism goes below. It also KEEPS OUTPUT, which it never did — the old loop sent every harness to `/dev/null` and reported bare names, so a failed NIGHT said which harness broke and nothing about how, and re-running it by hand next morning is exactly the "passed standalone every time" dead end `category-fold` cost two ~20-minute runs to learn. **Running them concurrently immediately exposed a REAL bug that had been hiding in `ondevice-selftest.sh`, and the lesson generalises to any zsh script here: `cmd | grep -q X` under `pipefail` is a RACE.** `grep -q` exits 0 the instant it matches and closes the pipe; the writer — there a `sed` over a 2,800-line file — takes SIGPIPE and exits 141, and `pipefail` makes 141 the PIPELINE's status, so a following `&& echo` never fires. That guard therefore MISSED a matching file on an idle machine and caught it under load, same tree, same commit; a real third file taking its own `NLEmbedding` would have been swallowed identically. It was the second time that one guard was caught looking at nothing (the unquoted `--include` glob was the first). Read sed's output into a variable — no pipe, nothing to signal. The same pass also stopped it crying wolf: it flagged `DemoSeedAll` for NAMING `NLEmbedding` in demo row titles that are prose, so quoted strings are stripped now for the reason comments already were. The cache's STATE is always printed (`cache cold` / `N unchanged` / `cache OFF via VERIFY_NO_CACHE`), since "51 to run" otherwise reads identically whether the cache was cold or switched off. **Deliberately NOT done: `-O` → `-Onone` on the 84 compile sites.** It would be faster, but `retriever-selftest`'s own header records that a trapping harness under `-O` prints NOTHING — so the flag changes observable behaviour per harness and each would need checking; a blanket swap is exactly the green-and-wrong class above. Fixed in passing: **Radicle's ✓ was misplaced**, so it had always reported out of order. Coverage is unchanged and CHECKED that way rather than assumed — the green-step sets were diffed across runs, all 136 prior steps present.

- **The pass ran every harness TWICE for eleven days (PERF, 2026-09-01). Measured on the 08-31 runs: 38–57min for a green pass, 154 and 161min for two overlapping sessions, against the 3.6min recorded above.** Asked why verifying takes longer and longer when the app is no more complicated, the answer was again not "the standard cost of good tests". The suite did grow — **52 → 86 harnesses in twelve days** — but the growth is not the story. **The 2026-08-21 parallel Mac leg made `verify.sh` launch `verify-mac.sh`, whose step-0b loop is a GLOB over `scripts/*-selftest.sh`, and then run the same 86 itself from its hand list — 172 executions for 86 checks, two `xargs -P ncpu` swarms on the same 8 cores, each slowing the other down.** Neither script could see the duplication: one deliberately globs and one deliberately hand-lists, so the two registries were never compared, and the entry above records them as separate loops for separate passes without noticing that one now starts the other. `SKIP_LOGIC=1` is set by `verify.sh` on the child it launches and by NOTHING else. **The safety argument is that these harnesses are pure and platform-independent BY CONSTRUCTION** — every one compiles a Foundation-only file, no UIKit, no simulator, no device — so the second run could only ever reach the same verdict more slowly. **What it costs, said rather than left to be discovered:** `verify.sh` runs its loop through the SKIP CACHE, so a harness cached there and skipped on the Mac runs in NEITHER leg of that pass; that is the cache's own bargain rather than a new hole (its key is the harness plus every input it names), and running it again on the Mac was accidental redundancy, never designed coverage. **The unattended passes are untouched, which is the whole of why this is safe**: `nightly-mac.sh` invokes `verify-mac.sh` DIRECTLY and sets nothing, and CI runs all 86 uncached on every push. Proven both ways before landing, against the REAL block extracted from the file rather than a retyped copy: `SKIP_LOGIC=1` prints the skip and executes ZERO harnesses, unset runs them and prints the slowest, and a deliberately-red fake harness still fails the pass — because a skip guard that cannot be shown to still fail is a switch for turning the checks off.
  - **THE PLAUSIBLE FIX WAS WRONG, and measuring it first is the lesson (the `-rankSweep` rule, second instance).** The proposed cause was cache invalidation: 13 harnesses name `CLAUDE.md`, which changes constantly, so every edit to this file would evict them. **Measured: `CLAUDE.md` has never been in any harness key at all** — `harness-key.py`'s `PATH` regex requires a `Casberi/`, `docs/`, `website/` or `scripts/` prefix, and a repo-root filename matches nothing. The companion proposal, stripping full-line comments before extracting inputs, moves **8 of 721 input edges and not one hot file**. Both were abandoned on the measurement, not argued about. **Build the cheap instrument before the plausible fix**: a 20-line python script over the real tree settled in one run what would otherwise have been a day's work on the wrong thing.
  - **The real cache story is FAN-OUT, and it is structural rather than a bug.** Measured mid-session: **23 harnesses cached, 63 to re-run**, and the blame is concentrated — `FeedScreen.swift` is a named input of **33** harnesses, `NetworkReach.swift` of 20, `ProbeHooks.swift` of 13, `ThingSheetView.swift` of 13. A harness names `FeedScreen.swift` for ONE grep drift guard and hashes all 8,900 lines of it, so any unrelated edit to the feed re-runs a third of the suite. That is the honest price of the guards being drift greps against whole files; narrowing the key to "the lines the harness greps for" would be a false-green machine and is deliberately NOT done. Two harnesses (`ondevice`, `room-perf`) have **never been stamped at all** — they have never passed under the cache — which is worth knowing, because a permanently-failing harness is also a permanent cache miss.
  - **Per-harness wall time is printed now, in both passes.** The suite grew by 34 harnesses with nothing recording what any one of them cost, so the only visible number was the total — **prd §257 exactly, applied to the test suite itself: a metric with no breakdown tells you to panic, not what to do.** Each child writes a `.sec` file and the runner prints the slowest 8. Contended under `xargs -P` and therefore not a clean per-harness cost, which is said in the comment; the ORDERING is what it is for, and it is stable across runs. A cached harness writes no `.sec` and correctly appears nowhere.
  - **Stale cache keys are pruned at 14 days.** The key covers every input, so one edit to a hot file leaves one dead stamp per harness naming it: **1,388 files for 86 harnesses when this landed, ~16 dead keys each**. Harmless, unbounded, and a directory nobody can read is a directory nobody will check.
  - **The nightly ledger is READ BACK at the top of every pass (REPORTS, never gates).** `nightly-mac.log` was written to and never opened, and **`nightly-mac` was RED on six of the last eight nights** with nobody the wiser. Sharper: **four of the five named failures already passed on the tree hours later** — so they were real at that commit and fixed during the following day, which means `main` was broken at push and nothing said so for up to twelve hours, IF the lid was open at all. It never gates, and that is not politeness: the verdict describes a DIFFERENT COMMIT, so failing today's pass over it would block work on a tree that may already carry the fix. Staleness is reported separately from failure, because a LaunchAgent driving a GUI app skips a closed-lid night rather than queueing it, and "no row since Tuesday" and "Tuesday passed" are different facts. Proven across all five cases (fresh pass, fresh fail, stale, unparseable row, no ledger).
  - **CI runs all 86 uncached on every push** (`.github/workflows/logic-selftests.yml`, macOS runner). `static-checks.yml` deliberately runs no `swiftc` harness — "a macOS runner is minutes and this is seconds" — and left them to two runners that both turn out to be unreliable in the same direction: the cache means `verify.sh` may skip one, and the nightly is a closed-lid LaunchAgent firing at 03:20 against whatever `main` happened to be. Discovered by glob, never enumerated. **UNVERIFIED against the runner's toolchain until its first run** — these harnesses are written against the local Xcode and a runner shipping an older Swift can fail one on syntax rather than on real drift; that surfaces as an ordinary failure on purpose, but read the first red run before assuming the code broke. `nightly-mac.sh` now parses `SUMMARY .*` rather than spelling each field, because an exact-field pattern silently matches NOTHING the day a field is added, which reads as a night with no summary — the gap that ledger exists to close.
  - **`-O` → `-Onone`, DONE for the four longest harnesses and mechanically provable for the rest (2026-09-02). The entry above was wrong to imply the cost was unknown.** **97% of a pure-logic harness's wall time is `swiftc`**, and the optimizer buys nothing an assertion can see. Measured per harness, both ways, over the same tree: **`wallet-rooms` 32.1min → 3.5min (9.2×), `hegota` 28.2min → 4.7min (6.0×), `vibenet` 47.0min → 7.6min (6.2×, converted 2026-09-02 in the §566 pass — it was not in the original four and was bigger than three of them), `walletbeat` 7.3 → 2.0 (3.6×), `l2beat` 5.6 → 1.7 (3.3×)** — 73 minutes to 12 on the long poles alone, and **the long pole is what sets the wall clock no matter how many cores the swarm gets** (measured the same day: 84 of 85 harnesses finished while one ran on alone for 28 minutes). **The recorded objection STANDS and is why this is per-harness rather than a `sed` over 81 files**: `retriever-selftest`'s own header records that a trapping harness under `-O` prints NOTHING, so the flag changes OBSERVABLE BEHAVIOUR, not merely speed. What the earlier entry left implicit is that "each would need checking" is a **MECHANICAL** check. **`scripts/support/harness-opt-probe.sh`** is it: run the harness both ways behind a `PATH` shim and compare output bytes and exit code — identical is the proof, anything else refuses the swap. The shim covers **`swiftc` AND `xcrun`**, since two harnesses go through the latter and would otherwise be measured UNCHANGED and reported safe on evidence that tested nothing. It edits no tracked file, so it runs safely beside a live session. **Two runs that fail IDENTICALLY report `n/a`, never "safe"** — equal output from two failures says nothing about the passing path, which is exactly the case `vibenet` hit while it was red. **Proven able to fail before it was trusted**: against a harness whose Swift traps it reports DIFFER, and the diff shows the recorded hazard itself — under `-O` the fatal error printed nothing at all, under `-Onone` it printed. **STATED CEILING**: it proves the two runs agreed on THIS tree today, so a harness that later grows a trapping mutation must be re-probed — which is why every converted site carries the reason and that instruction, and why the probe stays rather than being deleted once the conversion is done. **The zsh trap it cost on the way, worth remembering anywhere here: naming a variable `path` silently replaces `PATH`**, because lowercase `path` is its array form — every later `mktemp`/`cmp`/`diff` becomes "command not found".

- **The pass was mostly IDLE CORES, and the instrument came first (PERF, prd §612, 2026-09-05). Measured before touching anything: a cached harness phase ran ~6min of which the last ~4 were ONE harness on ONE core while seven sat idle; the room-head step spent ~90s on 28 COLD APP LAUNCHES; the Catalyst target was compiled TWICE per pass; and NO STEP IN THE PASS WAS TIMED.** Asked why verifying takes forever, the answer was again not "the standard cost of good tests" — the third recorded instance of that shape (§257, §318, and 2026-09-01's double-run). **`step()` is a clock now**: it closes the previous step before announcing the next, writes `<seconds>\t<name>` to `$OUT/step-times.tsv`, and the **EXIT trap** prints the slowest ten — from the trap rather than the bottom of the file, because a FAILED pass is exactly when you want to know where the fifteen minutes before the failure went. REPORTS, never gates (a threshold over a number that doubles on a busy machine is the flaky gate this repo avoids on purpose). **Read that report before aiming any further work at this suite; it is the item to keep if every other one here is reverted.**
  - **The mutation loops inside the long poles ran SERIALLY, and `xargs -P` ACROSS harnesses is what hid it.** The ten slowest each run 13–114 mutations one at a time, each a full recompile, so one file's serial loop set the whole pass's wall clock. `frames-tx-selftest.sh` had the fix since 2026-09-01 and it had never been carried to a sibling. Four ported (record, then fan out through a `--mutate` child in its own `mktemp` dir), CONTENDED numbers so they are floors: **vibenet 652s → 161s, hegota 472s → 48s, wallet-rooms 320s → 108s, privacy 250s → 94s.** **THE CHILD SITS AT THE VERY TOP OF THE FILE, above every line of setup** — one that re-ran the parent's preamble would re-run its assertion build too (114 compiles of vibenet's 4,000-line `main.swift`), which is slower than the loop it replaces. **THE COMPILE LINE IS WRITTEN ONCE into a `build.zsh` both halves run, and that is the load-bearing part**: every one of these files previously spelled its compile twice and vibenet spelled it FOUR times, which is exactly how §468 happened — one variant quietly omitted `$FACTS`, so every mutation it ran failed to compile and was **scored as caught**, thirty-four green checks testing nothing. Pristine sources are staged ONCE into `$spool/base/` and children copy from there, so an edit landing in the working tree mid-run (which happened during this very session — a concurrent checkout mid-edit on `HegotaSection.swift`) cannot make two mutations disagree about what "the shipped source" is. **Each port was proven able to fail three ways before it was trusted** — STALE (matches nothing), SURVIVED (an edited comment: changes the file, compiles, no assertion sees it), and a mutation declared BELOW the fan-out, which is a file-ORDER bug no care inside the block can catch — plus the arithmetic guard that **every recorded mutation must have reported**, since a child dying without a line is a mutation nobody ran.
  - **LONGEST FIRST, because the tail came back in a new place.** Measured after the ports: the full uncached suite ran **739s wall and the last 127s was `vibenet-selftest` alone**, having started near the end — `xargs -P` dispatches in the order it is fed, and both runners fed a NAME-ordered list (a hand list here, a glob in `verify-mac.sh`). The cost model is each harness's **own last recorded wall time**, kept beside the skip stamps and refreshed by whichever pass ran it; no hand list to drift, and a harness with no record sorts last. **A stale record errs harmlessly** — front-loading one that got faster just frees its slot early; the damage would be back-loading one that got slower, which stale data cannot do. Reporting still walks REGISTRATION order in both passes, because a pass whose lines reshuffle cannot be diffed against the last one.
  - **END TO END, full uncached suite of 93: the 2026-09-05 nightly ran 21m18s; the same suite after this pass ran 12m20s**, with one red — `wallet-permissions-selftest`, green on HEAD and red only in a working tree a concurrent session was mid-edit in. That is the HARNESS PHASE ALONE: it does not include the room-head collapse (~80s), the duplicate Catalyst compile (72s warm), or the build overlap, and the longest-first ordering landed after that run so it is not in the number either.
  - **TWO harnesses are NOT swapped, and the reasons differ.** `sweep-clock-selftest.sh` reports DIFFER and is **unprobeable by this method rather than unsafe**: its output carries wall-clock timings, PIDs and measured millisecond figures, so two runs of the SAME configuration differ too — both exited 0, and the swap was worth only 1.1× there because that harness is dominated by a deliberate 2-second sleep, not by the compiler. **That is the probe's own ceiling and it should be stated wherever the probe is trusted: it can only clear a harness whose output is DETERMINISTIC.** `wallet-permissions-selftest.sh` reports `n/a — both failed`, which is the probe refusing to call equal-failure equal-success; it is **GREEN on HEAD and RED only in the shared working tree** (a concurrent session mid-edit on `WalletSection.swift`), so it is a peer's WIP and not a break in `main` — re-probe it once that lands. Both keep `-O`.
  - **The nesting it created, and the bound that closes it**: both runners already run the HARNESSES under `xargs -P ncpu`, so a harness fanning its own mutations out at full width nests to ncpu × ncpu — **64 `swiftc` on 8 cores against 16 GB**, whose failure mode is memory pressure and swap, i.e. a machine that reads as hung rather than slow. `HARNESS_INNER_JOBS` is exported as **3** by `verify.sh`/`verify-mac.sh` and defaults to the whole machine standalone. Three rather than one, because the outer swarm's tail — one long harness alone on one core — is the exact thing these ports exist to fix. `frames-tx-selftest.sh` honours it too; it has had this shape since 2026-09-01 and was the unnoticed first instance.
  - **`-O` → `-Onone` finished mechanically for the rest.** The 2026-09-02 objection STANDS (a trapping harness prints NOTHING under `-O`) and is also mechanically checkable, which is what `harness-opt-probe.sh` already was: each remaining harness is probed run-for-run and swapped ONLY on identical output and exit code. Measured 1.0×–3.8×. The swap applied is exactly the argument the probe's shim replaces, so what ships is what was measured.
  - **28 app launches became ONE.** `-roomInsightSweep "A|B|C"` runs the same report once per named source in one process. **What is asserted cannot change, structurally rather than by promise**: the probe's 260-line closure became `ProbeHooks.roomInsightReport(source:context:)` and BOTH hooks call it. Separator is `|` because a source name may contain a comma and none contains a pipe. Two things a shared log makes possible to get wrong are handled — each room's verdict is the `leads with` line following ITS OWN `source=` line, and the wait is on the sweep's closing line rather than a fixed sleep, because **a sweep still running when the log is read reports every unreached room as a gap**, the false failure this step must not invent.
  - **The Catalyst compile was being done twice.** The 2026-08-12 parity gate predates the 2026-08-21 rule that makes `verify.sh` LAUNCH `verify-mac.sh` and gate on it — and that pass builds the same target and then RUNS it. Skipped only while `$MACPID` is live; KEPT unconditionally for `--build-only`, `SKIP_MAC=1`, and the already-running case, since the one thing that must never happen is a pass certifying neither platform. **Cost, said rather than discovered: a Catalyst break is now reported where the Mac leg is waited on, at the end.** 72s warm, 101s cold, every run.
  - **The iOS build runs beside the static head and the harnesses**, landing in the single-core tail of the swarm. **The FAILURE LATENCY IS DELIBERATELY UNCHANGED** — the wait stays exactly where the build step already stood, so a broken build is reported at the same place in the pass and only the idle CPU moved. Reaped with the Mac leg, or an audit failing at second 30 leaves an orphan `xcodebuild` behind a finished pass, which reads as a hang.
  - **The plausible fix was measured and REFUSED again**: the offered cause was `CLAUDE.md` edits evicting the skip cache, and **`CLAUDE.md` has never been in any harness key** (`harness-key.py` requires a `Casberi/`, `docs/`, `website/` or `scripts/` prefix). The real cache story is still FAN-OUT and still structural — 35 harnesses name `FeedScreen.swift` for one grep guard apiece and hash all of it — and narrowing a key to "the lines the harness greps for" would be a false-green machine, so it is deliberately not done.

- **Address-book shape self-test (`scripts/address-book-selftest.sh`, 2026-08-22, prd §440):** the wallet manager's list, made testable. `Model/AddressBookShape.swift` compiled WHOLE and unmodified (Foundation-only by design) — ~60 assertions, 13 mutations, 20 drift guards, in `verify.sh`. **It REPLACES `address-sky-selftest.sh`, deleted the same day with the sky it guarded**, and the reason is the standing lesson: that harness was 40 assertions, 10 mutations and 14 drift guards and it PASSED before every one of §436/§437/§438/§439, each of which shipped a drawing a device then proved unreadable. A harness proves the arithmetic; it cannot prove the arithmetic was answering the right question — **a force-free graph layout has to answer a different geometric question for every corpus shape, and this corpus is almost always the minimum one.** The spine that replaced it (`Screens/AddressSpineCard.swift`, §295's shape restored with faces on both sides) has one layout at every size. Every failure this catches renders as a perfectly ordinary list: a letter heading over the wrong rows, a scrubber offering a letter that scrolls nowhere (§83's dead control, twenty-six times), `…44b1` filed under `4` on a book where every un-named wallet is one, a `#` bucket sorted before A while its heading prints last, or a non-total order — and the ties here are the COMMON case, not a corner, since a bulk paste writes forty entries inside one millisecond and forty un-dealt-with addresses all have an activity of zero. **It found a real defect on its first run**: `lastPhrase` handed its `DateFormatter` a calendar and not that calendar's TIME ZONE, so an instant at midnight UTC on January 1st rendered as "December" while the year comparison beside it said "same year, name the month" — last year's month printed as though it were this one, visible only at the boundary. Its drift guards are what tie the model to the screen (the sort default, the search fold, the three move doors, the swipe staying a DOOR rather than a write per §212), and its negative half reads a COMMENT-STRIPPED copy — three of these files document §435's no-money ruling by naming the API it governs (the Obsidian/Cursor lesson, seventh instance).

- **SwiftData liveness audit (`scripts/swiftdata-liveness-audit.py`, 2026-07-25):** the "never read a dead Thing" rule (see the ForEach/`isLive` gotcha below) made MECHANICAL instead of remembered — it was written down after build 139 and re-broken twice anyway, costing builds 142 and 150. Two checks: a `ForEach` over a DERIVED thing array (including an inline chain off a `@Query`, e.g. `ForEach(things.filter { … })`) must go through `.keyed`; and a `Thing` held in `@State` whose STORED property is read in that file must be guarded by `isLive`/`.live`. Runs FIRST in `verify.sh` (static, no build). Its `--self-test` runs before the audit itself and is not optional decoration: a check that can't fail proves nothing, so it demonstrates it catches each shape (derived, chained, held) and passes the clean ones before it certifies the tree. The stored-property set is parsed out of `Shared/Thing.swift` at run time, so a new `@Model` field is covered the day it lands. `KNOWN_UNGUARDED` is the escape hatch — adding a file is a conscious "no stored property of a held Thing is ever read here." **The held-Thing check is scoped PER IDENTIFIER, not per file (2026-08-02).** It used to return early on any `isLive`/`.live` anywhere in the file, which decayed into no check at all as the tree got guarded: 68 files carry a guard today, so 68 files were blanket-exempt and a NEW held `Thing` added beside a guarded one could never be flagged. Now only the guarded identifier is cleared (check 5 already scoped to the enclosing struct; this is the same tightening one level down), with a self-test for exactly that mixed shape. It stays coarse WITHIN an identifier — a guard anywhere in the file clears it — because the reads are matched line-wise with no control-flow analysis, and the real guard is usually the `if let x, x.isLive` wrapping the read; demanding proximity fires on `BridgeDetailScreen.recent`, which is correctly guarded, and a lint that cries wolf gets turned off within a week.

- **Info.plist strings audit (`scripts/infoplist-strings-audit.py`, 2026-08-04, ITMS-90738):** every key in `Casberi/Casberi/InfoPlist.xcstrings` must carry a real source-language (`en`) value, none may be its own key name or empty. Static, self-tested (7 fixtures), runs in `verify.sh`/`verify-mac.sh`. **It INVERTS the rule that holds for every other catalog in the tree, which is exactly why the bug was invisible**: in `Localizable.xcstrings`/`AppShortcuts.xcstrings` the KEY IS the English source text, so a key with no `en` entry is normal and correct (1,496 of 1,705 are like that) — in `InfoPlist.xcstrings` the key is an Info.plist KEY NAME, and no `en` entry compiles to `"NSCameraUsageDescription" = "NSCameraUsageDescription";` in `en.lproj/InfoPlist.strings`, which then OVERRIDES the perfectly good sentence in the target's own `INFOPLIST_KEY_*` build setting. **Shipped as exactly that in builds 267/268** (landed in the 565f0af localization sweep, which added es/ja/ko/zh-Hans and no en): all 13 purpose strings AND `CFBundleDisplayName` resolved to their own key names on an English device, so every permission prompt read `NSPhotoLibraryUsageDescription` and the app name under the icon read `CFBundleDisplayName`. `xcodebuild` succeeded, the screen sweep passed, `Info.plist` in the bundle looked right, and the only thing that noticed was App Store Connect, hours after upload, by email. Scoped BY FILENAME on purpose — pointing it at `Localizable.xcstrings` flags ~1,500 correct entries. Two things it deliberately does NOT flag (a lint that cries wolf gets turned off within a week): a purpose string missing from the catalog entirely (that key just stays English everywhere — untranslated, not broken), and an `en` value that differs from the `INFOPLIST_KEY_*` setting (the catalog is allowed to override; the catalog is what ships).

- **Keychain policy audit (`scripts/keychain-audit.py`, 2026-08-02, prd §277):** every `SecItemAdd` in the app must set a `kSecAttrAccessible…ThisDeviceOnly` policy AND name `kSecAttrSynchronizable`. Static, self-tested, runs in `verify.sh`/`verify-mac.sh`. Mechanical because the failure is INVISIBLE — a key stored `AfterFirstUnlock` (no `ThisDeviceOnly`) works perfectly, reads back fine, and also rides an encrypted backup onto whatever device restores it; nothing in a build or a screen sweep can see that. File-scoped rather than call-scoped on purpose (pairing a `SecItemAdd` with the dictionary literal built ten lines earlier means parsing Swift, and a file that writes secrets without ever naming a device-only policy is the finding either way). `KNOWN_EXEMPT` is empty by design — an entry is a conscious "this secret may survive a backup restore." Note accessibility is fixed at ADD time, so hardening the code is only half the fix: `TokenVault.migrateToDeviceOnly()` re-writes existing items (migration v5) and `-keychainProbe YES` prints the before/after census.

- **Receipts coverage audit (`scripts/receipts-coverage-audit.py`, 2026-08-02, prd §277):** every `URLSession.shared.data/bytes/download` in app source must have a `NetworkLedger.shared.record(…)` within 6 lines above it, or sit in `NOT_RECORDED` with a reason matching what the receipts screen's footer SAYS. Self-tested, runs in `verify.sh`/`verify-mac.sh`. **It exists because the feature shipped wrong**: `NetworkLedger`'s doc and the screen both claimed "the shared connection every app connection uses" while ~27 bridges (RSS, Reddit, Spotify, Dropbox, the exchanges) held their own `URLSession` and never touched the funnel — so a person with those connected would have opened "What it actually reached" and seen none of them. Invisible at runtime, since the screen looks complete either way; the same shape as build 214's undisclosed host, which is why it's mechanical. Removing a `NOT_RECORDED` entry is a copy change too, not just a code change.

- **CloudKit schema audit (`scripts/cloudkit-schema-audit.py`, 2026-08-02):** every stored `Thing` property has a `CD_<name>` field, of the right type, in `docs/cloudkit-schema.ckdb`. Static, self-tested, runs in `verify.sh`. Mechanical because the failure is INVISIBLE and expensive: a TestFlight/App Store build mirrors to **Production**, CloudKit never auto-creates schema there, and CoreData exports only non-nil attributes — so an undeployed field means plain notes keep syncing while every voice note, social post and screenshot fails its export **forever**, which reads as "sync works". Found 25 fields behind on 2026-08-01 after months undetected. An EXTRA field is INFO, never a failure — a field deployed to Production can't be removed, so leftovers are permanent by design. **Its ceiling is real and stated in its own header:** it proves the model matches the checked-in SNAPSHOT (making the deploy impossible to forget), not that the snapshot matches what's really deployed — `--live production` proves that, and stays OUT of `verify.sh` because it needs network and credentials (`live-integrations.sh`'s contract reasoning). Its self-test caught a real defect in its own regex before it ever ran: `[A-Z]+` parses `INT64` as `INT` and fails its word boundary, which would have reported every `Int`/`Bool` property as MISSING against a perfectly correct schema.

- **Redaction coverage audit (`scripts/redaction-coverage-audit.py`, 2026-08-19, prd §277):** `secret-scan-selftest.py` proves the tripwire still CLASSIFIES; nothing proved it was still CALLED. The rail is ~20 call sites across eight egress files, and deleting one left every check in `verify.sh` green while the app handed corpus text to a provider's context window, to CoreSpotlight, or to whatever program is on the far end of the local MCP listener. Four checks, self-tested (14 fixtures), mutation-proven eight ways against the real tree. **It found a real leak on its first run: `SearchCasberiIntent` built the dialog Siri SPEAKS out of raw `$0.title`**, while the snippet rows beside it and both of `AskCasberiIntent`'s paths all redacted correctly — one dropped call, in the file whose own comment two lines below says "Redaction applies for the same reason it does in the dialog". Two more went with it (a title echoed into an `AgentCorpusTools` error string, and `MCPTools.weekSynthesis`'s cluster name, which is a TAG somebody typed — gated with `safeTags`, which DROPS rather than masks, because a redacted name in "… led with 4" reads as a real project you don't have). **The interpolation rule is what makes check 2 usable and it is MEASURED, not guessed:** matching every read of `.title`/`.content` flagged 13 sites of which 12 were ranking inputs, local comparisons and stored properties that never leave — a lint that cries wolf gets turned off within a week — so it flags only text composed INTO a string, which is text on its way out. `.content` is an ordinary property name (`AgentStep.Result.content` is a tool result, scrubbed upstream) and that rule drops it for free. **Check 4 exists because check 2's own narrowing created a blind spot, found by mutating the real tree rather than by reading:** deleting `SpotlightIndex`'s `attrs.title = SecretScan.redacted(thing.title)` is an ASSIGNMENT, not an interpolation, so it survived checks 1–3 cleanly — and prd §277 routes BOTH CoreSpotlight and `ThingEntity`'s semantic index through `attributeSet`, making it the single most load-bearing entry in the file. Exact literal pairings now cover the four boundaries where a miss is worst. Comments are stripped before every check, because three files DOCUMENT this rule by naming the API it governs — `DSPasteboard` carries a paragraph on why it deliberately does NOT auto-scrub — and on the first run all three scored as compliant on prose alone (the Obsidian/Cursor lesson, fifth time). Deliberately does NOT check whether the redaction is CORRECT (that is `secret-scan-selftest.py`'s job) or look outside the registry (every screen reads `thing.title` and must not scrub it — the feed is not an egress path). The on-device model stays exempt by ruling: it never leaves.

- **Ref-shape audit (`scripts/ref-shape-audit.py`, 2026-08-19):** a bridge stamps `sourceRef` in its own namespace and a room head reads those rows back by matching the prefix — two halves, two files, written months apart, and nothing had ever checked they agree. **When they stop agreeing the room does not break, it goes QUIET**: every row still landed, the head matching none of them, which from outside is indistinguishable from "you have no deposits yet." That is §311 exactly — the retag fetched `privacypools:deposit:` while deposits land `privacypools:dep:`, so no state tag ever moved and every deposit read `Pending` for life, cleared ones included, for as long as the feature had existed. Self-tested (7 fixtures), and **mutation-proven against that precise shape in the precise file it shipped in** (`PrivacyPoolsRoomSource.swift`, the Source tier no `swiftc` harness can reach), plus a namespace typo and a stale-exemption case. **Producers and consumers are compared on their STATIC HEAD** — the text before the first `\(` — because most refs are built by interpolation; a consumer's own literal is blanked out of the producer set first, or every `hasPrefix` trivially satisfies itself and the check can never fail. **Its ceiling is stated in its own header**: a producer that interpolates EARLY (`"wallet:\(viaPermit2 ? "permit2" : "approval"):…"`) leaves a head of `wallet:`, so this catches a namespace that is WRONG, not one that is merely imprecise; and a prefix declared once as a constant and used both ways is immune by construction, which is the right answer — that is the pattern that cannot desynchronise, and §311 happened because a second file hardcoded the literal instead. **The REVERSE direction was built, measured and REFUSED**: a row produced under a ref no consumer matches reports **82 findings on a clean tree**, because most demo rows legitimately carry `demo:`-prefixed refs and most rooms filter by `source` rather than by ref. Catching that class (§349's Peer/Privacy Pools demo refs, §340's Cloudflare ones) needs a source→room-head join no text check can do, and a check firing 82 times on a healthy tree gets turned off within a week — better to say so than to ship it behind an 82-entry exemption list, which is a snooze wearing a registry's clothes.

- **Delete-guard audit (`scripts/delete-guard-audit.py`, 2026-08-19):** **NEVER PRUNE ON AN EMPTY UPSTREAM READ.** An un-materialized iCloud folder ENUMERATES EMPTY, as does a revoked security-scoped bookmark and an unmounted network volume; read as "everything upstream was deleted", any of them wipes a source out of the corpus — and the store is CloudKit-mirrored, so it wipes it off every other device before the person can quit the app. `ScreenshotIngest.pruneDeleted` states the rule and **had no automated coverage of any kind** until this landed (nothing in `scripts/` so much as named it). **It found `FilesBridge.refresh` guarding only the LANDED side (`!existing.isEmpty`) and never the upstream one**, so one successful-but-empty walk deleted every Files row everywhere — in the bridge whose own setup copy tells people to point it at iCloud Drive, whose sibling `ObsidianBridge` has always guarded both and says why in a comment, and which had already taken the identical cap-ordering bug from that same sibling on 2026-08-06. Same drift, second time. Self-tested (9 fixtures), mutation-proven six ways against the real tree including `pruneDeleted`'s own guard. **The shape it looks for is narrow on purpose** — `landed.subtracting(upstream)` and `where !upstream.contains(…)` feeding a delete, both of which NAME the collection that must be proven — so a disconnect, an unwatch, a user-asked-for removal and a demo teardown are invisible to it: those delete because somebody said so. It flags two shapes in one tree and both can lose a corpus. **Nine other prunes get this right by FOUR different idioms**, each named in `KNOWN_SAFE` with the literal that proves it: an emptiness test on the collection the set was derived from (`HomeKitIngest`'s `!homes.isEmpty`), a reachability flag which is stronger than an emptiness test (`NostrIngest`'s `guard result.reached`, gone with the Nostr seat, prd §1109), success-gated accumulation so a failed chunk is never a pruning candidate (`BlueskyIngest`'s `attempted.formUnion`), and a failure path that returns before the prune is reached (`ContactsIngest`'s do/catch). **An exemption carries a proof literal because otherwise it is a snooze** — caught by mutation on the first run, where removing HomeKit's guard left the tree green — so an entry defends its own mechanism instead of switching the check off. `ScheduleIngest`'s two are the inverse and are named rather than made to fake a guard: there an empty `seen` legitimately means "nothing ahead" and pruning on it is the point.

- **Secret-scan self-test (`scripts/secret-scan-selftest.py`, 2026-08-02, prd §277):** the credential tripwire's fixtures — that the shipped patterns still hide a recovery phrase and still leave an ordinary shopping list alone. Reads the regexes, thresholds and BIP39 wordlist OUT of `Model/SecretScan.swift` + `Model/SecretScanWordlist.swift` (never a copy), runs 28 fixtures and a mutation pass proving each threshold is load-bearing. It MIRRORS the algorithm (Luhn, the run scan) in Python and says so in its own header — it cannot execute Swift, so it proves the patterns classify as designed, NOT that the app compiles or that its control flow matches. **The thresholds are measured, don't re-tune from intuition:** ordinary prose tops out at a 2–3 word BIP39 run, but a shopping list measured 12 consecutive wordlist words and a list of common verbs 19, so run length alone would redact people's lists; a real phrase wrapped in wallet chrome measured only 47% density, so density alone would miss it. Two rules, either sufficient, each covering the other's blind spot.

- **On-device self-test (`scripts/ondevice-selftest.sh`, 2026-08-02, prd §282):** the pure logic behind the on-device-intelligence pass, extracted FROM THE SHIPPED SOURCE by name (never a copy) — `EmbeddingIndex.Header`, `RelatedThings.normalizedTitle`/`canonicalLink`, `ScreenshotFacts.dates`, `ScreenshotNaming.isWeak`/`grounded` — plus drift guards for the wiring the extracted functions can't prove (does `similarity` still refuse a cross-language compare, does the naming sweep still call `grounded`) **and, since 2026-08-07, the ONE-INFERENCE-AT-A-TIME rule below**. Runs in `verify.sh`'s static head. **It is the only automated check that pass can have**: the simulator ships NO on-device language model, so every model path runs its unavailable branch there and a sim sweep exercises none of them. Mutation-tested 8 ways, each a silent-wrong-answer this catches — header size 12→8 and the language tag 8→4 bytes (which folds `zh-Hans` onto `zh-Hant`, two different models, and makes their cosines noise-scored-as-matches), a legacy vector no longer reading as English (which would invalidate every vector written before the header existed), the bare-clock rejection removed (NSDataDetector resolves "9:41" to today at 9:41, and by then it is indistinguishable from a real meeting — hence the rejection is on the MATCHED TEXT, not the resulting date), past dates accepted, the grounding rail disabled, `isWeak` no longer flagging one-word labels, and `utm_source` no longer stripped. Two harness traps already paid for: a multi-line `[...]` literal cut at the first newline yields an unterminated array whose compile error reads as an unrelated syntax problem (hence `bracket()` beside `line()`), and `swiftc` needs `-enable-bare-slash-regex` or the shipped `bareClock` literal parses as division.

- **CI, at last (`.github/workflows/static-checks.yml`, 2026-08-19):** every check in `scripts/` was made mechanical because a rule had been re-broken by memory — and then the whole suite was left to be RUN by memory. There was **no CI at all**: the iOS pass ran when somebody typed `scripts/verify.sh`, and the only unattended runner was `nightly-mac`, a LaunchAgent driving a real GUI app, so a closed lid means the night is SKIPPED rather than queued. That is exactly how `api.stripe.com` shipped undisclosed in build 214 (ran two audits by hand, both green, never invoked the reach audit); this is that day's lesson as infrastructure, so nobody has to remember and a closed lid cannot skip it. **23 checks run on `ubuntu-latest` in seconds with no Xcode** — every `*-audit.py`, both `*-selftest.py`, `network-reach-audit.sh` and `catalog-sync.sh`, including the SwiftData liveness audit and the keychain policy audit. **DISCOVERED, never enumerated** (`verify-mac.sh`'s 2026-08-12 ruling): name a check `*-audit.py` and it is covered the day it lands. **SKIPPED is printed, never silent** — the two that need a macOS toolchain (`cloudkit-schema`, `localization-coverage`) name themselves and their reason, because a pass that quietly drops a check it could not run prints green over a gap. `--self-test` is required first of every discovered check, EXCEPT where there is nothing to demand it of and that has to be named rather than assumed: `catalog-sync.sh` has no `--self-test` and IGNORES the flag, exiting 0, so requiring one of it passed vacuously — a check satisfied for the wrong reason, caught before this shipped. Deliberately NO build, NO simulator and NO `swiftc` harness: a macOS runner is minutes and this is seconds, and the 51 Swift harnesses, the build, the screen sweep and the demo coverage steps stay where they already run. This is the always-on floor beneath them, not a replacement. **Proven able to fail three ways before it landed** — a real code violation, a broken check (its own self-test red), and green on a clean tree.

- **`verify.sh`'s audit list is provably complete now (2026-08-19).** Its "Self-test completeness" step guarded `*-selftest.sh` and stopped there, so the AUDITS stayed a hand list with nothing checking it — the exact drift `verify-mac.sh` fixed for itself on 2026-08-12, running the other way. That script DISCOVERS `scripts/*-audit.{py,sh}`, so an audit added today ran on the Mac nightly and never in the iOS pass, silently, while this one printed its audits green. Both audits added this session would have landed in that gap. The guard now covers `*-audit.{py,sh}` and `*-selftest.py` as well; all 75 checks are named. **Still a hand list rather than a glob, deliberately**, for the reason the self-test block already gives: the comment above each invocation is the only written record of why that check exists, and a glob would run them all while throwing every one of those reasons away. Curated set, mechanically proven complete — `catalog-sync.sh`'s shape.

- **Pretend-money check (`scripts/money-forks-check.sh`, 2026-12-22):** two sends, a swap, a sweep, a lend and its take-back, and a deposit into Privacy Pools (engine and proof included), made by the app itself on private copies of Ethereum and Base (`anvil`) with a throwaway account and nobody holding. Each passes only when the copy's balances moved. Runs in the nightly, never in `verify.sh`: it needs the public nodes behind the copies. The bundler is a local stand-in (`scripts/money-forks-bundler.py`) that calls the real EntryPoint, so a pass says nothing of Pimlico. `--self-test` plants the balance cases.
- **The pretend-money check walks the pages too (2026-12-23):** after its seven moves `money-forks-check.sh` opens every test in Settings › Tests on the copies (`WALK=0` leaves it out), where the account holds ETH, USDC and DAI on both networks, and `money-dry-run.sh --judge <file> pretend` reads how far each got. Seven must reach a slip there: the limit order, Sweep, ETH and USDC into Privacy Pools, Railgun in, Aztec in, Lend. A page that takes money OUT of a private place is still not covered: the account holds nothing inside one. The walk starts 100 s after launch (`-phoneTestsWalkAfter`), because what the account holds takes over a minute to read and a page fills only once it is in, and leaves a page as soon as its slip can be held (`-phoneTestsWalkReady`).
- **Money dry-run (`scripts/money-dry-run.sh`, 2026-12-23):** every test in Settings › Tests opened on the real networks with the test account and nobody holding (`-phoneTestsWalk`), and how far each page got read back: a slip that could be held has had its quote, fee and route answered by the real servers. Nothing is held, signed or sent, so it costs nothing. A page builds no slip for money the account does not hold, so only what the test account can pay for must reach one (`MUST` in the script: Send on Base, the limit order, Lend, as of 2026-12-23); every other row is listed as not covered, with the word its page stopped at. A debug simulator build reads no chain unless told to, so the walk runs with `-liveChains YES`, after one opening that reads what the account holds (79 s the first time). It runs on the test account's own simulator ("Casberi Test Money"), whose keys live nowhere else: never erase it or uninstall the app there. Runs in the nightly, never in `verify.sh`: it needs live servers. It can't say the money lands. `--self-test` plants the rows.
- **Fresh installs (`scripts/fresh-open.sh`, 2026-12-23):** a new person's first open, three times over: the app, its app group and its keychain are removed, then it is installed, opened, watched for 25 seconds and opened again. Fails when the app closes or a crash report names the simulator. Written after a fresh install crashed seconds after opening and no nightly could have seen it: verify.sh reinstalls over old data, and the journeys open into the demo. That crash was a race, so a clean run is evidence, not proof. It empties its simulator, so it takes no udid and runs only on the one named "Casberi Nightly".
- **The nightly has its own simulator, "Casberi Nightly" (2026-12-23):** `VERIFY_SIM_UDID` on verify, perf and the journeys. On the shared one the pretend-money check stopped at another session's demo, and red sheets could not be told from peers' unfinished work. The email goes out before the fixes now, so a usage limit during fixing no longer holds back the findings.
- **Real-money run (`scripts/money-real-run.sh`, 2026-12-23):** a dime sent on Base, a lend and its take-back, made for real by the test account with nobody holding (`-moneyRealRun YES`): the real bundler and the paymaster that takes the fee in USDC, which the pretend-money check's stand-in bundler can't answer for. The app holds by itself only for the test account's address, only in a DEBUG simulator build (`PhoneTests.realRun`), and the script runs only the three tests it names. Before a ship, never nightly: it spends the dime and a fee under a cent. First run 2026-12-23: sent in 48 s. `--self-test` plants the balance cases and a costly test.
- **Live-integrations heartbeat (`scripts/live-integrations.sh`, 2026-07-17):** a SEPARATE keyless host-liveness check — do the public RPCs still serve the prepare/approval fee+receipt methods (`eth_gasPrice`/`eth_estimateGas`/`eth_getTransactionReceipt`), does Peer's orchestrator still emit `IntentFulfilled` fills on Base, do the keyless discovery APIs (Dexscreener/GeckoTerminal/Jupiter/Bluesky) still 200. Catches DEPENDENCY DRIFT, the one class `verify.sh` (all-local, deterministic) can't see. Contract, do not break: WARN-ONLY (always `exit 0` — a third-party hiccup must never fail a build), and ZERO Alchemy credits (every request is keyless; the credit-spending `alchemy_getTokenMetadata`/Portfolio calls stay in the IN-APP pre-release probes — `-peerProbe`/`-approvalProbe`/`-prepareProbe`, which land real things and DO spend credits). Do NOT fold it into `verify.sh` (breaks its deterministic contract) and do NOT add a keyed check to it. Fine for scheduled/non-interactive runs (curl-only, no sim/computer-use).

- **`live-integrations.sh` covers YouTube since 2026-08-06 (prd §312)** — the bridge whose every read is a scrape or an undocumented feed, i.e. the one with no contract to break loudly. Four assertions, each a silent failure of its own: the handle page's `rel=canonical` channel link (how an `@handle` becomes an id — the field that shipped WRONG, see the probe section below), `videos.xml` still serving `<entry>`, `media:statistics views=` still present (the sole input to the view-doubling moment, which just stops firing without it), and `/shorts/<id>` still answering 200-vs-303 (the Shorts tag's only discriminator). Both samples for the Shorts row are DERIVED, never pinned — the channel's own Shorts tab names the Shorts and the regular video is the newest feed entry that isn't one of them; the naive "first entry in the feed" read amber on its first run, because that channel's newest upload was itself a Short.
- **`live-integrations.sh` RUNS NIGHTLY since 2026-09-08 (`scripts/nightly-live.sh`, `scripts/com.casberi.nightly-live.plist`, prd §654).** The question that surfaced it: "how will we know if and when we need to update data models for our devnets?" The detectors existed — Frames' genesis-restart and envelope-name rows — and **nothing ran the script**: the Mac nightly's live block is three in-app probes (RSS, LinkTitle, oEmbed), and `verify.sh` keeps this script out by contract. A drift row printed to a terminal nobody opens does not exist. Now the nightly runs it (a 02:45 LaunchAgent until 2026-10-14; since then the nightly audit's first step, see Mac nightly below), `nightly-live.sh` writes one row per night to `scripts/output/nightly-live.log` (`TS SHA CLEAN|red=N amber=N <table>`, flagged rows indented beneath, failures first, from the script's own closing counters — never recounted from glyphs, the Mac ledger's 2026-08-01 lesson), keeps 30 full tables, and **`verify.sh` reads the last row back at the start of every pass and prints the flagged lines — REPORTED, never gated**, because a third party on a different day cannot fail this tree. Staleness (>36h) is its own line, and no ledger at all names the bootstrap command.
- **The Frames devnet RESTARTED and the envelope did NOT move (prd §654a, 2026-09-08) — the §654 nightly's first real catch, and the correction is the lesson.** The nightly reported a new genesis (`0x4225d878…`, head down from 56,503 blocks to ~14,000, the pinned transaction answering `null`). Reconstructing ONE live type-0x06 from the RPC's JSON through the shipped encoder gave a different hash while the pre-restart vector still reproduced as a control, and on that pair the envelope was called moved — the §548 nightmare, a signature over a different digest. **That was wrong, from one sample.** Four live transactions rebuilt from the RPC's own JSON: **three reproduce byte-exactly with keccak equal to the chain's own hash**, the envelope is unchanged (seven fields, scalar nonce, no `nonceKeys`, `gasLimit`+`stateGasLimit` per frame, the signer still literal), chain id still 81410, **the seat signs correctly today**. The outlier is the only transaction on that chain carrying a payload (800 bytes in frame 1), structurally identical otherwise, and **unexplained** — not an RLP long-string bug (1…65536 checked against the spec) and not a truncated render (no length 1…4096 reproduces its hash); it blocks nothing because **every frame the app builds passes `data: Data()`**, so the empty-data transfer is the only shape this seat signs and it is the shape that reproduces 3/3. Fixed: the genesis and `FR_TX` are re-pinned to the chain that exists now, the restart row now says re-measure before alarming anybody, and `frames-tx-selftest.sh` gains **vector 1R** — a live post-restart transaction, mutation-tested, restoring the "keccak == the chain's own hash" claim the old vectors could no longer make (they stay: stored bytes still catch a wrong encoder, and vector 2 carries the distinct gas pair 1R lacks). **`stateGasUsed` has ARRIVED and is NON-ZERO** (`0x2cd30` measured) — §548 recorded it absent and said its arrival unblocks the room's second gas bar, and the frame strip's execution-gas-only weighting is now stating something false about a transfer that grows state. The receipt row requires it now and warns if it vanishes; **the drawing half is owed and deliberately not taken under ship pressure**.

- **Hero-tint audit (`scripts/hero-tint-audit.py`, 2026-09-02, prd §563):** at most ONE `DSActVerb` hero tile per file, and a `price40`/`price64` set inside a `Button` is a hand-rolled one. Static, self-tested (11 fixtures), in `verify.sh`. **A hero tile reads loud because its fill is the only saturated block on the surface** (§553: "the colour is the only thing saying which one the room is for"), so a second tinted tile leaves the 40pt verb exactly as big and removes the thing that made it read — invisible on the screen that has them, and paid for by every other tile in the app. Both checks were MEASURED first: all five callers have exactly one tile today, and the Button rule matches one line on the whole tree (the component's own). **Its own two defects are the reason this repo demands a self-test AND a mutation proof.** The Button check began as a twelve-line proximity rule and its self-test caught it flagging a hero FIGURE drawn below a closed button — the commonest layout in the app — so it counts brace depth now; then the mutation pass found the real bug, a comment stripper that handled `/*` before `//`, so a line comment holding a path glob (`FeedScreen.swift` has one) opened a block that never closed and blanked 7,000 lines, whereupon the audit called that file clean because it could no longer see a call site in it. Both mutations survived green against a check doing nothing. The stripper is a character scanner now and that shape is a fixture; the six sibling audits with their own strippers were probed with the same input and are clean. **Ceilings, in its header:** the unit is the FILE not the screen (`keychain-audit.py`'s proxy, same reason), it is not a Swift parser, and it says nothing about the colour budget at large — a tint-dim capsule, a chip or a filled disc is not a hero tile.

- **Design-motion audit (`scripts/design-motion-audit.py`, 2026-08-04, prd §299):** the design system's FIRST mechanical check, and the reason it exists is the pattern this file already documents everywhere else — every other load-bearing rule here is a script, the design system was memory, and memory lost. Two checks, both static, self-tested (11 cases), run in `verify.sh`: an APPEAR-TRIGGERED animation must honour Reduce Motion, and a drawing SIZED FROM DATA must have an entrance. Ten findings on its first real run, incl. `RowEntrance` (the entrance every feed row wears) and `GenTagMap`'s `repeatForever` breathe. **Its own first cut could not have caught the bugs that motivated it** — it matched `\bView\b`, which does not match `ViewModifier`, and every shared entrance in this codebase is a ViewModifier; check the finding list against a throwaway prototype before trusting a new lint here. Two tunings are MEASURED, don't loosen them from intuition: folding in non-entrance animations takes the count 10 → 27 (a lint that cries wolf gets turned off within a week), and a `withAnimation` inside an `async` func is a DATA ARRIVAL, not an entrance. `KNOWN_EXEMPT` is a conscious ruling, not a snooze.

- **App Store Connect self-test (`scripts/appstoreconnect-selftest.sh`, 2026-08-06, prd §323):** the conduct guard with the strongest reason of any here, plus the claim set. An App Store Connect key carries a **ROLE, not scopes**, and no role is read-only for what that bridge reads — the narrowest that works (Developer) can also upload a build and submit a version, so this key can ship software to the public under your name. "Casberi only ever reads" is kept by one thing: `AppStoreConnectBridge.swift` issuing GET alone, which this fails the build over. Compiles `ASCJWT`/`ASCVersionState`/`ASCBuildState`/`ASCShape` WHOLE and unmodified (they are Foundation-only by design, which is why they are separate types from the CryptoKit signing and the SwiftData landing that use them), 12 mutations. **Its negative guards read a COMMENT-STRIPPED copy, and that is not fussiness** — the source DOCUMENTS the things it must never do ("a `fields[…]` Apple doesn't serve is a 400", "`derRepresentation` is what most libraries hand back and Apple refuses every one"), so a guard grepping raw source fires against the prose explaining it; caught on its own first run (the Obsidian lesson). Its sharpest mutations are the two that are invisible from outside: `iss` and `sub` sent TOGETHER (Apple's spec makes them mutually exclusive — team vs individual key — and getting it wrong is a 401 indistinguishable from a wrong key), and the §303 clamp inverted so a rejection's verdict trails and gets eaten.

- **PRD index audit (`scripts/prd-index-audit.py`, 2026-08-11):** the ledger's own citations, made checkable. `docs/prd.md` is 438 sections and append-only by standing rule, and every rule in this repo is reached by a `§N` from CLAUDE.md, from the audits, and from ~200 places in the source — **and until this ran, nothing had ever checked that one of them resolved.** Four static checks, self-tested (13 fixtures), in `verify.sh`: no two headings share a number; no section is an H1; every `§N` cited outside the ledger resolves inside it; and every "supersedes/amends/reverses/overturns §N" phrase has a row in the new **Superseded index** at the top of the ledger. **Its first real run found twenty-two collisions, two hidden sections and a missing day.** The collisions are all one cause — two sessions each taking "the next free §", neither able to see the other's uncommitted work, which is exactly the class a written reminder cannot fix. `§340` was the worst: both meanings were 2026-08-07 design rulings while all forty-eight source citations of `prd §340` meant a 2026-08-08 session about the Cursor room that **was never written to the ledger at all** — nine commits, no entry, unnoticed for three days (see §340, which is a reconstructed stub naming the commits, deliberately NOT a reconstructed ruling: inventing the reasoning would poison the one thing this ledger is for). §276/§277 shipped as H1 for nine days, invisible to the contents and to every heading-level grep — §277 is the anchor for three shipped audits and is cited 49 times. **The renumbering rule, if you hit another collision:** the bare number stays with whichever meaning the SOURCE already cites (ties go to document order) and the other takes a letter marking its chronological position in the pair, so no existing citation breaks; record the move in the index's "Renumbered entries" table. **Its own first cut fired 60 times on a clean tree** — it matched any heading level, so the `### 1.`/`### 3.` items opening every multi-part ruling read as nine separate definitions of `§1`; a section is an H2 and only an H2, with `### 165a.`-style sub-entries citable but never collidable. Three deliberate non-checks: it never judges whether a citation is SEMANTICALLY right (only that the number resolves), never demands a supersede name a number (plenty supersede by date, which is legitimate and untabulatable), and never flags a GAP (§224–§226 and §327 were simply never written; only a citation OF a gap is a finding). `KNOWN_DANGLING` is the escape hatch — an entry is a conscious "this number will never have a heading", carrying the reason. **`--next` (2026-08-29) is the door checks A and C were both walked through.** They catch a bad number AFTER it lands, and the collision class recurred twice in one hour on 2026-08-28: two live sessions each took the next number blind, and a third spent sixteen comments citing §494 — a number that LOOKED free and had been a shipped ruling since 2026-08-26, so check C passed it GREEN, which is that check's own stated non-check (a wrong number still resolves). `scripts/prd-index-audit.py --next` answers with the next number nobody has taken, where **TAKEN means a heading OR a citation anywhere in the working tree** — an uncommitted claim is a claim, and a heading-only reading is precisely what every colliding session did. It reuses the audit's parser rather than adding a second one (two parsers of one ledger drift), runs the self-test first, and is mutation-proven four ways: a heading-only reading, a `KNOWN_DANGLING` citation miscounted as a claim, a parked gap handed out, and gaps not reported. **Two deliberate refusals.** It never OFFERS a gap — a fresh-looking hole may belong to a session still running, and handing one out is how a dead claim becomes a live collision — and it is **never a lock**: its stated ceiling is that it reads THIS working tree, so a session in its own git worktree or on another machine is invisible, which means the number you take is said out loud to the other sessions or it is not taken at all. **A fifth, SEMANTIC check was proposed, measured and refused.** "A new citation whose target predates it" sounds like it would have caught the §494 case; measured over the uncommitted work on one real tree it fires on **17 of the 19** distinct sections cited by new lines, every one of them a correct reference to a prior ruling (§83, §212, §366, §403, §461 …). That is the lint that cries wolf, so the answer is picking the number right rather than grading it afterwards. **Writing this paragraph broke the audit, which is the sharpest thing here:** the first cut of `--next`'s own docstring cited two numbers that had no heading yet, and check C reads `scripts/` — so the function documenting the ledger's citation rules failed it. Name an unwritten number without the `§` in any file this audit scans. **The ceiling was demonstrated within the hour and then closed (same day).** `--next` reading ONE working tree was not theoretical: one session had written its entry in its own git worktree (invisible, so this would have handed the number out again) and another had a number taken out from under it between two messages. It reads every checkout `git worktree list` names now — and only each one's CHANGED and untracked files, since a claim is by definition work in progress and an unmodified file holds the citations the main tree already has: **measured 61 files instead of 11,111, 2.5s instead of 14.5s**. A sibling's own `docs/prd.md` is read for HEADINGS rather than citations, because an entry appended but not committed there is the strongest claim there is. **Conservative on purpose** — a stale worktree can reserve a number nobody will write, and that is the right way to be wrong, since section numbers are free while a collision costs a renumbering across every citation. It fails soft everywhere (no git, a pruned worktree, an unreadable file all leave the single-tree answer standing), and its first real run found a bug in itself: a stale ship worktree citing the retired numbering scheme was reserving §327, so `KNOWN_DANGLING` is excluded from the sibling read the same way it is from the local one. **Two ceilings remain and are printed every run**: a checkout on another machine is invisible, and an entry that exists only as an uncommitted append — which is how all of §511, §512, §513 and §514 existed on 2026-08-29 — is invisible to anyone reading HEAD. Say the number you take out loud.

- **Setup-copy audit (`scripts/setup-copy-audit.py`, 2026-08-06, prd §315):** a connect page gets a **mode chip** and **one intro sentence**, and that is its whole prose budget. Five static checks, self-tested (6 dirty fixtures + a clean one), in `verify.sh`: every `BridgeSetupHeader` declares a `mode:` from the closed six-case set; the intro is ≤2 sentences / ≤55 words; a `BridgeStepLines`/`ImportArchiveSection` step is ≤14 words; ≤2 `DSSlabNote`s per screen (`NOTE_ALLOWANCE` documents the files serving several bridges); and `BridgeFooterNote` — **deleted, not deprecated** — may not return under a new name, which a `footer:` closure carrying >25 words is. **Mechanical because memory already lost twice**: §218b ruled "one gray sentence per screen" and by §314 the import screens carried five notes and ~130 words; §314 gave them one footer and by §315 that footer was a lede plus four bullets plus a paragraph, with Instagram's page at ~145 words in four type tiers at three positions before you had done anything. It found ten real findings on its first run over the freshly-swept tree (long steps on Apple Wallet, Bankr, all three chat imports, Snapchat, TikTok) that the by-hand sweep had missed. Fine print survives only if it changes what someone would DO, and then it sits on the control it governs (`ImportOptions.messagesDetail`) or in the error copy that can be acted on (Instagram's "an HTML export can't be read" moved to the empty-import message). Three deliberate non-checks, so it can't become a lint that cries wolf: it never judges the intro's QUALITY (it cannot tell a true sentence from a false one), never demands an intro where there is no header (`StocktwitsScreen` has none by §185 and carries its §83 honesty fact on the slab note beside its field instead), and never holds `canLine`/`summary` to this budget (§192 — those are the connected state and the product page, and trimming them deletes true differentiating information). `TokenBridge.setupIntro` states the read-only promise in **three grades whose wording tracks the strength** — MINTED (Trello's `scope=read` link), SCOPED (a box someone ticked), CONDUCT (Privacy/Cursor/Vercel, which say "only ever reads", never "read-only") — and blurring them is the §83 fake status in the one domain where believing it is expensive. **Check 8, SAID ONCE (prd §729, 2026-09-14):** a line on a connect page stays only if the door's title and the fields' placeholders don't already say it, caught by words in three shapes — a step saying copy or paste (screens plus the `TokenBridges`/`MailProvider` step tables), a `DSCheckList` line that is a claim ("Reads …", "Never …") rather than a scope to tick, and a `DSSlabNote` reassuring where a secret goes ("Keychain", "own page", "password never …"). The same pass re-measured the one-line bound at the act's new 15pt: `MAX_STEP_CHARS` is 47 (every ≤45-character line fits 330pt, the surviving 46–47 measure 305–323pt).

- **Figure self-test (`scripts/agent-panel-selftest.sh`, 2026-08-07, prd §334; the PANEL it was written for was deleted 2026-08-15, prd §386p, and the chip peek that inherited its figures on 2026-09-19, prd §836 — the harness now proves only the answer dial's floor and `compactUSD`, and fails if a deleted figure case or `rank` returns. The record below is HISTORICAL):** `AgentPanel.swift` compiled WHOLE and unmodified (Foundation-only by design, so no stubs at all), 37 assertions, 13 mutations, 12 drift guards, in `verify.sh`. Every failure it catches renders as a perfectly good-looking tile: **a FLAT wallet curve drawn along the floor** (which reads as "went to zero" — the most alarming possible way to say nothing happened, and the reason `normalized` returns 0.5 for a flat series), a room taking two tiles because two registries answered for it, NaN bar widths from a zero leader (SwiftUI draws those as nothing), tiles reshuffling between opens because the sort stopped being total, and **a heatmap outranking everything forever** because richness scored raw length — every registered grid is the same width, so only LIVE DAYS separate them. Its drift guards protect a contract that lives in another file: `roomFigure`'s chain (now `Model/RoomFigure.swift`) must keep mirroring `FeedScreen.shapedSections`, or the chip PEEK previews a different figure than its room draws — worse than no preview, since you long-press it to find out what you just saw. **Five guards died with the panel** (the tile tap, the Stripe and Cloudflare rails, the flow card, the import-receipt exclusion): all belonged to `buildPanel`'s forty-room loop, not to one room's figure. When the guards went red because `roomFigure` changed files, that was them working — **a guarded function that moves files takes its guard with it.**

- **Room-head self-test (`scripts/room-heads-selftest.sh`, 2026-08-04, prd §298/§299):** compiles `Model/StripeRoom.swift`, `Model/PostHogRoom.swift` and `Model/RoomQuiet.swift` WHOLE and unmodified (they are Foundation-only by design) — 74 assertions, 12 mutations, in `verify.sh`. Neither Stripe nor PostHog has ever run against a live account from this host, so the harness is the only proof these numbers are right; every failure here is a silent wrong answer that renders perfectly (a dispute due tomorrow at the far end of the rail, an overdue window sorted last, a metric that STOPPED ranked below a busy one). Also carries drift guards for the wiring the compiled functions can't prove: both boundary `.live` filters, the soonest-first sort, the disc cap, both `-roomInsightProbe` mirror lines, and the `RoomQuiet.Seat` ↔ `BridgeApp.Status` mirror — a status added there without a case here silently restores the generic "connect an app" copy for the very state that needed explaining.

- **Retriever self-test (`scripts/retriever-selftest.sh`, 2026-08-06, prd §318):** the ranking engine behind every free-text ask, compiled AS SHIPPED — the whole `Retriever` enum, `rank` included, extracted from the source and built against INERT stubs of `Thing`/`ThingKind`/`DateQuery`/`SemanticExpand`/`EmbeddingIndex`/`BridgeCatalog` (no synonyms, refuses to embed), so every ordering it asserts is the keyword engine's alone and cannot be an embedding accident. 45 assertions, 9 mutations, in `verify.sh`. **It exists because a wrong RANKING is invisible to every other check here** — a grounding set diluted by one-common-word matches still paints 16 plausible rows and the model still writes fluent prose over them, so the build, the screen sweep and every probe pass while the answer is worse than it should be; that is precisely how the shipped OR-semantics survived from July to the user report ("seems to give general answers"). Three lessons paid for on its own first runs, all one shape — a test that proves the right result for the wrong reason. (1) **Three of four ranking fixtures could not have caught the headline change**: deleting coverage from `rank` left their order unchanged because raw hit counts already ordered them, so the mutation SURVIVED — a fixture pinning coverage must tie the candidates on raw units (one word said in title AND tags AND body, the most a lone term can score, against three words said in passing), and the same correction was needed for rarity and adjacency, where the candidate that should LOSE is now given the stronger raw position on purpose. (2) A `matchWindow` boundary fixture passed because its own padding said "particular", which carries "art" inside the head window — so "art must not match restart" was satisfied by an early bogus nil and deleting the boundary check ran green. (3) A `firstIndex(of:)!` on an element the top-16 cap had dropped TRAPS, and a trapping harness under `-O` prints NOTHING — which reads as a broken engine rather than a broken test.

- **Ranking sweep (`-rankSweep "q1|q2|…"`, 2026-08-06, prd §318 amendment):** run `Retriever.rank` over the real corpus for SEVERAL queries in ONE launch (`rankSweep|` per query — count + top three titles), paired with `-semanticFloor <n>` and `-expandDistance <n>`, which override the two retrieval thresholds in DEBUG. It exists because a ranking can only be judged by comparing queries that SHOULD answer against queries that should not, and `-findProbe` takes one query per launch — twelve queries across four thresholds is forty-eight launches, long enough that in practice the comparison never gets run, which is how both thresholds stayed unexamined for a month. **Its first use refuted the hypothesis it was built for**: the suspect was the §282 sentence-embedding floor (0.62), and twelve queries at 0.62/0.68/0.72/0.78 came back BYTE-IDENTICAL — the embedding contributes nothing on that corpus, and retuning it would have moved nothing. The real culprit was `SemanticExpand`'s neighbour cutoff (1.0 → **0.82**, measured: 1.0→0.9 turns two fabricated answers into honest zeros for free, 0.75 collapses "car" from 8 hits to 4 and guts the synonym reach the feature exists for). Standing lesson: **build the cheap instrument before the plausible fix** — the sweep costs one launch per threshold and is the only thing that separates a real cause from a good story.

- **Perf pass (`scripts/perf.sh`, prd §257):** one cold launch, three tracked metrics (launch init→ready, steady RSS, answer latency) appended to `scripts/output/perf-history.csv`, plus a **span breakdown** naming where the launch time went. REPORTS, never gates (`exit 0` always). Two things to know before using it: (1) **the first launch after `simctl install` is not a data point** — the store re-opens cold (`containerWithFallback` measured 506ms vs 53–150ms settled), so run it twice and read the second; (2) the numbers are DEBUG (`-Onone`) and therefore an upper bound — pass `-launchTimer YES` to a **Release** build to time the configuration people actually run (`LaunchClock.reports`; Release measured ~350ms against Debug's ~477ms the same day). The span markers (`LaunchPerf`) are DEBUG-only and free in release. Standing lesson from §257, worth more than any single number: for three weeks this pass recorded a launch climbing 293ms → 763ms and could not say why, because its log predicate dropped the very markers the app was emitting — **a metric with no breakdown tells you to panic, not what to do.**

- **Mac verify (`scripts/verify-mac.sh`, 2026-08-01):** the ONLY pass that runs the Mac Catalyst build as an app rather than compiling it — build → cold-launch survival → 5-screen sweep → 4 deterministic on-device probes (answer/find/today/intent) → keyless live probes (warn-only) → perf, into `scripts/output/mac-<ts>/` with its own `perf-history-mac.csv`. Every Mac TestFlight build from 178 to 203 shipped on `xcodebuild succeeded` alone; this exists so that stops being true. **None of `verify.sh`'s plumbing transfers** — Mac Catalyst is a real macOS process, not a simulator guest — and each substitution is measured, not assumed: `simctl launch` → **`open -n`** (launching the binary directly runs the process but the UI NEVER mounts — no first frame, ever); `log stream` → **`open --stderr`** (unified logging captured ZERO lines from an `open`-ed Catalyst app; the same NSLogs land on stderr); `simctl io screenshot` → **the app screenshots itself** (`-macSnapshot`, since `screencapture` needs a Screen Recording grant a headless nightly can't click through). Two DEBUG-only hooks carry it: `-macSnapshot <name>` (renders the key window to the container tmp, NSLogs the path — **the log line is the contract, not a guessed path**) and `-storeScratch YES` (**load-bearing**: on the sim the guest sandbox isolates a run for free, but on the Mac a DEBUG build shares the REAL app-group container with the installed app, so without it a run whose schema is ahead forward-migrates your daily driver's corpus and every probe heals/deletes real things). Three traps it already paid for, each a check that would otherwise pass while measuring nothing: `casberi://home` and `casberi://feed` are the SAME screen since the tab bar died (two byte-identical PNGs counted as two screens — the feed shot is seeded now so it proves rows render); the answer metric on an empty corpus logged **15ms** because the model never ran, and would have "improved" on any retrieval regression (seeded: ~1.0–3.2s); and the span breakdown printed `  ms over  calls` because `feedList[All]`'s brackets are a grep character class (`-F`). **Perf ratios are deliberately looser than `verify.sh`'s** (200/150/250 vs 140/140/160) — four back-to-back runs of identical code measured launch 190–400ms and answer 1021–3194ms, so at the iOS ratios every night flags a REGRESSION, and a nightly that always warns is a nightly nobody reads.

- **The Mac verify's cleanup is BOUNDED, and that bound is a fix not a precaution (2026-08-02):** its last act deletes the per-PID scratch stores inside `~/Library/Containers/com.casberi.app/Data/tmp`, which is TCC-protected. Under launchd that delete is denied and skipped — the behaviour the old comment described — but from an interactive or automation shell **TCC does not return an error, it BLOCKS**, waiting on a consent decision that never arrives. Measured: a run sat there **39 minutes** with every gate already passed, all five screenshots and four probe logs written, and the perf-history row already appended, so it read from outside as a failed verification when nothing had failed; the `SUMMARY` line `nightly-mac.sh` parses never printed. Three things the fix had to get right, each learned by measuring: (1) a plain timeout around `rm` is NOT enough — a bare `ls` of that path blocks too, and the `casberi-scratch-*` GLOB must read the directory to expand, so the parent shell hangs before `rm` is reached; the whole statement, glob included, runs inside the bounded child. (2) macOS ships no `timeout(1)`, so the watchdog is spelled out (background job + `sleep`-then-`kill -9`). (3) The glob needs zsh's `(N)` qualifier: without it a non-matching glob is an ERROR ("no matches found") whose exit code is indistinguishable from the watchdog's kill, and the first cut of this fix reported "TCC blocked it" on a machine that simply had nothing left to clean — only a signal death (`> 128`) is the hang. **Corollary for reading a stalled run:** check `scripts/output/perf-history-mac.csv` for a row at the current SHA and `scripts/output/mac-<ts>/` for the 5 PNGs + 4 `probe-*.log` files — if those exist every gate passed. And never run it through `| tail -N`, which buffers all output until exit and makes a live run look completely silent.

- **iCloud sync on the Mac, and the four things no check could see (prd §607, 2026-09-04).** Asked to improve the Mac, the first finding was that **five of six proposed UI items were already built** — multi-window (2026-08-02, `SceneState`), the rail's word chips (§273), ⌘F/⌘N/⌘R/⌘0/⌘1–9/the arrow walk (§256), text selection at 14 sites. **§418's lesson, third recorded instance: read a mature surface's latest ledger entry before proposing against it, because the code will not tell you which gaps were deliberate.** The Mac's problem is sync, and it is four separate defects that all render as an ordinary settings row. **(1) Sync could switch ITSELF off in silence.** `containerWithFallback` disables it after two launches that never proved they survived CloudKit setup, and both clearing signals are EVENTS: the mirror event only fires while sync already works, and **a Catalyst window left open never posts `didEnterBackground`** — so on a Mac the marker was cleared by essentially nothing and any unrelated crash (a force-quit, one of the `ForEach` traps) counted as a CloudKit trap. `CloudSyncGuard.survivalProof` is the third signal and it is honest because of what the marker guards: setup resolves within seconds of the container, so **a process alive twenty seconds later did not trap in setup**. Its verdict is durable now (`SharedStore.syncDisabledByGuard`) — the only notice was a four-second flash, after which the tray read "Stays on this Mac", **the same sentence it shows for a choice the person actually made**. **(2) The tray said "Synced" over a mirror that had never carried a row**: one `lastSuccessDate` was stamped by any succeeded event and **`.setup` is one**. Three keys now, and the ruling is **never report a direction that has not happened** — only an `.import` earns "Received"; a mirror that has only ever SENT says so (correct for a one-device person, and "Synced" there teaches them to expect an arrival that has not occurred); an error outranks every timestamp, since a mirror that received an hour ago and is failing now is failing. Three keys rather than one because they fail independently: export-only means nobody pushed, import-only means this device's schema is ahead of Production. **(3) "From your next launch" is a phrase a Mac user believes they have satisfied** — closing the window is not quitting, so the flip never went live and a waiting setting read as broken; the Mac names ⌘Q, which is why `macIdiom` is threaded down to the sentence. **(4) A Mac left open all afternoon swept for alarms ONCE.** Alarms ride `BGAppRefreshTask` and the activation pass; the background task does not run on a desk, and activation is focus-IN, so it fires when you come back and a Mac app is never left. A Catalyst-only hourly clock in `RootShell` matches `schedule`'s own `earliestBeginDate`; re-running is safe because `NotifySweep` spends each plan against its ledger. **Also: two instructions taught a gesture the Mac does not have.** `contextMenu` is a press-and-hold under a finger and a RIGHT-CLICK under a pointer, and the agent hint capsule (shown ONCE EVER, teaching the app's primary surface) and the pinboard's empty state both named the touch one. `DS.secondaryGesture` is the one word, beside `DS.device`; **`mac-parity-audit.py` check 4 was MEASURED before it was written** — the pattern matches two strings on the whole tree and both were defects — and it exempts the token's own definition **by declaration on the literal's own line, not by file**, which is why that property is written on one line. Plus ⌘⇧A for the agent, which had no key on the platform where its gesture does not exist. **NOTHING COULD SEE ANY OF THIS**: `verify-mac.sh` launches every run with `-storeScratch YES` so it has never opened the mirror, the simulator has no second device to receive from, and a Catalyst compile is silent by construction — the same combination that let the group-container prefix bug run for weeks with every Mac save landing in an in-memory store. Three instruments close it: **`-syncProbe YES`** (the first this subsystem has ever had — "sync isn't working" has SEVEN causes that render as one quiet tray and only two are bugs), **`scripts/cloud-sync-selftest.sh`** (the pure reading compiled WHOLE, 20 assertions, 6 mutations, 14 drift guards), and a **store-footing gate** in `verify-mac.sh` that hard-fails when the app-group container does not resolve — safe beside `-storeScratch` because the group read is independent of which store was opened. **STATED CEILING**: that gate proves the container RESOLVES, never that the mirror engages, that a row crossed, or that the schema is deployed — all three need a real account, so they are REPORTED in the night's log and never gated. **UNSEEN on a device.**

- **The Mac nightly was red on ELEVEN of the last TWELVE nights (2026-09-04), and every one resolves green on today's tree.** So the Mac has had no runtime verdict since 08-28. This is not flakiness — `sweep-clock-selftest.sh` failed three separate nights and passes 3/3 now — it is the ledger's own recorded pattern at scale: `main` was genuinely broken at push and fixed during the following day, with nothing saying so for up to twelve hours. The nightly-ledger read-back (2026-09-01) reports this at the top of every pass and correctly never gates on it. **The standing lesson is that a log which is always red is a log nobody reads**, so the reds themselves stop carrying information — check the failing harness against today's tree before treating a night's verdict as a live defect.

- **Demo census (`Shell/DemoCensus.swift` + `verify.sh` "Demo census", prd §617, 2026-09-05):** every surface the app draws over a populated corpus, judged over the poured demo in ONE launch — the ask kinds, search, the widgets (composed, never published), the notify plan, related/links/facts/digests, the wallet cards under the crown, the social rosters and inbound half, the sheet verbs, and every room the demo furnishes. One `demoCensus|` line per surface; `required`+`empty` hard-fails, `ranked`+`empty` warns, `skipped` is printed and never counted; the row count must match the closing line. A plain room leading with rows fails only if `FeedInsight.swift`, `FeedHeatmap.labels` or `roomInsightReport` names its source — derived from those files each run, never a hand list. Found seventeen real gaps and a shipped off-main `ModelContext` crash on its first run. `DEMO_SHOTS=1` adds the opt-in screenshot sweep of every room in both themes (`$OUT/demo-shots/index.html`), for the eye only.

- **Mac nightly (`scripts/nightly-mac.sh` + `scripts/com.casberi.nightly-mac.plist`):** **Scheduled by the nightly audit since 2026-10-14, not launchd** (user: "i don't want to have three separate things"): the Claude scheduled task `casberi-nightly-screen-audit` (02:10) runs `nightly-live.sh`, `verify.sh` with `SKIP_MAC=1`, `perf.sh`, the screen walk, then `nightly-mac.sh`, and writes one report; the two LaunchAgents are booted out and their plists moved to `~/Library/LaunchAgents/disabled/`. The ledgers, pruning and issue filing are unchanged. Cost: it runs only while the Claude app is open and the Mac awake, so a closed app skips the whole night, not just the screen walk. the unattended wrapper — one row per night in `scripts/output/nightly-mac.log` (verdict + the three perf numbers + the run dir), 14-night pruning, 10 launch cycles. Install with `cp scripts/com.casberi.nightly-mac.plist ~/Library/LaunchAgents/ && launchctl bootstrap gui/$UID ~/Library/LaunchAgents/com.casberi.nightly-mac.plist`; run on demand with `launchctl kickstart -p gui/$UID/com.casberi.nightly-mac`. A **LaunchAgent, not a Daemon or a cloud runner** — it drives a real GUI app and needs the logged-in window server, so a closed lid means the night is SKIPPED, not queued. The plist runs it under `zsh -lc` because a LaunchAgent otherwise inherits a minimal PATH and dies on "xcodebuild: not found" with no other symptom. The verdict is parsed from `verify-mac.sh`'s machine-readable `SUMMARY` line, NOT by counting `⚠` in the console: the perf section prints that character for flags it raises by design and never gates on, and counting them scored a perfectly clean night as `PASS(5warn)` on the wrapper's first run. Live warnings (a third party was unreachable) and perf flags (a number moved) are different things and stay separate; `SKIP_LIVE=1` is recorded too, so a row with three checks skipped can't read as a full pass.

## MetricKit self-test (scripts/metrics-selftest.sh, 2026-09-05, prd §622)

**The strongest "why a harness" argument in the tree — stronger than bridge-health's, which at least could run against a real account. Nothing on any machine here can produce a MetricKit payload.** Delivery is real hardware only, from a shipped build, at most once every 24h. So `-metricsProbe` on the simulator reports an empty read forever, and a green run there proves only that the read path executes — the `-quickActionProbe` bargain, stated in the probe's own comment.

`Casberi/Casberi/Model/AppMetricsDigest.swift` is Foundation-only and pure **for this reason**, split from the MetricKit plumbing in `AppMetrics.swift`, and the harness compiles **the shipped file verbatim** — not extracted, not copied — against hand-built fixtures. 11 mutations, 14 drift guards.

**What it proves about the reading** (each is a silent wrong answer on a screen whose purpose is to be screenshotted and believed): the ATTRIBUTED thread is the one read, not the first — MetricKit hands over every thread and the first is usually parked in `mach_msg_trap`; the stack is LEAF FIRST, because the leaf is the line that failed and a reader taking frame 0 as the cause diagnoses `main`; a sampled hang stack's fork follows the HEAVIEST branch, not the first written, or the same hang reads differently run to run; a quantile is the bucket's END rendered with `≤`, never an interpolated midpoint a histogram cannot support; and an empty histogram renders NOTHING rather than dashes, which read as a broken instrument.

**What it proves about the wiring**, which the assertions structurally cannot reach: the subscriber is still registered in `CasberiApp.init` (**without it the system keeps nothing, `pastPayloads` stays empty forever, and every surface reads empty — indistinguishable from an app that has not crashed**); the screen and the probe both render through the one `AppMetrics.report()`; the empty read still says it is empty and names the Simulator as the reason; `AppMetrics.swift` makes no network call; every signpost span is exactly one begin and one end with both pairing guards; the signpost call sites are a closed set; and the Launch span is not inside the `LaunchClock.reports` logging gate.

**What it deliberately does not check.** Delivery — no harness can. The first real reading is a TestFlight build, a wait of ≥24h, then Settings → Diagnostics.

**Two defects it found in its own guards, both fixed, both worth carrying.** Two `AppMetrics.report()` guards grepped raw source while the files above them name the call in a comment — the Obsidian lesson again, and only mutation-probing the guards revealed it. And `grep -q` on a pipe under `set -o pipefail` reports failure for a file that MATCHED: grep exits at the first hit, the writer takes SIGPIPE, and the pipeline status is the failure. It is size-dependent — the 15KB screen fits the 64KB pipe buffer and passed, the 284KB `ProbeHooks` did not — so it accused correct code in the same words as the real bug. `grep … >/dev/null` drains its input and cannot SIGPIPE. **Generalise: never `grep -q` the right-hand side of a pipe in a `pipefail` script, and mutation-probe the DRIFT GUARDS, not only the logic.**

## Perf-readings self-test (`scripts/perf-readings-selftest.sh`, 2026-09-06) → prd §623

**What it proves.** The digest behind the Diagnostics screen's "this device's own perf numbers" block, compiled **verbatim** (`PerfReadings.swift` is Foundation-only for exactly this reason, the `AppMetricsDigest` shape): the empty case says so in words, one reading shows no median, the median is the middle and "worst" is the max rather than the newest, spans read in a fixed order whatever order they arrived in, the per-span cap keeps the **newest** twenty and not the oldest, retention drops a 40-day-old row, and the switch writes **both** gate keys. Four mutations, each proven to fail the assertions: cap-keeps-oldest, median-is-minimum, switch-sets-one-key, retention-never-expires.

**Why a harness.** The simulator can produce a reading, so a green run there proves only that the write path executed. Every failure mode here is a **silently wrong number on a screen whose purpose is to be screenshotted and believed** — a median that is really the minimum, a cap that keeps the oldest launches, a switch that arms the launch timer and not the heartbeat.

**Sixteen drift guards** for wiring the assertions cannot reach: all four `AppSignposts` spans still hand their numbers to `PerfReadings`, `SweepClock.report` still records the pass, `saves=` is still on the `sweepPass|` line, `saveHonestly` still counts, the screen and `-perfReadingsProbe` still draw through the SAME digest, the three hooks exist, `perf.sh` still streams the sweep and still turns the heartbeat on, and the source room's `propertiesToFetch` stays inside `sourceRoomLightColumns` with its override inside `#if DEBUG`.

**What it deliberately does not check.** Whether the numbers are GOOD — it is a digest test, not a budget. And it cannot reproduce the iOS 18.6 predicated-projection defect the OS gate exists for; see prd §623 for what remains unproven there.

**A defect it found in its own first run.** `need()` piped a comment-stripped copy into `grep -q`, which closes the pipe on its first match; `sed` then died of SIGPIPE on a file long enough to still be streaming, and under `pipefail` a **present** line was reported missing. A here-string fixes it. Generalise: a `grep -q` at the end of a pipe is a truncated reader, and every early-exit reader in a guard is one.

## Row-cost audit (`scripts/row-cost-audit.py`, 2026-09-06) → prd §626

**What it pins.** Five costs that ran per row per body evaluation and were fixed by removing the work (six since prd §661, 2026-09-09: the row's context menu deriving its verbs inline, per row build — the builder must hand off to `RowVerbMenu`, and nothing between `.contextMenu {` and its first closing brace may reach `VerbDerivation.verbs`): the quadratic watched-id walk, the app-group suite rebuilt per read, `TwitchIngest.liveRefs` rebuilding its `Set` per access, `isFlagged` allocating to prove a negative, and `PostCard` decoding an image in its body. Plus two sweeps: `previewImageData` + `UIImage(data:)` in one statement anywhere outside `StoredPixels.imageNow` (the memo's one synchronous door), and — since prd §658 (2026-09-08), in place of the sweep-end `StoredPixels.flush()` it used to pin — the five writers that can replace a drawn picture each calling `StoredPixels.forget(thing.id)` within three lines of the assignment, with the flush itself forbidden from `RootShell` (it re-decoded every visible picture on main after every return to the app). Eleven mutations, each restoring a pre-fix shape and proven to fail the check.

**Why an audit is the only thing that can hold these.** There is no scroll instrument in this project (`docs/specs/perf-spec.md` P3 says so in its first line), the build is happy either way, every existing self-test passes either way, and the only symptom is "the feed feels slower on a big corpus" — the exact report this codebase has already chased four times down three wrong paths. These fixes were found by reading, and nothing that runs can tell you they are still in place.

**What it deliberately does not check.** That the fixes are FAST — it is a shape check, not a budget, and none of these has a measured before/after. It also cannot see a NEW per-row cost of a shape nobody has met yet; the six still-open findings in P3 are carried as prose there, not as checks here, because a guard for a cost nobody has removed would fail on day one.

## Room-perf self-test, section B7 (`scripts/room-perf-selftest.sh`, 2026-09-09) → prd §658 amendment

**What it pins.** The swipe budget's lift (§658 part 3) polls `ShellChrome.scrolling`, and that flag could stick: the observer that writes it only sees its own screen's phases, so a room swapped or a screen popped mid-deceleration left it `true` and every later room waited the full 3s cap with its head declined. Eight checks over `MainSurface`, `ShellChrome` and `SourceChips` (two new harness targets): the wait names both `scrolling` and `dockBusy`; `land` clears the flag for the arriving room; `minimizesChrome` clears it on `onDisappear`; both flags are `@ObservationIgnored`; the strip reports its finger and its own scroll phase, and the dock flag is finger OR flick. Five mutations, each a build-green version of the stuck flag.

**What it deliberately does not check.** That the lift is cheap — it is not, and §651 names the structural ceiling. This only pins WHEN it lands.

## Room-perf self-test, section B8 (`scripts/room-perf-selftest.sh`, 2026-09-09) → prd §661

**What it pins.** Three costs that sat inside the scroll's own frames, each build-green and each drawing a room that looked right. The row's context menu derived its verbs per row build — `contextMenu(menuItems:)` is non-escaping, so its content is evaluated while the row is, and the first thing it did was fault `content` in the All room and run a detector over it; the menu is a View (`RowVerbMenu`) now, so the derivation runs when a press raises it. Every row met by scrolling waited out the first screen's stagger (`min(index, 12) × step`) invisible before its fade; past `RowEntrance.cascadeWindow` from `FeedScreen.shapeWaveAt` a row shows at rest, unanimated. And the resting look's `drawHierarchy` fired inside a scroll still under the fold's 60pt floor; `captureRestingLook` asks `chrome.scrolling` too. Six checks: the window guard in `reveal()`; the helper passing the stamp; every `shapeWave` bump stamping its time (COUNTED — stamps equal bumps plus the mount, so a bump added anywhere without its stamp fails); the builder handing off to `RowVerbMenu` and, negatively, nothing deriving verbs before the builder's first closing brace; the capture's guard. Five mutations, each the shipped shape restored. The menu is pinned a second time in `row-cost-audit.py`, which has the mutation self-test the zsh harness cannot run without a Mac.

**What it deliberately does not check.** That the entrance is worth keeping for rows inside the window, or that the capture's 0.9s is right — both are design numbers. And it cannot see the fold re-laying the strip per scroll frame, which §651 and §661 both name as open by design.

## Save-coalescer self-test (`scripts/save-coalescer-selftest.sh`, 2026-09-08) → prd §658

**What it proves.** `Shared/SaveHonestly.swift` compiled verbatim against SwiftData on the Mac, driven by a counter on `ModelContext.didSave`: a save outside a bridge pass is immediate; five asks inside one become ONE save after the quiet window; a continuous stream cannot hold a save past the 1s cap; a child `Task {}` inside a pass is held with it and a `Task.detached` is not; `flushNow` writes at once and an empty flush writes nothing; `SaveCensus.count` is real saves and `.requested` is asks. Test 0 is the premise — the main context's autosave never fires on its own between explicit saves — kept so the arithmetic is re-checked on every toolchain. Five mutations (the task-local check dropped, the cap dropped, a flushed save uncounted, `flushNow` inert, the timer not re-armed) and seven drift guards: every `BridgeRefresh` slot runs as `landingTask`, none as a bare `Task` before its stagger; the background flush in `RootShell`; `asked=` on the sweep line.

**Why a harness and not the simulator.** Every failure here is invisible on a green build: a coalescer that never coalesces is forty query re-materialisations a sweep again, and the app renders perfectly; one that holds a pin makes a tap answer a second late. Only a stopwatch on the save count can tell them apart, and the harness IS that stopwatch.

**What it deliberately does not check.** That fewer saves means fewer hitches on a phone — the sweep line's `saves=N asked=M` beside its stall count on the Diagnostics screen is that measurement, and it is a device reading.

## Mutation-liveness audit (`scripts/mutation-liveness-audit.py`, 2026-09-06) → prd §627

**What it catches.** A harness that applies a mutation with a perl substitution and never compares the mutant against the original. A perl substitution is silent about a miss, so a drifted anchor leaves the mutant byte-identical to the shipped file: the checks pass against real code and the run reports `SURVIVED`. That is a dead mutation printing a line that claims coverage — worse than no mutation at all, which at least claims nothing.

**It found two the greps did not.** `room-perf-selftest.sh` was the one that actually bit (under §623); `files-scope-selftest.sh` and `privacy-poseidon-selftest.sh` had the same gap and survived two rounds of hand-searching, because the detector's wording varies across this repo and only the *applier* is uniform. That is the case for pinning the shape rather than the phrasing.

**Self-tested with three fixtures** — the vulnerable shape must fire, the guarded shape must not, and a harness that only mentions perl in a comment must not be demanded of.

**What it deliberately does not check.** Whether a mutation is meaningful. It refuses only a mutant identical to its source; whether the change actually breaks what the harness cares about is beyond any static check.

## MetricKit self-test, amended (2026-09-06) → prd §628

**The polarity fixture was wrong, and the code it tested was wrong the same way.** `AppMetricsDigest.frames` reversed MetricKit's walk and capped from the wrong end, so build 525's crash reports rendered as twelve run-loop frames with the crash point cut off. The tree already begins at the crash point; the fixtures now carry the real shape, including that report's own stack, and a mutation restores the shipped bug and must be caught.

**Its applier's status is read now.** Two mutations went stale in the same fix, the python applier said so, and the `|| mut_fail=1` caller never looked — the third shape of §627, pinned for every harness by `mutation-liveness-audit.py`.

## Background-launch audit (`scripts/background-launch-audit.py`, 2026-09-07) → prd §642

**What it pins.** The shell is not BUILT for a scene connected in the background. Eight checks over comment-stripped source: the app delegate does NOT stamp the fact and `didFinishLaunchingWithOptions` may not read `applicationState` at all (A); the fact is asked of the SCENE — `connectedScenes` + `activationState` — and memoised into a `Bool?` (B); `RootShell`'s mount flag starts from that fact (C); `shellBase` branches on it (D); nothing ever unmounts (E); all FOUR mount doors survive — the scene-phase observer, `willEnterForegroundNotification`, `didBecomeActiveNotification` with its mount above the `isMacCatalystApp` guard, and the direct state read in `.task` (F); and `onOpenURL` and the Spotlight continuation stay OUTSIDE the gated body (G). Seventeen self-test fixtures, including the shape that ships today, the shape that shipped in build 534, a gate that exists only as a comment, and **three that are build 537 verbatim** — its stamp, its fact and its two-door shell.

**Checks A and B were INVERTED on 2026-09-07, the day after they were written (prd §642b).** The first cut asked `UIApplication.applicationState` in `didFinishLaunchingWithOptions` and the audit enforced exactly that; the value is derived from the app's scenes, none of which has connected at that callback, so it reads `.background` on every launch. iOS survived on a later notification. Mac Catalyst posts neither of the two doors of the day for a launch and opened to a blank window — caught by `verify-mac.sh`'s connect probe, not by this file, because this file was pinning the defect. Worth carrying: an audit is only ever as true as the premise it was written from, and the cheapest way to find a false one is to run the thing on both platforms.

**Why an audit is the only thing that can hold this.** Build 534 was killed by the scene-update watchdog — `0x8BADF00D`, `procRole: Background`, parent `launchd`, 43 seconds old and never on screen — with the main thread inside one SwiftUI graph update and no Casberi frame on the stack. Every gate in this pass was green on that binary: the build is clean, the static audits pass, the screen sweep photographs a healthy app. And **no machine here can background-launch anything** — the simulator will not do it, so `LAUNCH_CYCLES` cannot reach this and neither can the demo census. `-forceBackgroundLaunch YES` opens the closed branch for a screenshot and proves nothing about the watchdog, which is `-quickActionProbe`'s bargain stated again. A rule nothing can exercise is held statically or not at all.

**The two checks worth reading twice.** B, because a computed `isBackgroundLaunch` passes every other check in the file and defeats the whole feature — it would report "not background" the instant the app wakes, which is precisely when the shell must still be withheld. And G, because it is the one failure the gate could introduce and it is silent: a deep link arriving at a background-launched process being opened would be dropped by a handler that is not in the tree, and the app would simply open on the wrong screen.

**What it deliberately does not check.** Whether the closed branch draws the right thing (it paints `DSPageBackground`; that is a look, not a rule), whether the background task should do less work on the main actor (it should, and that is its own entry), and whether the mount is fast once it happens — that is an ordinary cold-launch build, which the relaunch loop already gates.

## Source-alias audit (`scripts/source-alias-audit.py`, 2026-09-08) → prd §647 · §650

**What it pins.** That a RENAMED seat's old rows still resolve. An offer's name is also its rows' `Thing.source`, so renaming a seat (§629) strands everything already landed under the old string: no catalog offer, therefore no category — the chip escapes `CategoryFold` and draws as a bare circle beside a row of category words — and no mark, so every row wears `BridgeGlyph`'s `default`, which is `app`, a blank rounded square. Six checks over `Corpus.renamedSources`: every VALUE is a real `Offer(name:)` (A); no KEY is a live offer name, which would let an alias displace a seat (B); no KEY is also in `retiredSources` (C); `BridgeCatalog.seatNameBySource` folds the table in (D); all five source→identity resolvers canonicalise — `BridgeIcon.assetName`, `BridgeGlyph.symbol`, `BridgeGlyph.glyphTint`, `DS.brandHue`, `Notifications.brandAsset` (E); and `SourceRename.sweep` is called from `RootShell` OUTSIDE the `migrationsStored <` gate (F). **Three more since §650, because some renames moved the rows' REF NAMESPACE too:** a declared prefix pair must be APPLIED by the sweep (G); every CURRENT prefix must be a namespace the tree really writes (H, the ref analogue of A); no OLD prefix may be one the tree still writes (I, the analogue of B). Nine mutations, one per check, all proven to fire.

**Check F is the ruling itself, made mechanical.** §629 shipped this repair as migration v9 — one pass gated on the `migrations.version` stamp in `UserDefaults`, i.e. once per install. The store mirrors to CloudKit, so a row landed on another device or sitting unmerged in the iCloud zone arrives whenever it arrives, and every one that lands after that stamp is written keeps the old name for good. The migration did not merely miss rows; it answered a question about data that had not arrived yet. It reached a device exactly as its own comment predicted it would if skipped: *"there is a random tile in the nav bar. looks like ethers gegota and should be in the wallet room! icon missing too"*. So F fails the build if the sweep ever drifts back inside a version gate — the one shape that is guaranteed to be incomplete here, and the one a future pass would reach for, because every other one-time repair in that block is correctly written that way.

**Check E is the one that separates two failures that look like one.** Fixing the table and the join alone folds the chip correctly while every ROW of the seat still draws blank — a strictly stranger screen than the original, and one that reads as a rendering fault rather than a naming one. Five call sites, one line each, and a sixth resolver added later without the line would be silent.

**Why nothing else can see any of this.** The build is clean. `catalog-sync.sh` compares the catalog against the website and onboarding, and an orphaned `source` string is in none of them. `category-fold-selftest.sh` drives `CategoryFold` against a STUB catalog, so it proves the fold's arithmetic and can say nothing about whether a real source resolves into it. The screen sweep photographs a strip that looks right to anyone who does not already know which chip should not be there.

**Checks E and F read a comment-stripped copy** — these files document the rule by naming the very symbols the checks grep for, so a raw grep would pass on the prose explaining why the code is missing. Third time this repo has paid for that (the Obsidian/Cursor guards, `ondevice-selftest.sh`).

**Check G is §650's ruling, and the failure it catches renders perfectly.** §647's own symptom was loud — a bare unfoldable chip wearing a blank mark, which is how it got reported from a device. A row whose SOURCE converges and whose REF does not has none of that: it finds its seat, its category, its fold, its room and its mark, and is merely invisible to the four consumers that match `tokens:` exactly. The sharpest of those is `TokenWatch.add`'s already-watching guard, which misses the row and lands the same coin a SECOND time — a duplicate watchlist entry that looks like one somebody added twice. A half-fix here removes the evidence and keeps the defect, which is why the pair being declared and the pair being applied are separate checks.

**H and I read ref literals in the one form every ref here is written in** — a string literal that STARTS with the namespace (`"tokens:\(chain)…"`). Stated as a ceiling rather than as completeness: a namespace assembled from pieces at runtime is invisible to both, the same way `ref-shape-audit.py`'s static heads are.

**The self-test carries a dead-mutation guard.** Every mutation anchors on a literal copied out of a source file, so a refactor that re-words one turns its `replace` into a no-op — and the loop would then audit the CLEAN tree, find nothing, and print `DID NOT FIRE` against the CHECK, sending the next reader to debug working code. Each mutated input is compared against the unmutated one first, so a dead mutation reports itself as dead.

**What it deliberately does not check.** That a rename NEEDS a table entry — nothing static can know a string used to be an offer name; that is the author's knowledge. And that a bundled `brand-<name>` asset exists for an alias's value: `BridgeIcon` falls back on purpose and several live seats have no asset, so an absent mark is a different question from an unresolvable name.

## Reading-draw self-test (`scripts/reading-draw-selftest.sh`, 2026-09-08) → prd §645

**What it guards.** One condition — `ThingContent.kindSwitch`'s `.link` arm —
and the rule that it asks TWO questions, not one:

- **has a body** → `FeedArticleText.hasBody`, which reads nothing but
  `enrichedText`. **Source-independent**, and that is the whole ruling.
- **could get one** → `FeedArticleText.readableURL`, which checks
  `FeedArticleText.sources` internally and stays two sources wide, so the
  FETCH — and therefore `NetworkReach` — is untouched by the widening.

**Why it is a separate file from `feed-reading-selftest.sh`,** which already
guards this exact pair. That harness asserts the FETCH: one shared eligibility
rule so neither the tap nor the background sweep downloads a podcast's audio
enclosure to read its first 512KB as text. Every guard in it is POSITIVE
(`readableURL` must be named here, and here, and here) and **every one of them
is still true of the condition §645 replaced** — so it would have watched the
reversion happen and printed green. What §645 adds is a NEGATIVE rule about a
different question, and a lone negative buried among positives about the
opposite question is how a rule gets deleted as a tidy-up.

**The failure it exists to catch, and why it is worth a file.** Put
`sources.contains(thing.source)` back in front of the condition and ninety-five
seats silently stop drawing words they are still holding. There is no crash, no
empty frame, no build error, and the answer path keeps working because the
words are still in the store — so an ask about a saved article still answers
correctly while the sheet shows a preview card and a door out to Safari. That
is not a hypothetical shape: it is exactly what shipped from 2026-08-21 to
2026-09-08, undetected for a year of the fetch's life, and it is the argument
for pinning it rather than trusting the branch to stay split.

**How it reads the source.** The `.link` arm is SLICED out of a 2,500-line view
file — from the `} else if …FeedArticleText.` line to the next closing brace at
the same indent — because the sheet has neighbouring branches that legitimately
name a source (`thing.source == "GitHub"`, twice, immediately above), and a
whole-file grep would either miss the reversion or fire on those. **A missing
slice is a failure, not a silent pass over zero bytes** (the
`dead-mutations-print-a-passing-line` shape). The negative guards read a
**comment-stripped** copy: the branch's own comment says "`readableURL` checks
`FeedArticleText.sources` internally", so a raw grep fires on the prose
explaining the rule — the Obsidian/Cursor lesson, fifth time.

**Five guards, eight mutations.** The draw names no source list (nor
`thing.source` by another spelling); the draw is still ASKED (deleting
`hasBody` satisfies the first guard perfectly and draws nothing); the fetch arm
survives and `readableURL` keeps its membership; the preview card stays ABOVE
the body (§455's rule, now reaching ninety-five more seats); and `ArticleBody`
tests the body against BOTH `summary` and `title` before drawing it. Mutation 1
restores the old condition verbatim. Mutation 8 is the only one that reaches
`FeedArticleText.swift` itself — the widened draw is safe only because the
fetch stayed narrow, so that file is copied into the mutation tree too rather
than read from the shipped path.

**What it cannot prove, stated rather than implied.** `ThingContent` is a
SwiftUI view and cannot be compiled Foundation-only, so nothing here RUNS the
branch — these are drift guards over source text. Whether the drawn lede reads
as an article or as a nav scrap is a question about `LinkTitle`'s extractor
against real pages: eleven of them were measured for the §645 amendment (three
of the five that drew anything drew chrome), and it needs the network.

## Readable-body self-test (`scripts/readable-body-selftest.sh`, 2026-09-08) → prd §645

**What it drives.** `Casberi/Casberi/Model/ReadableParse.swift` and
`Casberi/Shared/ReadableBody.swift`, both Foundation-only by design, compiled
WHOLE AND UNMODIFIED. `IngestSupport.decodeHTMLEntities` is stubbed as
identity — a shared utility with its own callers, and entity decoding is not
this file's subject.

**Why the file exists now and could not before.** The parse chain
(`parseReadable`, `contentRegion`, `metaDescription`, `paragraphs`,
`firstCapture`, `parseTitle`) was `private` inside `LinkTitle.swift`, which
imports SwiftData and reaches `Thing`, `OEmbed` and `ProductMeta`. Nothing on
this machine could compile it, so every claim about what the app extracts from
a web page was a claim. §645 pass 1 put that output on the thing sheet at
`reading20` rather than merely in the index, and pass 5 moved the two constants
that bound it — extracting the parse into its own file was the price of being
able to check either. **No behaviour moved with it**: `LinkTitle` still owns
the fetch, the receipts entry and `enrich`.

**The measurement that set the constants, and why it inverted the spec's own
prediction.** `docs/specs/reading-spec.md` A.5 opens by warning that raising the
paragraph limit makes a `contentRegion` MISS worse, because a page with no
`<main>`/`<article>` marker returns its whole body and paragraph 40 is the
footer. True, and it is not the shape of the problem. Fifteen real pages
through this exact code said the opposite thing louder: **leading chrome sits
in exactly the slots a six-paragraph limit spends.** A Verge article's first
six `<p>`s are "News Close News Posts from this topic will be added to your
daily email digest…" three times over, a share row and a byline; its first
real sentence is paragraph **nine**. A GitHub repo page spends paragraphs 0
and 1 on "Fork 10.8k Star 70.3k" and reaches the README at 2. So the small
limit never protected the excerpt from chrome — it guaranteed the excerpt was
nothing but chrome, because the article never got a slot to displace it. And
the marker is not the predictor either: simonwillison.net found NO marker and
drew clean prose, while GitHub found a `<main>` and drew a file listing.

Measured again through the SHIPPED constants (200 / 8,000), of the nine pages
that draw anything **five now arrive whole** (2,498–4,832 characters) and four
long ones are cut at 8,000 (~1,300 words). At 1,200, all nine were cut.

**Why 200 and 8,000.** 8,000 is `ObsidianNote.retrievalLimit` — the same
number for the same reason on the same column, and its argument is quoted
where it is used. 200 is chosen so the paragraph limit CANNOT bind first: the
first cut of this pass used 60, and the harness's pathological fixture caught
it — a page written in short paragraphs hit the paragraph limit at ~4,500
characters and was cut by the wrong bound. No page measured for §645 reached
even 40 paragraphs, so 200 only stops the regex loop running away.

**ONE bound across two binaries.** The share extension clamps the same column
in another process, from Safari's own reader text, and since pass 1 both are
DRAWN. `LinkTitle.enrich` cannot reconcile them — it bails on a row already
wearing a real title, which is exactly what a Safari share arrives with, so the
extension's clamp is final for that row. A literal in either binary is the same
article read at two lengths depending on whether you pasted it or shared it;
two drift guards read the appex for that, one of them comment-stripped.

**Nine mutations, and the two that earned their place.** The one A.5 names —
the cap back to a lede, asserted against a fixture whose article is longer than
it and must NOT end in `…`. And the one this pass's own first cut failed, which
is why it is here: a paragraph limit that still looks generous but binds before
the cap.

**What it cannot prove.** Whether a REAL page's markup yields prose — the
fixtures are shaped from measured pages but are still fixtures, and the
measurement itself needs the network, which no harness here may touch. And
nothing renders: how 8,000 characters SIT under a preview card is a device
question.

## Query-read audit (`scripts/query-read-audit.py`, 2026-09-08) → prd §646

**Reading a `@Query` array is a FETCH PLUS A PER-MODEL `Codable` SNAPSHOT, and
it is not cached between reads.** Build 537 died `0x8BADF00D` process-exit —
"failed to terminate gracefully after 5.0s", 5.588s of application CPU at 16%,
99 seconds into a cold launch — and it is the one watchdog of §614's family
whose report symbolicates: against 537's own dSYM the main thread is
`FeedScreen.roomBody.getter` at the `Corpus.hasSurfaced(things)` term, with
`_SwiftData_SwiftUI` → `SwiftData` → `Encodable.encode(to:)` → `memmove`
underneath it. On iOS 18.6, the reporting device, a source room's query carries
no `propertiesToFetch` at all (`sourceRoomLightColumns` is iOS 26+, §623), so
each row arrives with its heavy inline text.

**The count was the finding, not the line.** A built page materialised the same
array four times per body pass — twice for `safetyNetKey`, which two
`.task(id:)` modifiers share, once for the emptiness test, once for the rows —
on every page `everBuilt` has latched, on every one of the ~30 graph updates a
cold-launch bridge burst fires.

**Three checks, over comment-stripped source.** (1) A `.task(id:)` /
`.onChange(of:)` key may not read a `@Query` inline: there is nowhere to put a
guard in an argument expression. (2) A member USED as such a key must have an
early return above its read — `corpusRevision` states that ruling and
`safetyNetKey` owed it twice over. (3) A member may not read the same `@Query`
twice.

**Mutation-probed against `FeedScreen.swift` itself**: an inline `things.count`
key, `safetyNetKey` losing its guard, and a second read returning to `roomBody`
all go 0 → 1.

**The exclusions cost real iterations and are fixtures now.** Reads inside
`.task` / `.onChange` CLOSURES are events, not body passes — the two staleness
nets read the live query in theirs on purpose, and counting those reported
`listBody` as four. A ternary, and two mutually exclusive `return`s, are ONE
read: `feedThings` and `WalletHistoryScreen.visible` were the check's first two
false findings. A parameter named after the query is not the query. And a
stored property has no body, so the `@Query` declaration itself adopted the next
member's braces on the first run.

**CHECK 3 WOULD NOT HAVE CAUGHT 537.** Its four reads were spread across four
MEMBERS and three reached the query through an accessor rather than by name, so
no per-member text check could see the total. Checks 1 and 2 hold the two shapes
that shipped; check 3 is a ratchet against the obvious regression, not a proof.

**What no check here can see**, as with every watchdog in this family: the build
is clean, every other audit passed on the crashing binary, the screen sweep
photographs a healthy app, and no simulator asks an app to terminate under a
real CPU quota. The crash report is the instrument, and the dSYM is what made
this one readable — an argument for keeping archives per build rather than one.

### Readable-body self-test, amended (2026-09-08) → prd §645 amendment 4

The harness gained the half A.5's own harness section did not name: **which
hosts a scrape is fair on.** The rule is a long doc comment on
`FeedArticleText`, and a rule with no guard is a rule that gets re-broken.

Read comment-stripped, because that doc names every abstention it excludes:
`sources` must stay a NAMED list (not `allCases`, not an empty-set wildcard),
the two abstentions (YouTube, Podcasts) must stay out of it — they
pass the fairness rule and abstain for their own separate reason, so a
wholesale widening must not take them by accident — and each fetched row's
own `source` must travel into the fetch loop. That last one is a DISCLOSURE
guard, not tidiness: the sweep used to re-find the row after the fetch and fall
back to `"RSS"` when a heal had deleted it, which was harmless while every
member was a feed and files a reach to somebody's saved page under a bridge
they may not have connected once a bookmark is one (§205, build 214). Two more
mutations, both drift-only — the driver cannot run them, so they re-enter the
guards rather than the binary.

## Feed-walk self-test (`scripts/feed-walk-selftest.sh`, 2026-09-08) → prd §645 pass 3

**What it drives.** `Casberi/Casberi/Model/SheetWalk.swift` — `WalkScope` and
`SheetWalk.eligible` — Foundation-only by design and compiled whole and
unmodified. The FETCH stays in `NoteSheetSource` where SwiftData is; what is
here is the part that DECIDES, which is the part that can be wrong quietly.

**The rule.** §399 gave a journal's entries a door either side, computed on the
row's own source. §645 pass 3 gives every room those doors, and the constraint
that makes it honest is that **the walk follows the order of the list you
opened from** — not the row's source, and not the corpus. A neighbour computed
on a global `capturedAt` within a source hands back a row the list behind you
does not contain, which reads as a bug and is one.

**Why the decision is in Swift and not in the predicate.** Three of the tests
cannot be pushed down: two are a source string against a set
(`Corpus.bulkImportSources`, `Corpus.searchOnlySources`), and the kind test
rides `tags`, where a pushed-down `.contains` on an array-typed attribute is a
documented SIGSEGV (CLAUDE.md, 2026-07-21). So the fetch is bounded
(`SheetWalk.fetchWindow`, raised from §399's 2 because a run of rows can now be
rejected) and the rule runs over values.

**Failures it catches, all of which draw a perfectly ordinary pair of
chevrons**: the scope dropped on the way into the route, so the doors walk the
whole corpus from inside a room (the failure A.3 names first); the
import-receipt filter lost, which §399 paid for by hand — a door onto our own
note about a sync, from inside somebody's diary; the All room walking into a
bulk import's dump, which that list deliberately hides; a kind-filtered room
walking rows of every other kind; and a room narrowed by something no
`source ==` predicate can rebuild — the pinned room (membership is
`pinnedAt != nil`), a wallet or person scope — drawing doors at all.
**An absent door is honest; a door onto a row the list does not hold is not.**

**The drift half** pins what the pure file cannot see: `FeedSheetRoute.thing`
carries the scope BY VALUE and never a `[Thing]` (corollary 4, build 177), its
`id` folds the scope in — or the same thing opened from two rooms is ONE
identity to SwiftUI and the second open reuses the first's doors — the iPad
pane is handed the scope too, and the sheet gates on `walk.walks` rather than
on a note shape.

**One §399 rule was deliberately overturned**, and it is worth knowing which:
that pass mounted the doors for `.entry` shapes ONLY, because a vault note's
`capturedAt` is a file's modification time, so its "next" would be whatever you
last edited. The door no longer promises "the next thing you wrote" — it
promises the next row in the list you opened from, and that list is ordered by
the very same column. A door that matches the list behind it is honest whatever
that column happens to mean.

## Catalog-mode audit (scripts/catalog-mode-audit.py, 2026-09-08) — prd §653

**What it catches.** The catalogue row's verb (Allow / Sign in / Add key / Import
/ Connect) comes from `BridgeCatalog.Offer.mode`; every setup screen passes its
own `mode:` literal to `AccountPage` for the §315 chip. Two declarations of how a
seat connects is the shape that drifts — the first life of that table
(`Offer.qualifier`) missed Instagram, Snapchat and TikTok and nothing read it.
Six checks: every screen with a resolvable name and a literal mode agrees with
the catalogue; every `TokenBridge` seat is a pasted key but GitHub (a sign-in
while its device-flow id ships); every `HandleBridge` seat is a handle; every
name in the five seat sets is a real offer (the first draft named "Frames";
the offer is "Hegotá Frames"); nothing a screen
declares is one-tap in the catalogue; and **nothing rests on the fallback
unchecked** (check F).

**Check F, and why "skipped, and said so" was not enough (added by §653's own
review).** The first cut reported the eight expression-named screens
(`ExchangeSetupScreen`, `MailScreen`, `PackageWatchScreen`, the four devnet
screens, `HandleSetupScreen`) as skipped — honest, and still a hole: 14
connectable seats were left resting on `Offer.mode`'s final `return .pasteKey`
with nothing agreeing, so a new keyless registry entry or a new devnet would
have worn "Add key" silently. That is the Instagram/Snapchat/TikTok failure one
indirection over. `EXPRESSION_SEATS` now names which seats each of those screens
draws, so they are CHECKED rather than skipped (48 declarations → 60), and check
F refuses any connectable+needsSetup offer that no set, no screen and no enum
sweep asserts. The table is a second declaration, so it is guarded from both
ends: check D refuses a name that is not an offer, check F refuses an offer no
entry names — rename a seat and both fire. `HandleSetupScreen` is deliberately
absent from the table because check C sweeps its whole enum, which is stronger
than a list.

**What it deliberately does not check.** It re-states `Offer.mode`'s precedence
in five Python lines, so a reordering of the Swift `if` chain is invisible to it
while the sets stay disjoint. Its `--self-test` mutates a copy of the tree eight
ways and requires each to add a problem beyond the base, so a red tree reports
the seat that drifted rather than "the check is broken". Two of the eight are
the review's: an offer renamed out from under every assertion (F), and a mode
drifting on an EXPRESSION-named screen (A) — the second is the case that used
to be invisible, and it is the proof the table earns its place.

## Rain-tiles audit (scripts/rain-tiles-audit.py, 2026-09-08)

Guards prd §655: `TileRain` has ONE branch (source tiles), and a shower is
dealt only through `ShellChrome.rain(sources:)`, which names what falls.

**Why a script and not a rule.** The confetti half is the visible half and the
easy half. The half that actually shipped wrong is invisible to every other
check here: `refreshRoster` was ordinary stored state, so a writer that bumped
`refreshPulse` without setting it inherited the LAST PULL'S roster. Eight sites
did exactly that — both devnet send endings, four faucet/key-create moments,
a devnet's key sheet — and the result compiles, renders smoothly, honours Reduce
Motion, passes the motion audit and the ramp audit, and stands for the wrong
set of apps. Pull on All, walk into a devnet room, tap top up, and Photos and
Gmail and Strava fall over a devnet faucet claim. Nothing degrades except the
one thing the shower is for.

Five checks, each mutation-tested by a fixture in `--self-test`:

1. **No confetti in the layer** — `TileRain.swift` declares no drop colour
   palette, sets no `dot.backgroundColor`, and `Drop.tile` is non-optional. The
   optional is the tell: a colourless drop being representable is how the berry
   branch comes back.
2. **`refreshRoster` is `private(set)`** — the door is the guarantee.
3. **Nobody bumps `refreshPulse` or assigns `refreshRoster` outside
   `ShellChrome`.**
4. **`refreshHue` appears nowhere** — a stored value every writer set and no
   view read is §83's fake status, and its return brings the colour path back.
5. **No `rain(sources: [])`** — an empty roster deals nothing, which is honest
   when reached (nothing connected) and never worth writing.

Comments and string literals are stripped first. This is the Obsidian/Cursor
lesson earned a fifth time: the callers document the rule by naming the very
properties it forbids, so a raw grep fires on the prose explaining it. The
self-test has fixtures for both (`COMMENTED_CALLER`, `STRINGED_CALLER`) and for
a legitimate READ of the pulse, which is what `MainSurface` does every body pass.

Checks 5 and 6 came with the §655 amendment, which split the two jobs
`refreshPulse` was doing — dealing the rain, and keying `FeedScreen`'s memoised
room head. Six sites bumped it for the second reason alone, so changing a watch
list dealt a shower as a side effect; the unwatch bumped twice, so removing an
address rained twice, seconds apart. `roomRevision` moves the head and draws
nothing, `refreshRooms()` is its door, and neither counter may be bumped from
outside `ShellChrome`.

**What it deliberately does not check.** Whether the seat a caller names is the
RIGHT seat — a Frames card raining another seat's tile passes. Whether the tiles read
well: `BridgeIcon`'s glyph fallback for a seat with no bundled asset (Wallet is
one) is the intent, but only a device proves it looks like an app tile.

## Row-window self-test (scripts/row-window-selftest.sh, 2026-09-08) — prd §657

The bound that keeps a long list from costing a sheet drag ten seconds of wall
clock. Build 539 died `0x8BADF00D` scene-update — `ProcessVisibility:
Background`, 10.358s of application CPU at **16%** — with a `_UISheetInteraction
handlePan:` at the bottom of the stack and a full `List` content update at the
top. Three facts, none of them a bug alone: UIKit lays a sheet's hosting view
out **synchronously on every drag offset change** (a drag to dismiss is enough,
no resizable detent required); SwiftUI's `List` resolves each row's index by a
**linear walk** of its shadow collection, making one update O(rows × sections);
and a backgrounded app runs at ~16% of a core, the same throttle §614 measured,
so a render costing 1.5s of CPU exceeds the ten-second wall.

`PersonRoomScreen` — the room behind a tapped face, presented as a sheet from
`FeedScreen`'s `.person` route — drew every row the corpus holds about one
person in ONE unbounded `List` section. After an X archive (§307: 10,000 posts)
that is thousands. Every other `List` in the app was already bounded; this was
the outlier, and it was the one behind a sheet.

**What it checks.** `Model/RowWindow.swift` is Foundation-only, so the harness
compiles it WHOLE AND UNMODIFIED and drives the shipped logic: the slice never
exceeds the budget, growth is one screenful per step and stays linear, the
"Show older" opener is drawn when and only when rows were held back (§83 — a
control that reveals nothing is a dead control), a list that exactly fills the
budget offers none, a wide window over a narrow slice still draws it whole (what
makes the person room's monotonic `windowSteps` safe across a filter change),
and a negative step floors at one screenful. Eight drift guards read the wiring
the compiled functions cannot prove about themselves — that the room slices
through `RowWindow`, that its `ForEach` draws the window's rows, that the merge
stays MEMOISED (`merged` sorts n log n stored-property reads, and a body that
merges for itself pays that per drag frame), that growth is a TAP, that the
`.person` sheet mounts a `DSHapticSink` (a sheet covers the shell's listener, so
without one the opener's tap is silent on the room's primary door), and three
NEGATIVE ones — `ForEach(merged`, a body merging for itself, `.onAppear` growth.
The negative sweeps read a COMMENT-STRIPPED copy, because both guarded files
document §657 by naming the shape they must no longer have (the Obsidian/Cursor
lesson, paid for twice before in `category-fold-selftest.sh` and
`ondevice-selftest.sh`); the positive greps read raw source, because a rule
spelled only in a comment is not wiring. Twelve mutations, twelve caught, plus a
positive check that prose naming the retired shapes does not false-fire.

**What it deliberately does not check.** That the fix works. The build was
clean on the crashing binary and every static audit passed on it; **no simulator
backgrounds an app under a CPU quota**, so this is `-quickActionProbe`'s
bargain — the harness proves the room draws a bounded list, and the ten-second
wall is a device fact.

**Known and not done.** `PersonRoomScreen.load()` still fetches unbounded (an X
person cannot be found by a `#Predicate` — the handle sits on `parent`, inside
the words, and on `authorHandle` only for likes), which is a one-per-open cost
and not the per-frame one. `WalletHistoryScreen` draws an unbounded `@Query`
grouped by day and is the same shape; it is PUSHED, not presented, so it is not
this crash.

**The review pass.** `/code-review` on the fix found three things, all fixed and all now guarded above: the window bounded SwiftUI's list-diff term and left `merged`'s own n log n sort growing with the corpus on the same per-frame path (memoised into `mergedRows`, `.live` at the handoff); the opener's `DSHaptic.tap()` was silent on the room's primary door, because a sheet covers `RootShell`'s listener and this room is not a `DSTray`; and the harness's own negative sweeps read raw source, against the rule this repo has already paid for twice.

## Lead-body audit (scripts/lead-body-audit.py, 2026-09-15)

The wiring behind §772's ladder. It exists because of the shape of the defect
that produced §772: **the lead rendered perfectly, every audit was green, and
what was wrong was what was not there.** §766 ruled that a room's lead is one
well with a statement, a body and a foot, and the body zone shipped with one
possible filler — `thing.summary`. An article has one. A notice, a screenshot, a
chat, a contact, a receipt do not. So the ruling reached RSS and left every other
kind drawing a sentence over 176pt of black, and nobody saw it until a user sent
a screenshot of an X notice naming eight people with one face drawn.

No screen sweep catches that class, because the screen looks fine. Five checks,
static, no build.

1. **Every `FeedLedeFace.Kind` arm reaches the body.** The four faces are one
   `switch` in `FeedLedeCard.cover`, and `bodyBlock` is drawn OUTSIDE it, once,
   for all of them — a picture cover with a cast still has a cast. A call inside
   an arm gives the ladder to one face, which is how the summary became the only
   filler to begin with.
2. **The fit candidates are literal, never a loop.** `ViewThatFits` measures its
   SUBVIEWS, and a `ForEach` is one subview however many rows it makes — so
   `ViewThatFits { ForEach(fits) { … } }` compiles, renders, and silently always
   picks the first candidate. Unseeable in a screenshot: the lead looks right for
   every thing short enough not to need the fit.
3. **The cast is a shelf, not a pile.** `FacePile` is the 20pt overlapping
   proof-line detail; the lead's cast is the body's whole payload, and
   overlapping hides all but the first face. One grep apart, and a reviewer
   reading `DSLeadCast` cannot tell which was meant.
4. **The lead's quote draws no well.** `SocialQuoteCard` is `dsWell` — right in a
   row (§749: rows stand on nothing) and wrong in a lead, which since §766 IS a
   well. A well inside a well is the plate-on-a-plate §759 spent a pass deleting,
   and it would be the last one in the app.
5. **Every `BodyRung` has an arm in `rungView`.** A rung the model offers and the
   view swallows shows up as "the lead just doesn't fill for this kind" and
   nothing louder — `rungCap` draws only the richest two, so a missing arm is
   invisible on every thing that has a different rung above it.

**What it deliberately does not check**, so it stays honest about its reach:
whether the rungs are the right ones or in the right order (§772's ruling and a
person's judgement); whether anything FITS, which needs a device — eight
candidates at AX5 type on an SE is a layout question and this file cannot see a
clipped shelf; whether `fillsTheBox` decides WELL, as opposed to being asked; and
anything about a room `Head`, whose box is `LeadFit`'s and whose rows are
`room-chassis-audit.py`'s.

The self-test breaks each check against a copy of the real tree: a cover with no
`bodyBlock`, a `ForEach` inside `ViewThatFits`, the cast drawn as a `FacePile`, a
`dsWell` inside `DSLeadQuote`, and a `BodyRung` case with no arm.

## Self-test lock (scripts/selftest-lock.sh, 2026-12-15)

Three sessions running self-tests at once took the Mac to a load of 73 on 8 cores: each test fans out a `swiftc` per mutation, and only `xcodebuild` was queued. Every `*-selftest.sh` now re-runs itself through one machine-wide `flock`, so tests from different sessions take turns. `verify.sh` and `verify-mac.sh` hold it once round their whole parallel batch, and a hosted runner (`CI`) skips it. It is not the build lock, so at most one build and one self-test run together. `selftest-lock-selftest.sh` fails a new self-test without the guard line. Not covered: the python audits, and `swiftc` run by hand.

## Harness-exists audit (scripts/harness-exists-audit.py, 2026-09-08)

The missing half of the check-completeness guard. That guard globs the disk and
fails on a check the pass never RUNS. This is the reverse: a check the pass runs
that **is not in the repository**.

**It broke main for ten minutes on 2026-09-08, and no local build could see it.**
A commit took one session's `verify.sh` harness wiring, its ledger entry and its
CLAUDE.md index lines, but not the three files doing the work, because those were
still untracked — `git add -A` picks untracked files up and a plain `git commit -a`
does not. HEAD then wired a harness that was not in the repo and cited a fix it
did not contain. Every session's own build stayed green throughout, because every
working tree had both halves; only a fresh clone would have failed, and it would
have failed at the completeness step above with a confusing error. Same class as
build 176's "caller without callee"; scripts are where it is cheap and exact.

1. **Every cited script exists on disk** — a rename or deletion that left a call
   behind. The ordinary, local form.
2. **Every script HEAD's `verify.sh` cites exists at HEAD.** Framed
   HEAD-against-HEAD on purpose: it never sees uncommitted work, so writing a
   harness and wiring it before committing does not fail the pass. It fires only
   when the COMMITTED tree is inconsistent — precisely when everyone else is
   broken and nobody local can tell. Deliberately NOT "cited and untracked",
   which would fire on ordinary mid-work and push people toward `git add` in a
   repo whose shared index makes that the dangerous move.

Comments are stripped first: a retired script named in a comment is history, not
a call, and cannot break a run (the Obsidian/Cursor lesson, a sixth time).

**Mutation-tested against the real failure**, not a fixture: replayed in a
detached worktree at `08b98bc0`, both checks fire and name
`scripts/row-window-selftest.sh`.

**Ceilings.** Reads `verify.sh` only, not `verify-mac.sh` or the nightly
wrappers. Cannot see a script reached through a variable. Says nothing about
whether a cited script WORKS — only that it is there to be run.

## Way-back audit (`scripts/way-back-audit.py`, 2026-10-12)

User: "make sure every screen has a way to get back to previous". On the phone
nothing pushes (prd §1132), so every screen is a sheet and a swipe down goes
back; a screen traps you only by switching that off. The audit checks the four
ways to: a `.fullScreenCover` (its view must reach `dismiss()`,
`.dsSheetDismiss` or an `onCancel`, and an `if` with no `else` around its
content fails, because the false branch is an empty cover), an unlisted
`.interactiveDismissDisabled`, `isModalInPresentation = true`, and a
`.navigationBarBackButtonHidden(true)` with no `DSSwipeBack()` within three
lines (the Mac's pushes, prd §767).

It found one: the thing sheet's photo zoom drew `if thing.isLive { PhotoViewer }`,
so a heal deleting the row under an open zoom left a black cover with no close.
The cover now takes plain values copied at the tap (`PhotoZoom`). Run against the
pre-fix file, the audit names that line.

Not checked: that the dock's seat draws on a pushed screen, or that a close
control is reachable on screen. Those are runtime facts, for the screen sweep.

## Dead-closure audit (`scripts/dead-closure-audit.py`, 2026-09-10) → prd §669

**What it catches.** A SwiftUI view hands its verbs out as closure properties, and one of them is declared with a no-op default:

```swift
var onRename: (String) -> Void = { _ in }
```

A control then calls it. The compiler is content, every other check here is content, the control renders perfectly, and it does nothing — for every call site there will ever be, because nothing ever passed it. That is §83's dead control with a type signature in front of it, and this app shipped it three times in ONE file: `onWatched: {}` (a discovery list that could not add), `onScope` (passed by the call site and called by nobody, the mirror image), and `onRename`, which the user long-pressed and reported as *"when i click it nothing happens"*. The middle one was fixed by wiring the property beside it and leaving this one inert, under a comment saying nobody had reported it.

**The check**, static, no build: a view property whose default is a no-op closure, and which the declaring file mentions, must be supplied by some call site. Two subtleties, both found by running it against the real tree rather than reasoned out:

* **A forward under the property's own name is not a supply.** A call like `DetailContextMenu(onRename: onRename)` is what made this bug look wired to a grep. Written the obvious way — `name\s*:\s*(?!name\b)` — the regex engine backtracks the `\s*` to nothing and matches anyway; the "not itself" test has to live inside one lookahead. Its own self-test caught that on the first run.
* **A trailing closure IS a supply.** `DSScopeTiles(sections:active:attention:) { picked in … }` fills the last closure property with no label anywhere to grep for, and the first cut reported such a call site as a dead control. (The worked example was `AgentKeyPicker` until prd §871 deleted it with the Settings key card.) So the check resolves each type's property order and balances a construction's parens to see whether a `{` follows.

**What it deliberately does not check**, so it stays honest about its reach: an OPTIONAL closure (`var onX: ((String) -> Void)? = nil`) — the honest form, whose `nil` is readable at the declaration and which every caller here gates its control on; whether a supplied closure does the right thing (a call site passing `{ _ in }` out loud is at least a decision a reader can see); and `GenUI/`, carved out for the reason `primary-verb-audit.py` and the ramp audit both carve it out.

**A census, reported and never failed on**: a no-op default the declaring file never mentions promises nobody anything, and deciding whether to delete it is a judgement call this check does not make. On the tree it was written against, one line — a room card's `onOpenSend`, supplied by `FeedScreen` and called by nothing, the same wiring broken from the other end.

**What it found on its first clean run**, besides reproducing §669 from the shipped tree: `Composer.onHeight`, an `.onGeometryChange` firing on every layout of the agent surface to hand a height to a no-op, obsolete since §581 made that surface fill rather than hug. Deleted.

**Self-test**: five fixtures (the bug verbatim, a supplied property, an unmentioned default, an optional, a `GenUI/` file) and four mutations — supply it and the finding clears; forward it under its own name and the finding stands; stop mentioning it and it drops to the census; supply it by trailing closure and the finding clears.

## ShareLink style audit (`scripts/sharelink-style-audit.py`, 2026-09-11) → prd §693

**What it catches.** A share control left on the AUTOMATIC button style inside a `List` row. A `ShareLink` is a Button, and SwiftUI gives a row's tap to an automatic-styled button inside it — so the control is not a button in a row, it is the row.

The user's report was the whole diagnosis: *"i have three rss feeds but am unable to add another. when i go to paste one in a share sheet opens."* `RSSScreen`'s OPML off-ramp had no `buttonStyle`, an account page draws its whole act as ONE row (`AccountPage.actSection`), and the export link and the follow field therefore shared a cell. Reaching for the field raised the share sheet. The link is drawn only `if !rss.feeds.isEmpty`, which is why an empty RSS screen worked and a furnished one did not — the "three feeds but can't add a fourth" half and the "a share sheet opens" half are one line, and reading them as two sends you into `RSSStore.add`, which is fine.

**The check**, static, no build: a share control drawn in content carries `.buttonStyle(.plain)` (or `.borderless`, the older spelling of the same intent). `ShareLink` and `ThingShareLink` both count — exempting the wrapper would move the same nothing one level down.

**Three carve-outs, each stated rather than assumed:**

* **A menu builder** (`Menu { }`, `.contextMenu { }`, `.swipeActions { }`, `.toolbar { }`) — there the automatic style is the right one, and a plain style drops the system's own row chrome. Two sites.
* **A forwarder** — a `ShareLink` inside a wrapper whose label is the caller's (`{ label() }`, i.e. `ThingShareLink`). The style belongs to the call site, which the check reads on its own. Three sites.
* **A menu extracted into its own View** — `FeedScreen`'s `RowVerbMenu`, whose body IS the menu's items and which is raised from a different file. A brace stack cannot see that, and the first run against the real tree reported a correct menu as a defect. Resolved BY CALL SITE (a type constructed inside a menu builder anywhere in the tree), never by name: "it ends in Menu" is a convention, and a rule may not rest on one.

**What it deliberately does not check.** Every other automatic-styled button in a `List` row — the same SwiftUI rule governs them all, but outside a list the automatic style is fine and no text check can tell which is which; the share sheet is singled out because its misfire is silent and modal, doing something dramatic and plausible instead of nothing. `PasteButton` cannot comply (it refuses custom button styles by design) and the entry rows carrying one have the same row-wide behaviour — noted rather than left to be rediscovered. And a view drawn both as menu content and as content would be carved out on both halves; none exists today, and the census names all six carve-outs so that stays checkable by eye.

**What it found besides the report**: `CalendarHeatmapHero`'s share glyph (`GenUI/GenRenderer.swift`), unstyled, in a card the feed draws as a `List` row — a tap anywhere on the year could have raised the share sheet. Nobody had reported it.

**Why nothing else here could see it.** The build is clean; both styles render pixel-identically, because a `ShareLink` draws the label it is given either way; no screen sweep or screenshot opens a system share sheet; and `-rssFeed` drives the follow path without touching the field. Text over the source is the only instrument that reaches this class.

**Self-test**: seven fixtures (the shipped shape verbatim, its styled twin, two menu sites, a forwarder with a styled and an unstyled call site, an extracted menu view, and a string carrying `//` and an unbalanced-looking `(x)` that must not derail the scan) and six mutations — style it and the finding clears; unstyle the passing screen and it fires; `.borderless` passes; a neighbour's `buttonStyle` does not clear it; moving a link into a menu carves it out; raising a menu view as ordinary content brings it back.

## Defaults-lock audit (`scripts/defaults-lock-audit.py`, 2026-09-14) → prd §721

**What it catches.** A lock held across a `UserDefaults` write. That write posts `didChangeNotification` **synchronously, on the calling thread**, SwiftUI observes it (`UserDefaultObserver.userDefaultsDidChange` → `Update.enqueueAction` → `Update.begin`), and the observer takes the update lock that every view body already holds — while the body waits for the store's lock. Two locks, two orders, main thread dead, watchdog kill.

Build 570's report names both halves: main in `ViewBodyAccessor.updateBody` → `__psynch_mutexwait` on `BridgeHealth.lock`; a bridge sweep on the cooperative pool holding that lock and stuck in `_MovableLockLock` under `postNotificationName:`; three more sweep threads queued behind it. The user saw it as *"touching the app catalog icon in top is inactive and leads to crashing on multiple pages"* — every control on every page was inactive, because the main thread was not slow, it was deadlocked.

**Three checks**, static, no build:

1. No defaults write (`set`, `setValue`, `removeObject`, `removePersistentDomain`, `register`, `synchronize`) inside a critical section — written inline, in a `defer`-unlocked function, or inside `withLock { }`. An unlock inside a `defer` does not close a span; reading it as the end would clear every finding in this repo's own stores.
2. **The same one call deep** — a helper in the same file that writes defaults, called from inside a critical section. This is the only form that catches build 570: `BridgeHealth.record` held the lock and called `save`, so no locked line was itself wrong.
3. No `NotificationCenter.post` inside a critical section, inline or one call deep — the general form of the same hazard, and what a defaults write does behind your back.

The defaults **receiver** is derived per file — a binding whose value is a `UserDefaults` (`let d = UserDefaults.standard`, `UserDefaults(suiteName:)`) or a parameter typed as one — never a hardcoded name list, so a store spelling it `prefs` is covered and a `.set(` on a dictionary is not a finding. All four Swift source roots are swept, `ShareExtension` included.

**Measured**: ten findings across five stores over the pre-fix tree (`BridgeHealth` ×3, `FeedFreshness` ×4, `NetworkLedger`, `AgentSpend`, `AppMetrics`), zero after. Self-test: nine mutations, including a clean fixture that must stay clean, a defaults READ under a lock (fine — a read posts nothing), a `.set(` on a non-defaults receiver (fine — the check reads receivers, not verbs), and a write outside every lock (fine — the rule is about the lock; a check that failed on every defaults write in the tree would be turned off inside a week).

**What it deliberately does not check.** An actor, a `DispatchQueue.sync` or `MainActor.assumeIsolated` holding the same call-out — the crash was an `NSLock` and a sweep for every serialization primitive would be mostly false alarms this file cannot judge (`EmbeddingIndex.serialized` is the one queue with the same shape, and it writes no defaults). Whether a view body reads a lock-guarded store at all: it should not (prd §628) and hundreds do through `AccountPageState.of`; making that read cheap is what the memoised caches are for, and this closes the half that kills the app. A write two helpers deep; none exists, and `--census` names every helper resolved.

**Why nothing else here could see it.** Both builds are clean. The deadlock needs a bridge response and a body evaluation to overlap on a device — a simulator sweep with no keys makes almost no requests, and every screenshot pass and probe launch renders perfectly. The instrument is text over the source, and the fix (`Model/DefaultsWrite.swift`, one serial queue) is what makes the rule enforceable rather than merely stated.

## Moved from CLAUDE.md (2026-09-14)

Verbatim. CLAUDE.md now carries a one-line index entry for each, pointing here.

- Backed by a **PUBLIC** GitHub remote `origin` → https://github.com/alexanderchopan/casberi (public by the user's choice, confirmed 2026-08-02 — this doc said "private" until then, which was wrong). Two things follow, both load-bearing: **every commit is world-readable the moment it lands** (the auto-push below is immediate), so nothing secret may EVER be committed — real keys live in the macOS login Keychain via `scripts/dev-keys.sh`, and the only credentials in-tree are ones that are safe in public by design (the Reown/WalletConnect project id, a Dropbox app key — both public identifiers, not secrets); and Actions minutes/storage are FREE for public repos, so nothing here counts against the account's Actions allowance. A `post-commit` hook auto-pushes to `origin` in the background on every commit (off-site backup) — so `git commit` alone keeps the backup current; a manual `git push` is only needed if a push failed while offline (see `.git/last-autopush.log`). Commit workflow is unchanged otherwise: solo, straight to `main`, no branches/PRs required. Note: committing/pushing to `main` is NOT a release — releasing is the separate archive+upload step (`scripts/testflight.sh`).
- **The pass was mostly IDLE CORES, and the instrument came first (PERF). Measured before touching anything: a cached harness phase ran ~6min of which the last ~4 were ONE harness on ONE core while seven sat idle; the room-head step spent ~90s on 28 COLD APP LAUNCHES; the Catalyst target was compiled TWICE per pass; and NO STEP IN THE PASS WAS TIMED** → docs/verify.md · prd §612
- **Dead-closure audit (scripts/dead-closure-audit.py, 2026-09-10) — a control calling a closure property nothing ever supplies. A no-op default (`= { _ in }`) compiles, renders and does nothing forever; a forward under the property's own name is not a supply, a trailing closure is** → docs/verify.md · prd §669
- **Defaults-lock audit (scripts/defaults-lock-audit.py, 2026-09-14) — a lock held across a `UserDefaults` write. That write posts its change notification SYNCHRONOUSLY on the calling thread, SwiftUI observes it and the observer takes the update lock every view body holds — while the body waits for the store's lock. Build 570 died of it: main in `ViewBodyAccessor.updateBody`, a sweep holding `BridgeHealth.lock` inside `postNotificationName:`, three more threads queued behind. Checks one call deep, which is the only form that catches it; ten findings before, zero after** → docs/verify.md · prd §721
- **ShareLink style audit (scripts/sharelink-style-audit.py, 2026-09-11) — a share control left on the AUTOMATIC button style inside a `List` row becomes the ROW's action. An account page's act is ONE row, so RSS's unstyled "Export as OPML" ate the follow field's taps: with feeds followed you could not paste another, and the share sheet rose instead (user: "i have three rss feeds but am unable to add another. when i go to paste one in a share sheet opens"). Five of six sites already carried `.buttonStyle(.plain)`; both styles render identically, so nothing but text over the source can see it** → docs/verify.md · prd §693
- **Design-template audit (scripts/ds-template-audit.py, 2026-09-13) — a plain `ProgressView()` is `DSSpinner`, the reading sheet's detents are `dsReadSheet`. The §715 sweep also added `DSPushRow`/`DSChevron`/`DSMoreLink` (a row with a chevron), `DSToggleRow` (a List setting), `DSEmptyState`, and moved `Chip` to `Design/` — reach for those before drawing one by hand. **Check C (2026-09-15): a capsule drawn as the ground of other content outside `Design/` fails — a choice is `Chip`, a fact is `DSStamp`, a verb is a row (`DSDoorRow`, `DSCopyRow`, `DSPushRowTrail`); drawings standing alone (tracks, bars, ticks) are not matched, and the exemptions are a per-file ratchet.** **Check D (2026-09-28, prd §965): a `Button` styled `.plain` fails, `Design/` included — a row or a word takes `RowPress`, a disc, chip, face, tile or slab takes `PressSpring`. The modifier's chain is walked back to its head, so a `ShareLink`, a `Menu`, a `Link`, a `NavigationLink` and `content.buttonStyle(.plain)` in a ViewModifier are not matched; a style handed to a container of Buttons is the stated ceiling. The dock chip, the dock folder, the face door (its tap is a `highPriorityGesture`, so a style there is dead), the tray scrim and the keypad (draws its own pressed circle) are a ratchet, `EXEMPT_PLAIN`. Its first run found 196. The sweep would have blinded `connect-shape-audit.py` check 3, which was keyed on `.plain` — that regex takes the two press styles now and a fixture proves it (the §720 class)** → prd §715 · §746 · §965
- **Feed-walk self-test (scripts/feed-walk-selftest.sh, 2026-09-08) — next/previous on EVERY room, and the walk follows the LIST you opened from. `FeedSheetRoute.thing` carries a `WalkScope` VALUE (never a `[Thing]` — corollary 4), its `id` folds the scope in, and a room whose membership no `source ==` predicate can rebuild draws NO doors** → docs/verify.md · prd §645
- **Readable-body self-test (scripts/readable-body-selftest.sh, 2026-09-08) — the page extractor, compiled at last (`ReadableParse.swift` + `Shared/ReadableBody.swift`). 6 paragraphs / 1,200 chars were the WRONG WAY ROUND: leading chrome sits in the slots a small limit spends. Now 200 / 8,000, ONE bound across app and appex; also pins WHICH HOSTS a scrape is fair on. **Paragraphs (amendment 4): the parse keeps the page's breaks and `ReadableBody.paragraphed` breaks a flat body every three sentences at DRAW time; amendment 5 walks `<h2>`/`<h3>` too, stored as `# …` lines, a heading is HELD until a paragraph follows, and `NoteSheet.blocks(headings:)` is the one marker a non-markdown body takes** → docs/verify.md · prd §645
- **Reading-draw self-test (scripts/reading-draw-selftest.sh, 2026-09-08) — the sheet's `.link` arm asks TWO questions: *has a body* draws (source-independent), *could get one* fetches (keeps its list). The reversion renders as an ordinary sheet and was invisible for a year. §709 (2026-09-12): the arm resolves `LinkShape` ONCE; an article draws the ART (never the card's headline), the words, then the door (`ArticleDoor`) — and the lede once (`summaryBlock` gated on `readsAsArticle`, `ArticleBody` stands in)** → docs/verify.md · prd §645 · §709
- **Figure self-test (scripts/agent-panel-selftest.sh, 2026-08-07; the panel went in §386p and the chip peek in §836 — it now proves the answer dial's floor and the money formatter)** → docs/verify.md · prd §334 · §836
- **iCloud copy only (deprecated):** building inside the iCloud folder **fails codesign** ("resource fork, Finder information, or similar detritus not allowed"; `com.apple.provenance` xattrs are SIP-protected). There, add `-derivedDataPath "$HOME/Library/Developer/CasberiDD"`. Not needed from `~/Developer/casberi`.
- **There IS a test target, and until 2026-08-19 nothing ran it.** This line said "no test target — the GenParser tests were never persisted" and was WRONG: `Casberi/CasberiTests/GenParserTests.swift` holds eleven swift-testing cases over `GenParser`, `CasberiTests` is a real `bundle.unit-test` target in the pbxproj, and the shared scheme has a `TestAction` with two `TestableReference`s. What was missing was the RUN — `verify.sh` built the app scheme and stopped, so the tests could have rotted against any `GenParser` change with no signal anywhere, and this doc described the absence while the target sat in the tree. `verify.sh` runs `xcodebuild test -only-testing:CasberiTests` after the build now. **It is also the pass's only door to `@testable import`**, which matters more than the eleven tests do: every `swiftc` harness in `scripts/` compiles Foundation-only files against stubs BY CONSTRUCTION, so the whole SwiftData half of the tree (`Thing`, all 31 `…Source.swift` files, ~4,600 lines) is invisible to them. Anything needing a real `ModelContext` belongs in this target.
- **Schema versioning (RULE, 2026-07-15):** `Casberi/Shared/ThingSchemaVersioning.swift` holds `ThingSchemaV1`/`ThingMigrationPlan`. A purely additive `Thing` change (new optional property, a new `@Attribute` on an existing property) needs nothing — SwiftData infers it. A BREAKING change (rename, type change, a removed property) needs a new `ThingSchemaVN` + a `.lightweight` migration stage there — CloudKit mirroring supports lightweight migration only, so a change that can't be expressed that way isn't a migration-plan problem, it's a new-field-plus-backfill problem. Skipping this on a breaking change no longer crash-loops installs (`SharedStore.containerWithFallback()` degrades to CloudKit-off, then in-memory, instead of `CasberiApp`'s old `fatalError`) — but a real migration is still the right fix; the fallback is a safety net, not a substitute.
- **CloudKit Production is a SEPARATE ship (RULE, 2026-08-01) — see docs/cloudkit-deploy.md.** "SwiftData infers it" above is true of the STORE and says nothing about CloudKit: Development auto-creates a new field the first time a dev build syncs it, **Production never does**, and TestFlight/App Store builds mirror to Production. An undeployed field doesn't fail loudly — CoreData exports only non-nil attributes, so plain notes sync while every voice note, social post and screenshot silently fails its export forever. Nothing in the build or `verify.sh` can see this. So a new `Thing` property isn't shipped until it's in Production: update Development with `xcrun cktool import-schema`, then promote in the CloudKit Console (`cktool` refuses every production write by design). Found 20 fields behind on 2026-08-01, undetected because no shipped iOS build had the iCloud entitlement at all, so Production sync had never once run.
- `-metricsProbe` `-metricsForget` — what MetricKit has handed this app (prd §622, 2026-09-05, Model/AppMetrics.swift): one `metricKit|` line per line the Diagnostics screen would draw, through the SAME `AppMetrics.report()`. **Reports EMPTY on the simulator, always, and that is correct** — MetricKit delivers on real hardware only, so a pass here is not evidence the feature works (`-quickActionProbe`'s bargain). The reading is proven by `scripts/metrics-selftest.sh`; delivery is a device check. `-metricsForget` clears the remembered diagnostics first (the system's own store is not ours to clear). Signposts (`Model/AppSignposts.swift`) put Launch / ForegroundSweep / AskFirstPaint / AskSettled into the daily payload as duration histograms from real devices — `docs/specs/perf-spec.md` P0, running by itself → docs/verify.md · prd §622
- **Harness-exists audit (scripts/harness-exists-audit.py, 2026-09-08) — the completeness guard runs ONE WAY (a check nothing runs); this is the mirror, a check the pass RUNS that is not in the repo. A commit took a session's harness wiring without its untracked file and main cited a harness it did not contain for ten minutes — invisible to every local build, because every working tree had both halves. Check 2 is HEAD-against-HEAD so it never fires on your own WIP** → docs/verify.md
- **Rain-tiles audit (scripts/rain-tiles-audit.py, 2026-09-08) — every shower is app TILES and NAMES its sources; `refreshRoster` was stored state, so eight bare pulse bumps rained the LAST PULL'S set. The amendment split `refreshPulse`'s TWO jobs (deal the rain / key the memoised room head): a list change calls `refreshRooms()` and draws nothing — an unwatch used to rain TWICE. Rain when sources were ASKED or something ARRIVED; `refreshRooms()` when a LIST changed** → docs/verify.md · prd §655
- **Source-alias audit (scripts/source-alias-audit.py, 2026-09-08) — a RENAMED seat's old rows resolve to no seat: no fold, no mark. A one-shot migration can't fix that on a CloudKit store — rows arrive after it has run. §650: a rename that moved the REF namespace too converges HALF-WAY — the row looks right and the coin lands twice** → docs/verify.md · prd §647 · §650
- **Background-launch audit (scripts/background-launch-audit.py, 2026-09-07) — the shell must not be built for a scene connected in the background, the third `0x8BADF00D` of §614's family; amended the same day (eight checks, seventeen fixtures, three of them build 537 verbatim) after its first cut read `applicationState` and blanked the Mac** → docs/verify.md · prd §642 · §642b
- **"Once in a while it lags" (2026-09-08): a sweep's ~45 per-bridge saves each re-ran every mounted `@Query` — `SaveCoalescer` holds only a bridge pass's own saves (the `landing` task-local, `BridgeRefresh.landingTask`) and writes one per burst, autosave MEASURED never to fire on its own; `StoredPixels` decodes OFF main via `preparingForDisplay()` and is forgotten per row, never flushed per sweep; the swipe budget's lift waits for a still finger (`ShellChrome.scrolling`, read from a task). Sweep line reads `saves=N asked=M` (scripts/save-coalescer-selftest.sh). **AMENDED 2026-09-09 ("the NAV bar is now very laggy"): the flag STUCK — a room swapped or a screen popped mid-deceleration never reports `.idle` — so every room reached from the dock waited the whole 3s cap, headless and bounded. `land` and `onDisappear` clear it, the lift also waits on `ShellChrome.dockBusy` (a finger on the strip or its flick), both flags `@ObservationIgnored`; room-perf-selftest B7** → docs/verify.md · prd §658
- **"It's not great on scrolling" (2026-09-09): the row's long-press menu was built PER ROW on every body build (`contextMenu(menuItems:)` is non-escaping) and led with a `content` fault plus a detector pass — `RowVerbMenu` is a View, so the verbs derive when the press raises it; every row met by SCROLLING waited out the first screen's stagger (`min(index, 12) × step` — 0.34s invisible before the fade) — past `RowEntrance.cascadeWindow` from `shapeWaveAt` a row shows at rest, no animation (a delay of zero would still animate three modifiers per entering row on main); `captureRestingLook` asks `chrome.scrolling`, because the fold's 60pt floor let a scroll's first 60pt read as "at the top" and admitted a `drawHierarchy` mid-scroll. `row-cost-audit.py` + room-perf-selftest B8** → docs/verify.md · prd §661
- **Build 525 on a phone: a SQL COUNT in a settings BODY burned 90s of CPU, the crash screen cut off the leaf, and the first real launch number is 1.3s (2026-09-06). A fetch or a Keychain read belongs in `onAppear`/`.task`, never in a body or a computed property a body reads** → docs/verify.md · prd §628
- `-rainPulse <s>` (**was `-berryPulse`; `BerryRain` is now `TileRain` — it rains no berries and the app's mark is an OCTOPUS, user 2026-09-08**) — bumps `ShellChrome.refreshPulse` after a delay: the pull delight without a gesture. NSLogs "rainPulse: dealt N tiles". Tiles with NO exception; deal one ONLY via `ShellChrome.rain(sources:)` (`refreshRoster` is `private(set)`, `refreshHue` deleted) → docs/verify.md · prd §655
- **RULE (user, 2026-07-31): a new bridge is not done until its API hosts are in the "What this app reaches" registry** (`Model/NetworkReach.swift`, prd §205) — the privacy screen that makes "no server, nothing routes through us" checkable rather than merely claimed. Enforced by `scripts/network-reach-audit.sh` (runs in `verify.sh`, static, no build): every host literal in the app must appear EITHER in that registry OR in the audit's explicit non-reach denylist (permalink/display hosts the person's own browser opens on tap, setup doors a connect screen opens, demo placeholders). An entry names the SERVICE, its `reach` (`.always` / `.whenConnected(bridge:)` / `.onTap`), a plain-words `purpose` saying what the request carries, and the hosts. **This is a ship gate, not a nicety**: a bridge whose host nobody disclosed makes the app's own privacy screen quietly wrong, and a TestFlight build is on testers' devices before anyone notices. Shipped as exactly that failure on 2026-07-31 — the Stripe pass ran `catalog-sync.sh` and the liveness audit BY HAND, both green, and never invoked the reach audit, so `api.stripe.com` went out in build 214 undisclosed. **The lesson is mechanical, not moral: run `scripts/verify.sh`, not the audits you happen to remember** (`LAUNCH_CYCLES=0` skips only the slow relaunch loop, never the static head). **A host BUILT at runtime is not a host literal (prd §289, 2026-08-03)** — the audit's regex matched nothing at all in `"https://\(chain.network)…"`, so five per-chain Alchemy RPC hosts reached on every wallet sweep went undisclosed for the wallet's whole life, and the RECEIPTS screen found them, not the audit. Two checks now cover it: interpolated forms must name a declared family (coarse — it could not have caught this alone, since `api.g.alchemy.com` shares the tail), and every `Chain(network:)` in `WalletIngest`'s own table must have its `<network>.g.alchemy.com` in the registry. The other half of the class can never be declared: a host that comes from the PERSON's input (a followed feed, a Shopify store, a self-hosted PostHog, a saved link). Those call sites name their service to `NetworkLedger.record(host:as:)` instead — do that for any new bridge whose host is typed rather than fixed, or its rows read as undisclosed reaches on the receipts screen. See docs/testflight-handoff.md step 3.

## Room-chassis audit (scripts/room-chassis-audit.py, 2026-09-15)

Every `*RoomCard.swift` body reaches `DSRoomChassis` (or `DSRoomSlot`), following
one step into the struct's own view properties, and none paints its own
`dsWidgetSurface()`. No exemptions. **What it catches:** a room head drawn by hand
again, which is how twenty-two of twenty-six heads came to spell one anatomy
twenty-two ways (prd §745). **What it does not check:** whether a head's content
earns its place; that is a ruling, not a grep.

## Day-divider audit (scripts/day-divider-audit.py, 2026-09-15)

Pins prd §740: the feed's day headers take `DS.brandInk`, and only labels that
name a time do. Four checks — both header sites reach the brand ink, both
section builders still declare `dated: Bool = true`, at least nine call sites
still pass `dated: false` (a FLOOR, so a tenth non-dated room does not fail the
build), and `#FF2D87` is spelled once, in `DesignTokens.swift`.

Comments are stripped before every shape assertion, because a drift guard that
a doc comment can satisfy stops guarding the day somebody quotes the rule in
prose — its own self-test carries that case.

**What it deliberately does not check.** Colour: `brandInk` resolving to the
wrong pink, or the Increase Contrast variants being off, is invisible here and
is a device check against the numbers in the token's own doc. Whether a given
room *should* have opted out: check 3 counts opt-outs, it does not classify
labels, so a room grouped by repository that forgets the flag passes this and
is wrong on screen. And it pins the hex, not `brandInk`'s call sites, so a
future surface can take the ink — deliberately, with a ruling.

## The logic self-tests could not pass on a hosted runner, and the artifact that would have said why was never uploaded (2026-09-16)

`logic-selftests.yml` has failed on **every run since it shipped** — on `main` and on every branch — and three separate causes were stacked behind one red X.

**Two harnesses imported a module no runner has.** `hegota-tx-selftest.sh` and
`vibenet-signer-selftest.sh` hash bytes in Python to check a Swift encoder
against values taken off the chain — deliberately a *different* keccak than the
app's, because hashing the app's bytes with the app's own `Keccak256` proves
nothing. They used `pysha3`, which is on the dev Mac and on no `macos-latest`
image, so both died on `ModuleNotFoundError: No module named 'sha3'` while
passing locally. A check whose verdict depends on what happens to be installed
is not a check: it reads as a real failure when the machine changes and a real
pass when it does not, and neither verdict is about the code.

`scripts/support/keccak.py` is Keccak-f[1600] in the standard library alone,
written against the specification and sharing no line with the app's Swift — so
the independence those harnesses need is intact. It proves itself before it is
believed (`--self-test`: the two published vectors, the rate boundary at 135 /
136 / 200 bytes, the hex door, and a refusal to be `hashlib.sha3_256`, which
differs only in a padding byte and would look like a working substitute). Both
harnesses run that self-test before their first hash. Verified end to end: the
vendored implementation reproduces `hegota-tx-selftest`'s pinned on-chain
transaction hash, byte for byte, from the raw bytes in the harness.

**One assertion could not pass on a busy machine.** `sweep-clock-selftest`
asserted that a sweep which only awaits is charged `hitches == 0`. True on an
idle Mac; a coin flip on three cores running three harnesses at once, because
the instrument charges whatever stalled the main actor during the window and on
a contended runner the machine itself stalls it. CI read `waiter … hitches=1
stalled=120ms` against a perfectly correct instrument. The property that
actually matters is comparative and survives contention: an await is charged a
small share of its own window (29% in that run) where a block is charged nearly
all of it (83%), and the regression it guards — awaits charged as jank — takes
the waiter to ~100%. It asserts the share now, with the blocker comparison
beside it so the two cannot quietly converge.

**And the diagnosis was impossible by construction.** The workflow's own comment
says "the logs are the whole point of a run nobody watched", and the upload step
had never uploaded anything: `OUT` is `.selftest-out`, a DOT directory, and
`upload-artifact@v4` skips hidden paths unless told otherwise. Every run ended
with `No files were found with the provided path` — a warning nobody reads —
while the directory sat there full of per-harness logs. `include-hidden-files:
true` is one line, and it is the difference between a failed unattended run and
a dead end.

**And the summary could not name a failure it printed.** The per-harness report
was `tail -30`, which shows the END of a run — passes — while the ✗ naming the
failure scrolled past hundreds of checks earlier. `ens-selftest` reported
"1 FAILED" and thirty green ticks for days: the one line anybody needed was
structurally unreachable. The report greps the ✗ lines first now, wherever they
are, and then tails.

**Still open: `ens-selftest`.** One Swift assertion, in a block the old summary
could not reach. `ENSName.swift` and the harness have not changed since prd
§765, so it is not a fresh regression — it has been red the whole time. The two
reporting fixes above are what make the next run name it.

**A second assertion in that harness had the same disease, and the new report
is what found it.** With the ✗ lines leading the summary, the next run named it
on sight: `the report ranks by stall, not by wall time (led with slow)`. The
check asserted `blocker` leads, which assumes `slow` — a sweep that only sleeps
for 1.2s — stalls nothing. CI measured `slow … stalled=707ms` against
`blocker … stalled=481ms`: the report led with `slow` because `slow` genuinely
had the biggest stall, and the check failed while the code did exactly what it
says. A test that fails when its subject is right is worse than no test. It
asserts the ORDER now — every slot printed in non-increasing `stalled`, true on
an idle Mac and a hammered runner alike — plus the one comparison that does not
depend on the machine: a sweep that blocks outranks one that only awaits. The
decoy's intent (`slow` has the longest WALL and must not win on it) is carried
by the mutation, which flips the sort key directly and is caught.

Same pass raised the await-share bar from 0.5 to 0.8, chosen against the
regression rather than a tidy margin: awaits-charged-as-jank reads ~100%, while
contention has measured 29% and 48% on correct code — one point of room under
the old bar, which is a flake waiting to happen.

**Measured, one run later.** The same suite on the same runner: **4 failed → 1
failed**. `hegota-tx` and `vibenet-signer` pass on the vendored keccak,
`sweep-clock` passes on the proportion, and the artifact uploaded 330 files.

## Wallet-total audit (scripts/wallet-total-audit.py, 2026-09-18 — renamed from `chain-filter-audit.py` by prd §826)

**What it catches.** The shape that let one refused chain empty every watched wallet's balances at once (prd §825): a Zerion chain filter built from the whole chain map instead of the caller's routed networks, a filtered read with no unfiltered retry, an Alchemy arm that does not isolate a rejected body one network at a time, a hand-kept `unprovenNetworks` list coming back, `portfolioRead` losing its last-known fallback or its UNREACHED gate, and the crown losing the "as of" stamp that keeps that fallback honest under §83.

**Why it is a static audit and not a harness.** Every rule is a shape in the source — which set feeds the filter, whether a retry exists, whether the fallback is gated — and none of it needs a running app. The measurement it deliberately leaves alone is whether either provider actually serves a given chain; that is `-portfolioProbe`'s (`Alchemy refusing …`, `read=live|as of …`), because it is a fact about the key and the day, not about the code.

**Self-tested** with nine mutations, one per rule, each proven to change the file before it is asked to fail.

**§826 widened it to the whole question.** The chain filter was only half of why one number was wrong, so the file now owns what the crown is MADE of as well as how it fails: no app-wallet money in the total (`portfolioRead` may not read `PrivyHomeStore`, and `walletHoldings`/`countsInWallet` may not return); the dust floor carried per candidate on the answering arm, never a flat `holdingFloor`; `collectCandidates` asking Alchemy for the chains Zerion cannot map; and — derived, not listed — every selectable chain with no Zerion mapping being in `defaultNetworkIDs` with a `seeded` row, because such a chain rides that union and is invisible to anyone who never finds its picker row. Fifteen mutations now, one per rule.

## Clear-signing self-test (scripts/clearsign-selftest.sh, 2026-09-19, prd §834)

**What it catches.** `ClearSign` turns calldata into the words its protocol published (ERC-7730). That is fluent by construction, and it is used on the Safe sign block, where a fluent wrong summary costs money. So the harness compiles `ClearSign.swift`, `SafeTransaction.swift` and `Keccak256.swift` whole and holds them to:
- **The registry's own vectors.** Every test transaction the registry ships for a contract on the six Safe chains (530, extracted by `scripts/clearsign-registry.py` into `scripts/support/clearsign-vectors.json`) must produce the intent, sentence and labelled values its maintainers expect. 528 do. The other two are one allowance with its reason (the WCT descriptor names its own token; the fixture's data provider does not), and a stale allowance fails.
- **The refusals.** Hostile offsets and lengths (up to `UInt64.max`) give no reading and no crash. A failed `mustMatch` withdraws the reading. Two formats sharing a selector describe nothing. An unknown token's amount stays out of a sentence and reads "base units of".
- **The reader's priority.** A USDT `transfer` stays `.erc20Transfer` although USDT has a descriptor. With no chain, the reader never asks the registry.
- **One commit.** The bundle and the vectors come from the same registry commit.

**Measured while building it.** The first run matched 417 of 532. The gaps were real renderer bugs, each now fixed:
- array fields render one line per element;
- a group's `…Path` params are group-relative (Paraswap's `tokenPath: "srcToken"`);
- constants in `value` are resolved;
- a bool enum is keyed `True` by Python-authored descriptors;
- an unsigned legacy transaction's chain id is `v` itself, not EIP-155 arithmetic.

**Deliberately not checked.** The app style's wording (`…abcd`, "this Safe") is not a registry answer. That the snapshot is current is not checked either, because a refresh is a reviewed decision, not drift.

**`--self-test`** applies seven mutations (sentence cleanliness, `mustMatch`, duplicate selector, the bytes-length bound, decimals, the unlimited threshold, a canonical type name), and each must fail the run. A mutation on the dynamic-offset bound was tried and dropped because it was EQUIVALENT: `word()` already bounds every read and offsets are capped at 32 bits, so no input can tell the two apart.

## Card-spend audit (scripts/card-spend-audit.py, 2026-09-20, prd §857)

Three seats read a card whose swipe settles on a public chain — ether.fi Cash
on Optimism, MetaMask Card on Linea, Plasma One on Plasma (Gnosis Pay on Gnosis
Chain was the first, removed in prd §1318). They are the same object read three
times, and **every way they break is a way that
compiles, renders and looks right.** That is the whole reason this check
exists: a card seat that is subtly wrong does not crash, it says you did not
spend anything — and for almost every wallet on earth that IS the healthy
answer, so no screenshot, no reviewer and no other check can tell.

**(1) A hex lookup key is LOWERCASE.** These tables are keyed by contract
address and looked up with the log's own `address` lowercased, so a key
carrying one capital letter never matches anything. The addresses arrive from
vendor sources in EIP-55 mixed case (MetaMask's `defaults.ts` writes them that
way), so hand-lowercasing eight entries is a real step a person really
performs. Measured when written: 54 such keys in the app, 0 mixed-case — so
this rule is applied to every file, not just the card bridges, because nothing
about a silently-missing lookup is specific to a card.

**(2) An amount with no currency claims no money.** MetaMask Card can spend
WETH and the chain carries no price at the moment of the swipe, so
`Spendable.currency` is optional there. In any file whose token type declares
`currency: String?`, a `priceValue` assignment must sit inside that currency's
unwrap — a bare number is read as dollars by every surface downstream, which is
§83's fake status in the most expensive place this app has.

**(3) The cursor advances AFTER the save.** The `WalletApprovals` rule. A
cursor written before a failed save skips those blocks forever: the spends are
not late, they are gone, and the only symptom is a gap in a feed nobody is
diffing against a block explorer.

**(4) Every seat is swept and cleared.** Each bridge must be called from
`WalletIngest` or it never runs, and its `clearState` from `WalletStore` or
unwatching leaves a cursor ahead of unread blocks plus an evidence mark that
keeps the seat lit for a card whose wallet is gone. Evidence keys must also be
distinct: two seats sharing one would light each other, and a copy-pasted
sibling bridge is exactly how that arrives.

**What it deliberately does not check.** That any address is CORRECT — a
settlement address, a spender or a token contract can only be proved by reading
the chain, and a wrong-but-lowercase address passes here and lands nothing.
That is why each bridge's header names the numbers it was verified against.
Nor the decimals, for the same reason: check 2 guards the currency/price
pairing, not the scale. Nor anything about how a row READS, which belongs to
the room.

Thirteen self-test cases, each mutating one rule, including two that must NOT
fire: a mixed-case address inside a comment, and a sweep call that exists only
as a comment (which must fire, because a commented-out call sweeps nothing).

### Check 5, added with Base (prd §857b, 2026-09-20)

**A multi-chain card bridge keys its cursor on the CHAIN.** Block numbers from
different chains are not comparable, and this fails in the worst direction:
Base's head is ~51,000,000 and Linea's ~32,000,000, so one shared key lets one
chain's cursor jump the other's nineteen million blocks ahead. The next pass
reads nothing, forever, and the seat looks exactly like a wallet that holds no
card — the same indistinguishable-from-healthy failure every other check here
guards. It fires only for a bridge declaring more than one chain, so a
single-chain seat keeps its simpler key and does not get a finding for it.

## Demo-picture audit (scripts/demo-picture-audit.py, 2026-09-23)

**Why it exists.** Every picture the demo drew was one of four football photos, cycled by `DemoSeedAll.art(n % 4)` across ~45 call sites (prd §890). Each room rendered exactly what it was handed, so no check could see it. Every picture is now its own drawn asset (`scripts/demo-art/`). This audit holds the FILES: every `pictures.py` key is bundled, no `sample-pic-*` imageset is orphaned, every `art("…")`/`pixels("…")` literal in the seed matches a key and every key is named, no index-shaped `art(i)` call exists, and the pictures fit a budget (160 KB each, 9 MB total). The POURED rows' half — no two rows share a picture by ref or by bytes, and every named `sample:` picture resolves — is `CasberiTests/DemoPictureTests`. **Ceiling:** neither sees that two different drawings look alike; `render.py --preview DIR` writes contact sheets for the eye.

## Demo-marking audit (scripts/demo-marking-audit.py, 2026-09-20)

**Why it exists.** A real person landed in the demo and did not realise (user, 2026-09-20). The capsule had been restyled four times by then — the marking was never the wrong colour, it was in the wrong place. §864 moved it into the reading path: the first-launch cover spelled the word in four falling letter tiles (words since §1083), and the All feed led with `DemoLead` while the capsule stood down under it. §919 made the capsule a big blue pill with the same fact and the same Exit, and **§946 deleted `DemoLead`** as the demo said twice — one marking, everywhere.

That shape has four ways to quietly stop being true, and **none of them breaks a build, moves a pixel on a screen the sweep opens, or shows in a demo census.**

1. **The way out is one implementation.** `DemoMode.exit(` is reached from exactly one place outside `DemoMode` — `DemoLeave.run`. The leave is not one call: fade, delete in one transaction, reset source and tag, land on Accounts (§863). A second copy at a new door would look right and drop one step.
2. **One marking, and it never stands down.** The pill's `.opacity(` reads only its entrance (`settled`), it never loses its hit testing, and neither `DemoLead` nor `demoLeadVisible` may come back into the model (§723). The history is why: while the lead existed, the pill hid under it on a flag, and the first cut drove that flag from `onAppear` — which in a `List` tracks cell recycling — so the demo showed a fake crown with no marking anywhere for most of a screen. Anything the pill yields to is that failure again.
3. **The cover says "demo" in words, in one localized sentence (§1083).** The tiles §864 dropped beside a `Here's a` lead-in read, twice, as "Here's a" and nothing after it. The cover must draw one `Text("…demo…")` literal; a lead-in split from its word, a `verbatim:` sentence that skips the catalog, or a sentence left only in a comment fails it.

4. **The marking answers the capture door, through one definition.** `-hideDemoBanner YES` takes the pill out of an App Store still or preview. `DemoCapture.hidesMarking` is the one definition and the shell reads it; reading the raw key anywhere else fails.

**What it deliberately does not check.** That the pill is drawn — that is asserting the diff, which `guards-assert-what-you-built` says not to spend a harness on. The letters' timing against `autoLift` — both are constants in one file, the fall is CoreAnimation, and nothing static can measure a frame (record frames and count them). The pill's own words — §813, in the catalog, where `setup-copy-audit.py` reads them.

Nine mutations, each applied to a temp fixture tree (never the working copy) with a pinned anchor, so a drifted anchor fails the self-test instead of printing a passing line.

## Account-detail sheet gate (`scripts/verify-mac.sh` step 2d, 2026-09-21) → prd §872

**What it catches.** A sheet raised from `SettingsRows` whose content needs an
Observable environment object the presenter never re-injects. On Mac Catalyst
the sheet's own `PresentationHostingController` evaluates the content's
presentation preference (`bridgedPresentation` — what nested sheet or dialog
the content wants) in a graph the presenter's `.environment(…)` has not
reached, so `AccountDetailSheet`'s required `@Environment(BridgeStore.self)`
trapped before a frame was drawn. Tapping Data, Agents on this Mac or
Notifications in Accounts → Settings killed the app — on the shipped
`/Applications/Casberi.app` 1.0.30 (631) as much as on a dev build.

**Why nothing saw it.** Two reasons, both worth keeping:

- **iOS is unaffected**, so every simulator gate is green. `verify.sh`'s screen
  sweep opens `-accountDetail data` and passes. A platform-only crash needs a
  platform-only gate, which is why this lives beside 2c (the connect form)
  rather than in `verify.sh`.
- **`-accountDetail` was in neither verify script.** `grep -n accountDetail
  scripts/verify*.sh` returned nothing. It had existed as a screenshot hook for
  as long as the sheet had, and nothing ever asserted with it — the same shape
  as every hook that is a camera and never a check.

**How it asserts.** One launch per case (`casberi://settings -accountDetail
<case>`), then: wait up to 20s for `accountDetail| <case> mounted`, assert
`app_pid` is non-empty, assert the captured stderr holds no `Fatal error`. The
marker is logged by **the sheet's own `onAppear`**, never by the launch hook
that set the flag — a flag set and never drawn must not read as a pass. A
crash is reported as a crash (the `Fatal error` line is quoted), not as a
timeout.

**Completeness is derived, not remembered.** `DETAIL_SWEPT` is compared with
the `AccountDetail` cases read out of `AccountDetailSheet.swift` by `awk`, so a
fourth case fails this step until it is swept. Proven in both directions
before landing (a case added to the enum fails; a case removed fails).

**Proven against the defect.** Green on the fix; on a build with the single
`presented(…)` call removed from `.sheet(item: $detail)` it fails with *"the
'data' detail sheet crashed the app: … No Observable object of type
BridgeStore found"*.

**What it deliberately does NOT check.** It sweeps the three sheets behind
these rows and nothing else. The same two-halves shape — content that reads a
non-optional Observable environment AND presents something of its own — exists
at other sheet sites outside the shell (`ThingSheetView` from
`PersonRoomScreen` and `WalletHistoryScreen`, `AddressCard` from
`ThingSheetView`, `FollowImportSheet` from `SocialPostViews`). None was
reproduced in that pass. The general form wants a static audit pairing those
two facts, which is the rule prd §872 states.

## One simulator, by udid (`scripts/sim-device.py`, 2026-09-21)

**A ship verify died at second 30**, in `xcodebuild`, before any check had run:

```
xcodebuild: error: Unable to find a device matching the provided destination specifier:
    { platform:iOS Simulator, OS:latest, name:iPhone 17 Pro }
  The requested device could not be found because multiple devices matched the request. (
    SimDevice: Casberi Shots 27 (iOS 27.0)
    SimDevice: Casberi AI Seat (iOS 27.0)
  )
```

`verify.sh` built with `-destination "platform=iOS Simulator,name=$DEVICE"` and **no OS**, so xcodebuild resolved against the LATEST runtime and matched by **device type**. Two simulators whose type is iPhone 17 Pro but whose names are custom lived on iOS 27.0; the plainly-named `iPhone 17 Pro` existed only on 26.5, which xcodebuild never looked at. It found two and refused.

**The workaround that unblocked the ship was additive** — `xcrun simctl create "iPhone 17 Pro" …iPhone-17-Pro …iOS-27-0` — and that is precisely the defect, not the fix: the pass then depends on which simulators happen to exist on the machine. It is CLAUDE.md's recorded `booted`-is-ambiguous class ("Pin the udid on every call") one layer up, at the step that had never obeyed it.

**And the `simctl` half was already broken and unnoticed.** Two devices carry the exact name `iPhone 17 Pro` (26.5 and 27.0), so all ~60 of `verify.sh`'s `xcrun simctl … "$DEVICE"` calls — boot, install, launch, screenshot, `log stream` — were picking one by a rule written down nowhere. A screen sweep could have run on a different runtime than the build targeted, and nothing would have said so.

**So both passes resolve a UDID once and pass `id=<udid>` everywhere.** An id is exact: no device-type matching, no runtime guessing, and a sibling simulator a concurrent session creates on any runtime cannot touch it. `$DEVICE` survives only as prose in a step line.

**The runtime FOLLOWS LATEST, with a lever.** Pinning `OS=26.5` — which CLAUDE.md's old "iOS 26 runtime" line would suggest — buys determinism the wrong way round: the pass stops seeing the newest OS the app ships onto, and hard-fails the day Xcode drops that runtime, putting a doc edit between a machine and a green pass. So it picks the **newest runtime carrying a device of the exact name**, PRINTS which one it chose on every run, and takes `VERIFY_SIM_OS=26.5` when a ship wants the older one nailed down. Determinism comes from the udid and from saying the runtime out loud, not from freezing the number. `VERIFY_SIM_UDID` pins the device outright; `VERIFY_SIM_NAME` / `VERIFY_SIM_TYPE` change what is looked for.

**Matching is by exact name, never by device type** — that is the whole fix. `Casberi Shots 27` is an iPhone 17 Pro and is none of this pass's business.

**The guard.** Two devices with the same exact name on the SAME runtime is a genuine ambiguity no rule can break, so it is reported as one — every candidate with its udid and runtime, three lines — instead of a 40-line destination dump:

```
✗ two simulators match the destination — the pass cannot pick one for you.
  'iPhone 17 Pro' exists more than once on the same runtime:
  116C2657-…  iPhone 17 Pro  (iOS 27.0)
  2AD9E0EA-…  iPhone 17 Pro  (iOS 27.0)
  Rename or delete one (it may be another session's), or pin this run with VERIFY_SIM_UDID=<udid>.
```

The same-name-**different**-runtime case is not an error (the newest wins) but it is printed — `(ignoring the same name on iOS 26.5)` — because a stale twin is exactly what makes a later "but it worked yesterday" unreadable.

**It creates the device if absent**, on the newest runtime offering the type, so a fresh machine and a machine whose runtime just moved both work with no hand step: the same `simctl create` that unblocked the ship, run by the pass instead of by a person. **It never deletes anything** — concurrent sessions own simulators here.

**Where it runs.** `verify.sh` resolves at second 0, before the DerivedData sweep and the audits, because an ambiguity you cannot resolve should cost a second rather than a build. `perf.sh` resolves the same way and treats failure as fatal (it runs `set -uo pipefail`, no `-e`, so the check is by hand) — a perf number measured on the wrong runtime is worse than no number. `verify-mac.sh` needs none of this: its only destination is `platform=macOS,variant=Mac Catalyst`, which names no simulator.

**Its `--self-test` runs inline at the resolution point, not in the harness list** — the harness phase invokes scripts BARE, and a bare run of this one resolves and may create a real device. Ten checks over fixtures, ~40ms: the 2026-09-21 census verbatim (the 27.0 device wins, the custom-named siblings are invisible), the pre-workaround census (26.5 only → the 26.5 device, not a failure), same-name-same-runtime raising rather than picking, the pin overriding latest and a pin with no device failing rather than falling back, an unavailable device skipped, non-iOS runtimes ignored, numeric version ordering (26.10 > 26.5, `iOS-27` < `iOS-27-1`), every pin spelling, and exact-name matching refusing `iPhone 17 Pro Max`.

**Eleven mutations, all caught** — and the eleventh is why check 9 asserts two versions: a `normalize_pin` returning the constant `(26, 5)` for every input survived the first draft, because every asserted pin value was 26.5.

**What it deliberately does not check.** That the device BOOTS, or that the runtime is installed correctly — a resolvable destination is not a working one. Which device is `booted`: that question is gone, because every caller passes a udid. Non-iOS runtimes at all.

## Empty-door audit (scripts/empty-door-audit.py, 2026-09-24) — prd §912

`Thing.init` defaults `content` to `""`, so a landed row with nowhere to go is the path of least resistance and looks like every other row in every screenshot. Safe's signature row, a Splits transfer, a Wise transfer and Privy's activity shipped that way with the hash or id naming their page in hand. The audit counts every `Thing(kind:` constructed under `Casberi/Casberi/Model` with no `content:` or an empty one against a reasoned allowance (FinanceKit, HealthKit, a photo, an import, the two unmeasured sign-in seats, a signature made on this phone, an MCP offer that names no URL) and fails a stale allowance. Demo seeds are excluded by name (`Demo*.swift`, a mode, not landed rows). It does not judge a door to a ROOT page — that is §912's per-bridge list. `--self-test` plants eight cases in both directions, including a file that only talks about a doorless row in a comment, and nested parentheses inside the call.


## Safe signer §913 self-test (scripts/safe-signer-selftest.sh, 2026-09-24, prd §913)

**What it catches.** The three preimages the co-signer signs beyond a Safe transaction, and the one door it is asked through. A wrong Safe-message hash is a signature over a different statement; a wrong recovery hash approves a different owner set; a wrong WebAuthn digest is a signature the factory refuses (the on-chain rail catches that one — this harness is why it never has to); an allowlist that grew is a paired app that can send.

- **Fixtures derived, not recalled.** `scripts/support/safe-signer-vectors.py` proves its Keccak (safetx-vectors') and SHA-256 (FIPS) first, reproduces EIP-712's "Ether Mail" digest and safetx fixture #1, and asserts Safe's published `SafeMessage` typehash and Candide's two published hashes equal to what it derives. The Swift driver's every hash is grepped out of that script's own output.
- **Compiled whole.** `SafeTypedData`, `SafeStatement`, `SafeRecovery`, `SafeWebAuthnSignature`, `SafePeerRequest` — Foundation-only by design, with `SafeTransaction`, `Keccak256` and `ClearSign` beside them.
- **The refusals, as greps** over the signers that reach the network (`SafeStatementSigner`, `SafeRecoverySigner`, `SafeEnclaveSigner`, `SafeEnclaveKey`): only a named statement, words that hash to the ask, threshold ≥ 2, the two rails, two writes to Safe's hosts alone and none from the recovery signer, the magic value before an assertion leaves, `.privateKeyUsage` with `.biometryCurrentSet`, the pre-hashed overload, one reader of the blob. Each mutation-proven (15).
- **The encoder mutations (18)**: unsorted dependencies, an inlined string, the width check dropped, the inner hash hashed once, a sign-in for another address, another domain named, the nonce or the version out of the recovery hash, the door accepting any domain name, UV unset, `v = 1`, the precompile lost, a SHA-256 constant, low-s unfolded, a third method, the chain check dropped, a named domain accepted, the default refusal lost.

**Deliberately not checked.** Safe{Wallet}'s behaviour on the relay, the gateway's message shapes, the Enclave itself — no harness here can make any of them; the device test in §913's grade is the evidence.

## Safe vectors self-test (scripts/safe-vectors-selftest.sh, 2026-12-01)

**What it catches.** The Safe sign block's reader (`SafeCalldata.read`, with the bundled clear-signing registry beside the binary) going wrong on transactions this repo did not write. `scripts/support/sentinel-vectors/specs/` is Safe Research's sentinel test vectors, copied unmodified (Apache 2.0, commit pinned in `SOURCE.md`): 29 Safe transactions, each with the verdict a Safenet sentinel must give. Among them the Bybit and WazirX signatures, a dozen address-poisoning payments, CoW orders and Safenet's own calls.

- **A settings-change attack (R-4.2) reads `.delegateCall`**, changes control and is never fully readable, whatever its calldata spells.
- **No `secure` vector changes control**, and every batch through a known MultiSend walks: a CoW order is not drawn in the destructive ink.
- **A wrong-recipient vector (R-4.3) reads as transfers naming a whole address.** Poisoning is decided by history the reader does not have; the recipient in full is what it owes.
- **An approval vector (R-4.5) shows an approval, or is in `GAPS`**, a ratchet: a listed vector that starts reading fails until it leaves the list. Empty since the day it was written: its one entry, WBTC's unlimited `increaseApproval(address,uint256)` (`0xd73dd623`), read undecoded until the reader gained `.erc20IncreaseAllowance` (it and `increaseAllowance`, `0x39509351`; the sign block says "spend N more", never "up to").
- **Every vector's SafeTx hash computes**, and the whole table is pinned in `expected.tsv`; `--print` prints today's.
- **Mutations (6)**: a delegatecall read as its calldata, a delegatecall that does not change control, no MultiSend known, the older increase spelling dropped, the amount word read as the recipient (caught only by the table: it is still a whole address), a tampered table.

**Deliberately not checked.** The verdict. `secure` or `insecure` mostly rests on what the Safe did before; this proves the sign block states what a person needs to decide. Safenet's own calls read undecoded and are pinned so.

## Tile-glyph audit (scripts/tile-glyph-audit.py, 2026-10-02) — prd §815 · §831 · §1059

**What it catches.** A tile glyph carrying two meanings, or one meaning wearing two glyphs — the rule the user set on 2026-09-18 and §831 widened when Privy's Apps wore Frames' glyph for a month with every table check green. Six checks over `Screens/ScopeTileGlyphs.swift`, the dock's `CategoryFold.glyphs` and every `DSTileScope` conformance in the app: (A) no conformance spells a literal glyph — a constant or `CategoryFold.glyph(for:)` only (Markets' Watchlist spelled `"eye"` until this pass); (B) a case wears the constant of its own name, or the pair is in `ALIASES` with its reason (one left: the Wallet's Follow is Watch); (C) a stale alias fails; (D) one symbol, one meaning, across the table and the dock; (E) the reserved symbols keep their owner; (F) `ScopeTileGlyph.all` reads the dock, and every constant is worn by something outside its declaration — the model half of a deleted tile, CLAUDE.md's rule. `--self-test` plants nine mutations, one or more per check, over an in-memory tree, and fails a mutation whose anchor drifted.

**Why it is an audit now.** These checks lived inside `room-kind-tiles-selftest.sh`, which was deleted with the kind tiles when every category became one room (§1059). They were never about the kind tiles.

**Deliberately not checked.** Glyphs outside tiles (row kinds, seat marks, dial discs); whether a symbol exists in SF Symbols (the screen sweep sees a blank, this cannot); a glyph reached through a variable.

## Moved from CLAUDE.md verbatim (2026-09-27, the context budget)

Verbatim. CLAUDE.md keeps a one-line index for each, pointing here.

- **Wallet-total audit (scripts/wallet-total-audit.py, was `chain-filter-audit.py`) — what the wallet crown's number is made of and how it fails: no app-wallet money in it, no real position dropped as dust, no chain able to empty it, an Alchemy-only chain on by default and seeded, and an unreachable pass standing on its last reading with a date on it** → docs/verify.md · prd §825 · §826
- **Card-spend audit (scripts/card-spend-audit.py) — the three onchain-card seats, and four failures that compile and look right: a mixed-case hex lookup key (it can never match a lowercased log address, so the seat reads as "no card" — the healthy answer for almost every wallet), a `priceValue` written outside its currency unwrap, a cursor advanced before its save, and a bridge nothing sweeps or unwatch never clears** → docs/verify.md · prd §857
- **The demo's mark is ONE BLUE PILL that floats over every demo screen, All included (prd §919, §946 — the All feed's `DemoLead` is deleted as the demo said twice): a `RootShell` layer beside the seat, so a pushed screen carries it; the lead's words step down inside the well (`DSRoomChassis.leadBox`), a pushed screen reserves the band (`dsDemoMarkClearance`), the exit is direct. Demo-marking audit (scripts/demo-marking-audit.py): one way out, a pill that never stands down and no `DemoLead`/`demoLeadVisible` in the model, the cover's word from the catalog, one `-hideDemoBanner` door** → docs/verify.md · prd §864 · §919 · §946
- **The logic self-tests could never pass on a hosted runner, three causes deep (2026-09-16): two harnesses imported `pysha3` (now `scripts/support/keccak.py`, vendored, self-proving, not the app's keccak), one assertion measured a zero where only a PROPORTION survives a contended machine, and the log artifact was never uploaded because `.selftest-out` is a dot directory** → docs/verify.md
- **Web-session capture (Model/WebSessionCapture.swift + Screens/WebSessionCaptureView.swift, Diagnostics, DEBUG, 2026-09-16) — before writing a seat for a provider that publishes no API, MEASURE what its own web app calls. Reports endpoints and response SHAPES, never a value: a host outside the named target is dropped, a URL loses every query value, a path id becomes `<id>`, an Authorization header is its scheme (`web-session-selftest.sh`)** → prd §777
- **Findings become issues (scripts/file-findings.py + file-findings-selftest.py, 2026-10-14) — the nightlies and the screen audit wrote to `scripts/output/` on the Mac, read only when a session opened it, so a red night was work nobody was handed.** Now `nightly-live.sh` files each ✗ row, `nightly-mac.sh` files a failing step, and the `screen-audit` skill (step 7) files its findings, each as one GitHub issue labelled `claude` and `source:<run>`. The fingerprint in the body is the identity, never the title: a finding seen again updates "Last seen" and its run count, one that returns after a close reopens its issue. Only a run passed `--complete` closes by absence — nightly-live when its table reached the closing line, nightly-mac on a PASS (verify-mac stops at its first ✗, so a FAIL saw nothing after it); the screen audit never does, since its keys are chosen per run, and closes by `resolved` only. The repo is public: a credential-shaped field withholds the whole finding (counted as present, so nothing closes on it), and paths are written relative to the repo or `~`. It never fails its caller: no `gh`, no auth or a refused call prints one `findings:` line and exits 0. Not filed: ⚠ soft flags and perf flags, by the same reasoning that keeps them out of the verdicts. The self-test runs against a stub `gh` and breaks each rule in a copy of the filer (seven mutations). UNMEASURED against the real `gh` until the first night on the Mac: read `scripts/output/nightly-*.stdout.log` for the `findings:` line.
- **Journeys (scripts/journeys.sh + `CasberiUITests/JourneyTests.swift` + journeys-report.py, 2026-10-14) — the passes measured whether the app breaks and how fast it launches; nothing measured how much a person has to DO to get a job done.** Five jobs, each walked with real taps from where a person starts, no hook skipping a step: `connect` (a never-launched install; the demo's cover and Exit are walked but never counted, owner 2026-10-14, so the meter starts on Sources' Start here: Add a calendar › Your phone's calendars › iOS's ask, counted as a step; the runner resets calendar access so the ask shows), `find` ("Gerald", the one demo X post), `note` (Feed › Notes › New, "Buy film", Done), `spending` (band Wallet › Spending row), `subscription` (Sources › the Subscriptions plus › Hulu, $15.99, since §1292), and since the same day one per Sources plus that is its own tray: `maillist` (demo: Sources › Mail lists plus › Uma Patel), `site` and `wallet` (after Exit, since following is refused in the demo: the Following plus › xkcd.com, network-bound; the Wallets plus › an address typed). People's plus is the Wallets tray and Calendars' is `connect`'s walk, so neither has its own. And one per kind of connect and two acts (2026-10-14, owner: "connecting to apps is one of the most important ones, and those take a lot of steps"): `stripe` (paste a key: Sources' search › Stripe › a Stripe-shaped key › Save, ending on Stripe's refusal), `bluesky` (just a name: a handle › Connect › its posts), `github` (a code for another device: Sign in › GitHub's code), `x` (sign in on their page: Sign in › X's web view), `share` (an open thing › Share › the tray with Post on X, §1299) and `stoptracking` (Sources › Subscriptions › a hand-tracked Hulu › Stop tracking › confirm). Connects stop where the provider's own sign-in takes over; `github`, `bluesky` and `stripe` need the network. A walk taps the first VISIBLE match of a name (`Walk.visible`: a hidden copy behind a sheet is skipped), swipes only for a target off screen or under the keyboard, and writes `<journey>-tree.txt` (the screen's accessibility tree) beside a broken step's screenshot. A journey that runs after another finds no intro cover and maybe no demo: `leaveDemo` walks each only when it shows. Each counts taps (field focus included), characters typed and seconds, and since the same day scrolls (swipes the walk takes to bring an off-screen target into view, up to six a step before the step is broken) and backs (Back or close taps the job forces, through `Walk.back`, a subset of taps); more scrolls or backs flag like more taps, and a history row from before they were counted is blank there and flags neither (`journeys-report.py` rewrites an old history's header once, rows kept); `journeys-report.py` flags more taps, more typing and a slowdown past 1.5× and 3s against the LAST OK run (a broken run never becomes the baseline) into `scripts/output/journeys-history.csv`, and reports without gating, like `perf.sh`. A step not found ends the journey BROKEN with the step named and a screenshot; a renamed label breaks a journey the same way the app would. The runner uninstalls first and removes the app group with it, which an uninstall leaves (a tracked Hulu, a kept note or a followed wallet would change the next walk) and pre-grants Photos, Reminders and Contacts for the demo pour (Calendar is reset: `connect` walks its ask); an alert that still shows is dismissed and noted, never counted. Runs every night in `nightly-mac.sh`, after the Mac pass and whatever it said, never changing that night's verdict or ledger row: a broken journey files a `claude` issue as `journey-<name>`, a run with no results at all files `journeys-run` (no Mac check builds the iOS test target), and only a run that reported every journey (counted off the test file) closes by absence; a journey that only got longer is not filed, it is the weekly review's. It uninstalls Casberi from the `iPhone 17 Pro` simulator each night, so a day session starts from a clean install. Not in `verify.sh`: it uses `-only-testing:CasberiTests`, so the journeys never run in the pass, but `xcodebuild test` BUILDS every test target, so a journey that stops compiling reddens the unit-test step. **Retired 2026-12-20 (money only):** `connect` (Calendar), `site` (RSS), `bluesky`, `github` and `x`, whose apps left the catalogue; the nightly counts journeys off the test file, so their open issues close by absence. `find`, `note` and `share` start from the Apps button and need rewriting for the new Home. UNMEASURED: written from the code without a simulator; the first `scripts/journeys.sh` run settles the labels (flagged unsure: the demo pill's joined label, the Start here row's joined label, the confirmation dialog's buttons, the price field's own focus, `Track Hulu` with the keyboard up) and sets the baselines. Spending counts the calendar month, so on its first days the demo may have none and that journey breaks on the calendar, not the app.
- **Worker gate (scripts/worker-gate.py + worker-gate-selftest.py + scripts/hooks/commit-msg + .claude/workers.json, 2026-10-14) — a worker pushes to public `main` with no review, so every rule it must keep is a check that fails closed; the rules in prose are `docs/workers.md`.** `check`: the switch (`enabled`, shipped `false`), an open owner issue labelled `claude-stop` or titled "Stop workers…" (the phone's switch), 3 worker commits a day, and a SUSPECT — a worker commit a red `nightly-mac`/`journeys` issue descends from (its `first_sha`), standing until reverted or cleared. `issues`: the owner's open `claude` issues, bodies only, never `claude-needs-you`. `diff-check`: no `deny_paths` file (the checks, the rules, release, CloudKit, the website, `.claude/`, `.github/`), no deletion, 8 files and 300 lines at most. `revert-ok`: an exact `git revert` of a worker commit (equal `patch-id`) passes even while a suspect stops the rest. The hook gates a commit with a `Claude-Worker:` trailer, or any commit under `CLAUDE_WORKER=1` (where it requires the trailer); yours pass untouched. Needs `scripts/install-hooks.sh` once on the Mac. 13 mutations.

## Sheet sweep (`journeys.sh sheets` + `CasberiUITests/SheetSweepTests.swift` + `scripts/sheet-sweep-audit.py`, 2026-10-14) — prd §1308

Owner: "is there a way for you to test all sheets and trays to make sure they open and close properly". Nothing did: `way-back-audit.py` proves a close control exists in the code, never that a sheet opens or that closing it leaves a screen that takes a touch.

- **The inventory** (`sheet-sweep-audit.py --list`): every `.sheet(`, `.fullScreenCover(`, `.dsOneSheet(` and `DSOneSheet(route:` site in `Casberi/Casberi`, plus the bare `fullScreenCover(` a `View` extension calls on itself (the note page's cover), keyed `<file>:<binding>`; a site whose item is a route enum is one key per case (`feedSheet#walletTokens`), and `SheetRoot.node` / `SettingsSheet.home` expand one level more. 121 on 2026-10-14, 117 after §1309 deleted four dead routes.
- **The manifest** (`scripts/sheet-sweep.json`): an entry per walkable sheet (launch, steps, an anchor only that sheet draws, and what must be under it after a pull down and after its control), or an exempt row saying why it cannot be walked on an iPhone simulator in the demo. The audit fails a key with neither, a key named twice, a key that no longer exists, an exempt row with no why, and an entry that checks no way to close. In `verify.sh`; 6 mutations.
- **The walk**: per entry, launch, steps (the last one opens it), the anchor must appear; a pull from the sheet's head must close it (the anchor gone or untouchable, the app running, the screen under it taking a touch); then, opened again, its control must do the same. A step PUSHED inside a sheet (prd §1238: Sources' trays, Settings' rows, an app's pages) closes the whole sheet on a pull and goes back one page on Back, so those entries name both screens (`afterSwipe`, `afterControl`). The keyboard covers Back (§865), so the walk lowers it first. One row per entry in `sheets.tsv`; a failure is the row's note, never an XCTest failure, with a screenshot and the tree as it opened.
- **Nightly**: `nightly-mac.sh` runs it after the catalogue sweep; a sheet that did not open or close files `sheet-<id>` through `file-findings.py --source sheets`, and only a run that reported every entry closes by absence. About 30s an entry.
- **Exempt, measured, not guessed**: Settings' own sheets rise only off the phone (on the phone Settings is a sheet, so a row pushes `node.settingsPage`); Apple's composers (no Messages or Mail account on a simulator); the document camera; Safe/Aztec/Logos pairing asks (no peer); demo-gated ones (`nftPicks`, >8 faces, a Logos key, a first real connect). The dead routes the inventory found were deleted (§1309).
- **Where it stands (2026-10-15, after the second pass)**: 71 entries walk 67 of the 117 sheets; 63 open and close both ways on the simulator, and 4 fail on what look like real defects (below). 44 are exempt with a measured reason (off the phone, no simulator path, the demo not carrying what raises it, a dead tap). 6 are NOT WALKED YET, each naming what the walk found: Open profile, Every transfer with and a linked-note row (no demo thing found that draws them), a folder's Share (a hold opened the folder), a highlight's Share (no demo body to keep a passage from) and the sketch canvas (below).
- **One test case per sheet** (`SheetSweepTests.defaultTestSuite`): XCUITest ends a test at a failed interaction ("Failed to determine hittability"), and one method for the whole sweep ended every sheet after the first hiccup, twice. A case that ends early still writes its row (`tearDown`); `journeys.sh` retries a failed case once and keeps each sheet's last row. A walk from the Feed's Sources tile scrolls the Feed to the top first: a Feed left scrolled puts the tile under the Demo pill, where it cannot be hit (that was the "hiccup" that repeated on the same two sheets).
- **What it found (reported, not fixed here)**: Safari's Done over an app's Website and over a key page's provider door closes the whole Sources sheet to the Feed, where a pull returns to the app's page (`app-website`, `app-key-door`); ENS's `nick.eth` row opens a blank page with only Back (`app-thing`); a Wallet tile's sheet (`Wallet · Needs you`) does not close on a pull from its title or its grabber, whose head sits under the Demo pill (`wallet-tile`); the Wallet › Subscriptions sheet raises a plan's sheet on top of itself rather than pushing (§1238); the sketch canvas takes a pull from its grabber (§1023 says a pull closes it); in the demo a token row is a dead tap (its holdings carry no route).

## Wallet row audit (`scripts/wallet-row-audit.py`, 2026-10-23) → prd §1482

**What it catches.** A Wallet list row standing off the one pitch: a hand-written `listRowInsets` naming an air, a mark inset or a trailing `s4`; a `frame(minHeight:)` literal other than 44; a row padded by hand (`padding(.vertical, s1|s2)` under a `body20` title); a title stack at a 1pt gap; `DSPushRowLabel` without its 44pt head or 2pt gap; `WalletCardStyle.rowInsets`/`stackInsets` off their numbers.

**Why it exists.** The user reported the Wallet's spacing three times ("the spacing of text is different on each screen in wallet … we have tried this more than once to fix"). Measured on 2026-10-23 the pages drew four pitches (30/47, 52, 55, 68), two trailing edges (15 and 27) and two gaps (1 and 2), because each pass fixed the rows it looked at and nothing held the rest. A screenshot sweep cannot see 55 beside 52; a check that names the numbers can.

**The check**, static, no build: over `FILES` (the Wallet's seventeen row files) plus `Design/DSPushRow.swift` and `Screens/WalletFeedTiles.swift`, comments stripped. `--self-test` copies the files aside and applies eight mutations, one or two per check, each on a line the clean tree holds; a mutation whose anchor is missing is reported DEAD, never counted as caught (the `dead-mutations` lesson).

**What it deliberately does not check:** a sheet row's horizontal edges (the Tokens tray keeps the tray's); whether a row is drawn through a template at all (§744's `feed-row-skeleton-audit.py`); rows in a Wallet file not on `FILES` — a new file is added by hand, and the header says so.

## Wallet walk (`scripts/wallet-walk.sh [page …]`, by hand, 2026-12-14)

Presses every button on every wallet page of the demo and logs what each did
(`scripts/wallet-walk.json` lists the pages, `CasberiUITests/WalletWalkTests.swift`
presses). `walk.tsv` says `changed`, `NOTHING`, `CRASHED`, `LEFT-APP`, `GONE`,
`LOST-PAGE` or `NO-WAY-BACK`, with a screenshot per press. A tab already picked
reads `NOTHING`, which is right. `WALK_NOBUILD=1` reuses the last build and
`WALK_DEVICE=<udid>` picks the simulator; drive nothing else on it meanwhile.
Not in the pass: a page takes 2 to 12 minutes. It finds dead controls, never a
wrong figure: read the screenshots for those.
