#!/bin/zsh
# ipad-display-check.sh <Casberi.app> — Casberi draws on an iPad's real display.
#   ipad-display-check.sh --self-test    the judge passes a drawn screen and fails a black one
#
# An iPad once showed only its status bar: a UIKit overlay window had been
# painted black over the app. The app's own picture of itself was perfect, and
# so was its accessibility tree, so only the simulator's DISPLAY can answer.
# Makes its own iPad, looks at it and deletes it.
set -u
judge() { # <png> → "lit" when more than 2% of the page under the status bar is not black
  local small=$(mktemp -d)/s.png
  sips -Z 480 -s format png "$1" --out $small >/dev/null 2>&1 || cp "$1" $small   # shrunk: the reader below is plain Python
  python3 -I - $small <<'PY'
import struct, sys, zlib
b = open(sys.argv[1], "rb").read(); i = 8; z = b""
while i < len(b):
    n, k = struct.unpack(">I4s", b[i:i+8]); d = b[i+8:i+8+n]; i += n + 12
    if k == b"IHDR": w, h, depth, color = struct.unpack(">IIBB", d[:10])
    if k == b"IDAT": z += d
px = {2: 3, 6: 4}[color] * (depth // 8); raw = zlib.decompress(z); row = w * px + 1
prev = bytearray(w * px); lit = seen = 0
for y in range(h):
    f = raw[y*row]; cur = bytearray(raw[y*row+1:(y+1)*row])
    if f == 1:
        for x in range(px, len(cur)): cur[x] = (cur[x] + cur[x-px]) & 255
    elif f == 2:
        cur = bytearray((a + c) & 255 for a, c in zip(cur, prev))
    elif f == 3:
        for x in range(len(cur)): cur[x] = (cur[x] + ((cur[x-px] if x >= px else 0) + prev[x]) // 2) & 255
    elif f == 4:
        for x in range(len(cur)):
            a = cur[x-px] if x >= px else 0; c = prev[x-px] if x >= px else 0; u = prev[x]; p = a + u - c
            pa, pb, pc = abs(p-a), abs(p-u), abs(p-c)
            cur[x] = (cur[x] + (a if pa <= pb and pa <= pc else u if pb <= pc else c)) & 255
    prev = cur
    if h * 0.06 < y < h * 0.95 and y % 2 == 0:   # clear of the status bar, the home bar and the resize corner
        step = depth // 8
        for x in range(0, w, 2):
            seen += 1; lit += max(cur[x*px], cur[x*px+step], cur[x*px+2*step]) > 20
print("lit" if lit > seen * 0.02 else "black")
PY
}
if [[ "${1:-}" == --self-test ]]; then
  T=$(mktemp -d); python3 -I - "$T" <<'PY'
import struct, sys, zlib
def png(path, card):
    w, h = 200, 280
    rows = b"".join(b"\0" + b"".join(bytes((255,)*3) if y < 8 or (card and 80 < y < 160) else b"\0\0\0" for x in range(w)) for y in range(h))
    c = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + c(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + c(b"IDAT", zlib.compress(rows)) + c(b"IEND", b""))
png(sys.argv[1] + "/drawn.png", True); png(sys.argv[1] + "/black.png", False)
PY
  [[ $(judge $T/drawn.png) == lit ]] || { echo "✗ a drawn screen was called black"; exit 1; }
  [[ $(judge $T/black.png) == black ]] || { echo "✗ a black screen under a status bar passed"; exit 1; }
  echo "✓ ipad-display-check: a drawn screen passes, a black one fails"; exit 0
fi
APP=${1:?usage: ipad-display-check.sh <Casberi.app>}
RT=$(xcrun simctl list runtimes -j | python3 -I -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and x["name"].startswith("iOS")]; print(max(r,key=lambda x:[int(n) for n in x["version"].split(".")])["identifier"])')
TYPE=$(xcrun simctl list devicetypes | sed -nE 's/^iPad Pro 13-inch.*\((com\.apple[^)]*)\).*$/\1/p' | head -1)
U=$(xcrun simctl create "Casberi iPad display $$" "$TYPE" "$RT") || { echo "✗ no iPad simulator could be made"; exit 1; }
T=$(mktemp -d)
trap 'xcrun simctl shutdown $U >/dev/null 2>&1; xcrun simctl delete $U >/dev/null 2>&1' EXIT
xcrun simctl boot $U && xcrun simctl bootstatus $U >/dev/null && xcrun simctl install $U "$APP" || { echo "✗ the iPad did not take the app"; exit 1; }
xcrun simctl launch $U com.casberi.app -onboarded YES -demoEnter YES >/dev/null || { echo "✗ the app did not launch on the iPad"; exit 1; }
for i in {1..20}; do   # a loaded machine draws late; a covered screen never does
  sleep 3; xcrun simctl io $U screenshot $T/s.png >/dev/null 2>&1 || continue
  [[ $(judge $T/s.png) == lit ]] && { echo "✓ Casberi draws on the iPad's display (${RT##*.})"; exit 0; }
done
echo "✗ the iPad's display stayed black for a minute (${RT##*.}): something covers the app — $T/s.png"; exit 1
