---
name: screen-audit
description: Full state audit of the Casberi app — build, walk every screen via deep-link/probe hooks, screenshot, and report drift against the PRD and design system. Use when asked to audit screens, check app state, or run the recurring sweep; also suitable for scheduled/non-interactive runs (no computer-use needed).
---

# Screen audit

A sweep that catches regressions between working sessions. Drive everything with `simctl` and launch-arg hooks, because computer use is blocked in scheduled runs. Use the simulator's udid from `scripts/sim-device.py` on every `simctl` call, never `booted`.

## Procedure

1. **Build and baseline.** Run `git status` first. Uncommitted work on a screen can make it render half-built: mark that screen WIP-in-flight, not a regression. Then run `scripts/verify.sh`. It builds, installs, runs the cold-launch survival loop, and shoots Home, Feed and Apps.
   - A launch-survival failure is the most severe finding a run can produce. Report it first, with `launch-survival.log`.
   - If the build fails, rebuild once: a peer may have been mid-edit. A failure on an unchanging tree is the finding; one that clears on rebuild is noted and the run goes on.
2. **Performance.** Run `scripts/perf.sh` after step 1, which warms the on-device model. Report its three numbers every run (launch, memory, answer). Fold any `⚠` lines in `perf.txt` into the findings. Read a flag against `scripts/output/perf-history.csv`: a single spike that snaps back next run is host jitter. `answer: n/a` means the model is off on the host.
3. **Walk the screens.** Grant permissions once, up front: `xcrun simctl privacy <udid> grant photos com.casberi.app`, plus `calendar` and `microphone`. Don't grant `photos-add` or `all`: an add-only state provokes the app's upgrade dialog. Then, for each screen: terminate the app, relaunch with the hook and `-onboarded YES`, wait about 7s, and run `xcrun simctl io <udid> screenshot <name>.png`.
   - Settings: `-openSettings YES`. Its pages: `-openRoom Wallet -openSection settingsAccounts|settingsSecurity`. One account's guide: `settingsAccounts` plus `-accountsGuide safe|pools|railgun|aztec`. Data page: `-openRoom Wallet -openSection settingsApp -accountDetail data`.
   - The Safe page: `-openSafe YES -safeKeysSample YES`. One key: add `-safeCard key.enclave`.
   - Apps: `-deeplink casberi://apps`. Its field: `-openTray YES`, then add `-traySearch "<words>"` for typed results.
   - Home's holdings, with no `-openRoom`: `-holdingsLens all|private|public`, and `-holdingsOpen YES` for the open list.
   - Wallet pages: `-openRoom Wallet -openSection home|activity|spending`. Wait about 15s, because the page lands about 5s after the room.
   - Move: `-openRoom "you:move"` for its page, `-openMove YES` for its tray. Add `-movePreview create|recover|keys|ready` (with `-openRoom "you:move"`), or `-moveSendDraft` / `-moveSwapDraft` for a filled sentence.
   - Composer: `-openComposer YES`; add `-findProbe "<words>"` for a result.
   - Note sheet: `-openNote YES`, with `-noteDraft`, `-notePicture` or `-noteVoice YES`. Shoot `-noteVoice` last: its speech-recognition alert can't be granted and sticks over later shots.
   - Contacts: `-openAddresses YES`. Who sees what: `-openReach YES`, adding `-seedReceipts YES` for an undeclared host.
   - Thing sheet: `-deeplink casberi://thing/latest`. Person card: `-deeplink "casberi://person/<Bluesky|X>/<handle>"`.
   - Light mode: relaunch Home, Feed and Apps with `-theme.light 1`. The app themes from its own setting, so `simctl ui appearance` doesn't flip it. Restore with `-theme.light 0`.
   - Dynamic Type: `xcrun simctl ui <udid> content_size extra-extra-large`, re-shoot, then restore `medium`. It works on the iOS 27 runtime. On 26.5 nothing rescales: if the system Settings app is unscaled too, mark the step environment-uncovered.
   - Onboarding and empty states need an empty install (`simctl uninstall`, install, launch with no args), because the cover lifts at once over a corpus of your own. Shoot them only when the run can lose the simulator's corpus; otherwise mark them uncovered. The nightly covers the first page and the first Home with `scripts/fresh-open.sh`, on its own simulator. Afterwards relaunch `-fresh NO -onboarded YES`.
   - Shoot only what a person can reach. On the phone, `-openRoom <category>` only scrolls Home to that section, and `-walletScope seat:` and `-movePreview` draw states no tap does. Don't file from those; reach the screen the way a person would, or mark it unreached.
   - Account pages have no headless door. List them as unreached.
