#!/usr/bin/env python3
"""One simulator at a time, and nothing left running.

A booted simulator is a few hundred processes and several GB, on a 16 GB Mac.
Builds queue behind xcb.sh, but simulators were never queued or put away: with
three up, a build's compilers got a tenth of a core each while the system
swapped. So sessions take turns on the simulator, and what nobody is using is
shut down.

  hook             Claude Code hook (stdin JSON): takes or renews the session's
                   turn when a call drives a simulator, refuses it when another
                   session has the turn, and gives the turn back at session end
  wait             block until the turn is free, then take it for this session
  hold PID [UDID]  the same for a script: the turn lasts while PID lives
  release          give the turn back and shut down the simulators it named
  sweep [-n]       shut down unused simulators, close abandoned headless Chromes
                   (repo-sync.sh runs it every five minutes, xcb.sh before a
                   build). -n only says what it would do
  status           who has the turn
  --self-test      prove the rules on made-up processes

A turn lapses after 15 idle minutes, or 5 when someone is waiting. Shutting a
simulator down keeps its apps and data. Nothing here erases or deletes one.

What it cannot see: a session whose checkout predates the hook. Its simulator is
kept while a simctl or xcodebuild call names it, or for 15 minutes after a boot
or an app launch. The front app being Simulator keeps everything.
"""
import contextlib
import fcntl
import json
import os
import re
import signal
import subprocess
import sys
import time

DIR = os.environ.get("SIM_TURN_DIR") or os.path.expanduser("~/Library/Caches/casberi-sim-turn")
IDLE, IDLE_WANTED = 15 * 60, 5 * 60
WAITER_FRESH = 30          # a waiter re-registers every few seconds
MAX_WAIT = 60 * 60
CHROME_AGE = 10 * 60
UDID = re.compile(r"\b[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}\b", re.I)
PASSIVE = {"list", "help", "shutdown", "delete", "create", "runtime", "getenv"}


# ── The turn ───────────────────────────────────────────────────────
@contextlib.contextmanager
def state():
    os.makedirs(DIR, exist_ok=True)
    with open(os.path.join(DIR, "turn.json"), "a+") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        f.seek(0)
        try:
            s = json.load(f)
        except ValueError:
            s = {}
        for key, empty in (("turn", None), ("waiters", {}), ("seen", {})):
            s.setdefault(key, empty)
        yield s
        f.seek(0)
        f.truncate()
        json.dump(s, f)


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass
    return True


def fresh(s, now, wanted=None):
    """The turn if it still stands, else None."""
    t = s["turn"]
    if not t:
        return None
    if any(alive(p) for p in t["pids"]):
        return t
    if wanted is None:
        wanted = any(now - at < WAITER_FRESH for who, at in s["waiters"].items() if who != t["owner"])
    return t if now - t["last"] < (IDLE_WANTED if wanted else IDLE) else None


def take(s, owner, now, where="", udids=(), pid=None):
    """True when `owner` has the turn after this call."""
    t = fresh(s, now)
    if t and t["owner"] != owner:
        return False
    if not t:
        t = s["turn"] = {"owner": owner, "since": now, "pids": [], "udids": {}}
    t["last"], t["where"] = now, where or t.get("where", "")
    t["pids"] = [p for p in t["pids"] if alive(p)] + ([pid] if pid else [])
    t["udids"].update({u.upper(): now for u in udids})
    s["waiters"].pop(owner, None)
    return True


def me(pid=None):
    return os.environ.get("CLAUDE_CODE_SESSION_ID") or "pid:%d" % (pid or os.getppid())


def wait_for_turn(owner, udids=(), pid=None):
    start, said = time.time(), False
    while True:
        with state() as s:
            if take(s, owner, time.time(), os.getcwd(), udids, pid):
                break
            s["waiters"][owner] = time.time()
            holder = s["turn"]
        if not said:
            print("sim-turn: waiting for the simulator, in use from %s" % holder["where"], file=sys.stderr)
            said = True
        if time.time() - start > MAX_WAIT:
            print("sim-turn: gave up after an hour", file=sys.stderr)
            return 1
        time.sleep(4)
    if said:
        print("sim-turn: got the simulator after %ds" % (time.time() - start), file=sys.stderr)
        with contextlib.redirect_stdout(sys.stderr):
            sweep()     # put away what the last session left up
    return 0


# ── Which calls drive a simulator ──────────────────────────────────
def drives(command):
    """Whether a shell command uses a simulator. Quoted text and heredocs are
    dropped first, so a grep for `simctl boot` or a commit message is not one."""
    c = command.replace("\\\n", " ")
    c = re.sub(r"<<-?\s*(['\"]?)(\w+)\1.*?^\s*\2\s*$", " ", c, flags=re.S | re.M)
    c = re.sub(r"'[^']*'|\"(?:\\.|[^\"\\])*\"", " Q ", c)
    c = re.sub(r"(^|\s)#[^\n]*", " ", c)
    verbs = re.findall(r"\bsimctl\s+(?:--set\s+\S+\s+)?([a-z_]+)", c)
    if any(v not in PASSIVE for v in verbs):
        return True
    return bool(re.search(r"\bxcb\.sh\b[^\n;|&]*\stest(-without-building)?\b", c))


def usual_device():
    """What `$(scripts/sim-device.py)` in a command will turn into."""
    here = os.path.dirname(os.path.abspath(__file__))
    out = subprocess.run([sys.executable, os.path.join(here, "sim-device.py")],
                         capture_output=True, text=True, timeout=15).stdout
    return UDID.findall(out)


def hook(event, now=None):
    """The refusal for this hook event, or None."""
    now = now or time.time()
    owner, tool, args = event.get("session_id"), event.get("tool_name", ""), event.get("tool_input") or {}
    if not owner:
        return None
    if event.get("hook_event_name") == "SessionEnd":
        release(owner)
        return None
    if tool == "Bash":
        text = args.get("command", "")
        if not drives(text):
            return None
    else:
        if args.get("action") == "detach":
            return None
        text = json.dumps(args)
    # A stray UUID costs nothing: it matches no simulator.
    named = UDID.findall(text)
    if "sim-device.py" in text:
        named += usual_device()
    with state() as s:
        if take(s, owner, now, event.get("cwd", ""), named):
            return None
        holder = s["turn"]
    return ("Another session is using the simulator (from %s, last used %ds ago), and this Mac runs one at a time. "
            "Run `scripts/sim-turn.py wait` in the background: it exits when the turn is yours. Carry on with work "
            "that needs no simulator until then. Do not boot one another way."
            % (holder["where"] or "elsewhere", now - holder["last"]))


# ── Putting things away ────────────────────────────────────────────
def seconds(etime):
    days, _, clock = etime.rpartition("-")
    total = 0
    for part in clock.split(":"):
        total = total * 60 + int(part)
    return total + int(days or 0) * 86400


def processes():
    out = subprocess.run(["ps", "-Awwo", "pid=,ppid=,etime=,args="], capture_output=True, text=True, errors="replace").stdout
    rows = []
    for line in out.splitlines():
        parts = line.split(None, 3)
        if len(parts) == 4:
            rows.append((int(parts[0]), int(parts[1]), seconds(parts[2]), parts[3]))
    return rows


def busy(udid, procs, s, now):
    """Why this simulator is in use, or None."""
    t = fresh(s, now)
    if t:
        named = {u for u, at in t["udids"].items() if any(alive(p) for p in t["pids"]) or now - at < IDLE}
        # A command can name its device through a variable. Then keep them all.
        if udid in named or not named:
            return "its session has the turn"
    for _, ppid, age, args in procs:
        if udid not in args.upper():
            continue
        if "launchd_sim" in args:
            if age < IDLE:
                return "just booted"
        elif "/data/Containers/Bundle/Application/" in args:
            if age < IDLE and ".appex/" not in args:
                return "an app was just opened"
        elif ppid != 1 and "notifyutil" not in args and re.search(r"\bsimctl\b|\bxcodebuild\b.*\stest(-without-building)?\b", args):
            s["seen"][udid] = now
            return "a command is using it"
    if now - s["seen"].get(udid, 0) < IDLE:
        return "a command just used it"
    return None