4. **Review each shot** against `docs/design-system.md` and `docs/product.md`. Check that empty, denied and unavailable states render honestly. Check `docs/design-decisions.md` before flagging something as new: it may have been ruled on.
5. **Doc drift.**
   - Flag any screen that brings back something `docs/design-decisions.md` says was declined, and any design-system rule the code no longer follows.
   - Compare `Casberi/Casberi/Screens/` and `docs/hooks/index.md` with step 3's walk. Flag any screen or hook the audit never visits.
   - Run `git log --oneline -5 -- docs/ .claude/CLAUDE.md`. If the rules changed recently, say so in the report.
6. **Report** findings by severity: regressions, then honesty, then polish. Each finding names its screenshot and the rule it breaks. Always include the three perf numbers. If nothing is found, say so. Don't fix anything during a run unless asked.
7. **File** each finding as a GitHub issue with `scripts/file-findings.py`:
   - Run `scripts/file-findings.py --list --source screen-audit` first. A finding that matches an open issue reuses its key exactly. A new key is `<screen>-<defect>`, in lowercase words joined by `-`.
   - Write `scripts/output/<ts>/findings.json`: `{"source": "screen-audit", "findings": [{"key", "title", "body"}], "resolved": [keys]}`. The body names the screenshot, the rule and the hook that reproduces it. `resolved` lists open keys whose screens shot clean this run. Never set `"complete": true`.
   - Run `scripts/file-findings.py --json <that file>` and put its `findings:` line in the report.
   - The repo is public: attach no screenshot, and quote no corpus content (titles, names, addresses, amounts).
   - Environment-obscured screens, WIP screens and quiet perf numbers are not findings.

## Traps that look like bugs and aren't

- **Stuck system alerts.** The Photos, notifications and Health asks can sit over every later shot after one appears. Look at the first shot of the walk. A reboot (`simctl shutdown`, `boot`, `bootstatus -b`) clears Photos and notifications. Health needs one tap by hand; if it stays, mark the shots environment-obscured.
  - The Calendar full-access ask can't be pre-granted. Don't cycle `simctl privacy` or edit `TCC.db` to fight it: that makes the app re-ask on every launch. Mark the covered screens environment-uncovered.
  - Never file a system alert itself.
- **Launch args are sticky.** They are written to the app's defaults and survive into the next launch. Before each shot, clear the ones you're done with: `xcrun simctl spawn <udid> defaults delete com.casberi.app <key>`. Keys to clear include `openSettings`, `accountDetail`, `openRoom`, `openSection`, `openTray`, `openNote`, `openAddresses`, `openReach`, `deeplink`, `theme.light` and `onboarded`. If a shot shows a screen you didn't ask for, suspect the previous shot's args.
- **Cold-load skeletons are timing.** Re-shoot before filing an "empty" widget.
- **Language.** The app has its own language setting. If shots mix languages, check `defaults read com.casberi.app app.language` and re-shoot at `en`.
- **A schema change wipes the install.** The theme resets and the demo reseeds, so corpus counts differ from run to run.
- Screenshots land in `scripts/output/<timestamp>/`, which git ignores.