def abandoned_chromes(procs):
    return [pid for pid, ppid, age, args in procs
            if ppid == 1 and age > CHROME_AGE and "/MacOS/" in args and " --headless" in args
            and "Helper" not in args.split(" --")[0] and "--user-data-dir=" in args
            and "playwright_chromiumdev_profile" in args]


def booted():
    out = subprocess.run(["xcrun", "simctl", "list", "devices", "booted", "-j"],
                         capture_output=True, text=True, timeout=60).stdout
    return {d["udid"].upper(): d["name"] for ds in json.loads(out)["devices"].values()
            for d in ds if d["state"] == "Booted"}


def simulator_in_front():
    front = subprocess.run(["lsappinfo", "front"], capture_output=True, text=True).stdout.strip()
    info = subprocess.run(["lsappinfo", "info", "-only", "bundleid", front], capture_output=True, text=True).stdout
    return "com.apple.iphonesimulator" in info


def shut_down(udid):
    subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True, timeout=120)


def sweep(dry=False):
    procs, now = processes(), time.time()
    would = "would " if dry else ""
    for pid in abandoned_chromes(procs):
        print("sim-turn: %sclose abandoned headless Chrome %d" % (would, pid))
        if not dry:
            with contextlib.suppress(ProcessLookupError):
                os.kill(pid, signal.SIGTERM)
    if not any("launchd_sim" in args for _, _, _, args in procs):
        return 0
    up, front = booted(), simulator_in_front()
    for udid, name in up.items():
        with state() as s:
            why = "you have Simulator in front" if front else busy(udid, procs, s, now)
        if why:
            print("sim-turn: kept %s: %s" % (name, why))
            continue
        print("sim-turn: %sshut down %s, unused" % (would, name))
        if not dry:
            shut_down(udid)
    return 0


def release(owner):
    with state() as s:
        t = s["turn"]
        s["waiters"].pop(owner, None)
        if not t or t["owner"] != owner:
            return 0
        s["turn"] = None
    up = booted() if t["udids"] else {}
    for udid in t["udids"]:
        if udid in up:
            shut_down(udid)
    return 0


# ── Self-test ──────────────────────────────────────────────────────
def self_test():
    import tempfile
    global DIR
    DIR = tempfile.mkdtemp()
    bad = []

    def ok(label, condition):
        if not condition:
            bad.append(label)

    a, b, now = "A" * 8 + "-1111-1111-1111-" + "A" * 12, "B" * 8 + "-2222-2222-2222-" + "B" * 12, time.time()

    for c in ("xcrun simctl boot X", "ls; xcrun simctl launch $U com.x", "U=$(x) && simctl io X screenshot a.png",
              "scripts/xcb.sh -scheme Casberi \\\n  -destination 'id=X' test"):
        ok("drives: " + c, drives(c))
    for c in ("xcrun simctl list devices booted", "grep -n 'xcrun simctl boot' scripts", "xcrun simctl shutdown X",
              "git commit -F - <<'EOF'\nxcrun simctl boot X\nEOF", "scripts/xcb.sh -scheme Casberi build", "# simctl boot X"):
        ok("does not drive: " + c, not drives(c))

    def call(who, command, at):
        return hook({"session_id": who, "tool_name": "Bash", "tool_input": {"command": command}, "cwd": "/" + who}, at)

    use = "xcrun simctl launch %s x" % a
    ok("first session takes the turn", call("one", use, now) is None)
    ok("second is refused, and told how to wait", "sim-turn.py wait" in (call("two", use, now + 60) or ""))
    ok("the refused session may still read", call("two", "xcrun simctl list", now + 60) is None)
    ok("the holder carries on", call("one", use, now + 60) is None)
    ok("still held at 14 minutes", call("two", use, now + 60 + 14 * 60) is not None)
    ok("lapsed at 15 minutes", call("two", use, now + 60 + IDLE) is None)
    s = {"turn": {"owner": "one", "last": now, "pids": [], "udids": {a: now}, "where": ""}, "waiters": {}, "seen": {}}
    ok("held at 6 minutes with nobody waiting", fresh(s, now + 360))
    s["waiters"] = {"two": now + 355}
    ok("lapsed at 6 minutes with someone waiting", not fresh(s, now + 360))
    s["waiters"] = {"one": now + 355}
    ok("waiting on yourself is not waiting", fresh(s, now + 360))
    s["turn"]["pids"] = [os.getpid()]
    ok("a live script keeps it however long", fresh(s, now + 9 * IDLE))
    child = subprocess.Popen(["true"])
    child.wait()
    s["turn"]["pids"] = [child.pid]
    ok("a dead script does not", not fresh(s, now + 9 * IDLE))

    none = {"turn": None, "waiters": {}, "seen": {}}
    dev = "/U/Library/Developer/CoreSimulator/Devices/%s/data" % a
    old = (9, 1, 9 * IDLE, "launchd_sim %s/var/run/x.plist" % dev)
    app = dev + "/Containers/Bundle/Application/Z/Casberi.app/"
    ok("an old idle simulator goes", busy(a, [old], none, now) is None)
    ok("a new one stays", busy(a, [(9, 1, 60, old[3])], none, now))
    ok("one with a fresh app stays", busy(a, [old, (10, 9, 60, app + "Casberi")], none, now))
    ok("a widget's restart is not use", busy(a, [old, (10, 9, 60, app + "PlugIns/W.appex/W")], none, now) is None)
    ok("the app's own panel watching is not use",
       busy(a, [old, (10, 9, 60, "simctl spawn %s notifyutil -v" % a)], none, now) is None)
    ok("an install is use", busy(a, [old, (10, 9, 60, "simctl install %s x" % a)], none, now))
    ok("a build queued for it is not use",
       busy(a, [old, (10, 9, 60, "xcodebuild -destination id=%s build" % a)], {"turn": None, "waiters": {}, "seen": {}}, now) is None)
    ok("and is remembered", busy(a, [old], none, now + 60) and busy(a, [old], none, now + IDLE) is None)
    held = {"turn": {"owner": "one", "last": now, "pids": [], "udids": {a: now}, "where": ""}, "waiters": {}, "seen": {}}
    ok("the holder's simulator stays", busy(a, [], held, now))
    ok("a second one does not", busy(b, [], held, now) is None)
    held["turn"]["udids"] = {}
    ok("an unnamed one is kept", busy(b, [], held, now))

    chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    lone = " --headless --user-data-dir=/T/playwright_chromiumdev_profile-x"
    ok("only the abandoned headless Chrome goes", abandoned_chromes([
        (1001, 1, 9999, chrome + lone), (1002, 77, 9999, chrome + lone), (1003, 1, 30, chrome + lone),
        (1004, 1, 9999, chrome), (1005, 1, 9999, chrome + " --headless --user-data-dir=/T/mine")]) == [1001])
    ok("etime", (seconds("01-03:19:41"), seconds("02:46")) == (98381, 166))

    for label in bad:
        print("✗ " + label)
    print("✗ sim-turn self-test" if bad else "✓ sim-turn self-test")
    return 1 if bad else 0


def main(argv):
    cmd = argv[0] if argv else "status"
    if cmd == "--self-test":
        return self_test()
    if cmd == "hook":
        # Anything unexpected lets the call through: a broken queue must not
        # stop the work.
        try:
            why = hook(json.load(sys.stdin))
        except Exception as e:  # noqa: BLE001
            print("sim-turn: %s" % e, file=sys.stderr)
            return 0
        if why:
            print(json.dumps({"hookSpecificOutput": {
                "hookEventName": "PreToolUse", "permissionDecision": "deny", "permissionDecisionReason": why}}))
        return 0
    if cmd == "wait":
        return wait_for_turn(me())
    if cmd == "hold":
        if os.environ.get("CI"):
            return 0
        return wait_for_turn(me(int(argv[1])), argv[2:3], int(argv[1]))
    if cmd == "release":
        return release(me())
    if cmd == "sweep":
        return sweep("-n" in argv)
    if cmd == "status":
        with state() as s:
            t = fresh(s, time.time())
        print("in use from %s, last used %ds ago" % (t["where"], time.time() - t["last"]) if t else "free")
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
