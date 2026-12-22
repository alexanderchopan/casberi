#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# The dock's drift guards (prd §591, 2026-09-03).
#
# The source strip moved from the top of the screen to the bottom edge, the
# agent bar took its leading seat, "All" joined the scrolling run and the bar's
# 0.45s hold was deleted. Every one of those is a two-file arrangement whose
# halves cannot see each other, and every failure renders as an app that works:
#
#   • The band drifting back to `.safeAreaInset(edge: .top)` is one word, and
#     the app is entirely usable afterwards — it is just the arrangement three
#     rulings were spent moving away from.
#   • The agent's seat is reserved by `MainSurface` and stood in by
#     `RootShell`, two files on two layers. Too small and the leading source
#     scrolls under the bar and becomes a room you can see and cannot tap
#     (the 2026-08-16 objection); too large and the dock opens with a hole.
#     A literal in either file drifts silently the moment the other moves.
#   • The bar pinned `.trailing` again puts it on the dock's far end, where it
#     covers the LAST chip instead of standing before the first — which looks
#     deliberate and is the same dead-source bug mirrored.
#   • "All" pinned again on the phone costs a visible chip AND renders twice,
#     since it is in `scrollingLabels` now.
#   • The hold coming back re-opens a three-round argument (§384 → §390 →
#     §550) about which of two destinations an invisible gesture should hide,
#     and a hold that reaches the agent while the panel ALSO offers it is two
#     doors to one room, one of them unmarked.
#
# A build cannot see any of it, no static audit covers it, and the screen sweep
# proves a screen painted rather than that it painted the right anatomy.
#
# Negative guards read a COMMENT-STRIPPED copy: all four files DOCUMENT this
# change by naming the very thing they must no longer do (the Obsidian/Cursor
# lesson, applied again here).
set -uo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT" || exit 1
fail=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

MAIN="Casberi/Casberi/Shell/MainSurface.swift"
ROOTS="Casberi/Casberi/Shell/RootShell.swift"
CHIPS="Casberi/Casberi/Shell/SourceChips.swift"
# The agent bar and its folder are DELETED (prd §697, 2026-09-11); the
# leading seat is `DockDoors` — the face and the grid.
DOORS="Casberi/Casberi/Shell/DockDoors.swift"
DOCK="Casberi/Casberi/Design/DSDock.swift"

for f in "$MAIN" "$ROOTS" "$CHIPS" "$DOORS" "$DOCK"; do
  [ -f "$f" ] || { echo "✗ $f not found"; exit 1; }
done

strip_comments() {
  # A character scanner, not a regex: a `//` inside a string literal must not
  # open a comment, and a line comment holding a `/*` must not open a block
  # that swallows the rest of the file (the hero-tint audit paid for that one).
  python3 - "$1" <<'PY'
import sys
src = open(sys.argv[1]).read()
out = []; i = 0; n = len(src)
while i < n:
    c = src[i]
    if c == '"':
        out.append(c); i += 1
        while i < n and src[i] != '"':
            if src[i] == '\\': out.append(src[i]); i += 1
            if i < n: out.append(src[i]); i += 1
        if i < n: out.append(src[i]); i += 1
        continue
    if c == '/' and i + 1 < n and src[i+1] == '/':
        while i < n and src[i] != '\n': i += 1
        continue
    if c == '/' and i + 1 < n and src[i+1] == '*':
        i += 2
        while i + 1 < n and not (src[i] == '*' and src[i+1] == '/'): i += 1
        i += 2
        continue
    out.append(c); i += 1
print(''.join(out))
PY
}
strip_comments "$MAIN"  > "$TMP/main.nc"
strip_comments "$ROOTS" > "$TMP/root.nc"
strip_comments "$CHIPS" > "$TMP/chips.nc"
strip_comments "$DOORS" > "$TMP/doors.nc"

# --- 1. the band is a BOTTOM inset -----------------------------------------
# Reads the MOUNT and its content across a line break: §865a put the keyboard
# gate inside this inset's builder, so the one-line spelling this used to match
# is gone while the fact it checks — the band is mounted on the BOTTOM edge —
# is unchanged. Matching a formatting rather than a fact is what made that a
# two-guard change instead of one.
tr '\n' '\001' < "$TMP/main.nc" \
  | grep -q 'safeAreaInset(edge: \.bottom, spacing: 0) {[^}]*bandInset' \
  || { echo "✗ MainSurface no longer applies bandInset to the BOTTOM edge — the whole of §591"; \
       echo "  is that the app's primary navigation sits in the thumb zone."; fail=1; }
grep -q 'safeAreaInset(edge: .top, spacing: 0) { bandInset }' "$TMP/main.nc" \
  && { echo "✗ the band is back on the TOP edge."; fail=1; }

# --- 2. the seat is one number, read by both sides --------------------------
# The strip runs UNDER the bar and melts its chips out before the bar's edge —
# it does not start beside it. A `.padding(.leading, agentSeat)` drew the scroll
# view's clip as a flat vertical line against the bar's round glass.
grep -q 'DSDock.agentSeat' "$TMP/chips.nc" \
  || { echo "✗ SourceChips no longer measures its melt from DSDock.agentSeat — chips will"; \
       echo "  either collide with the agent bar or be cut off by a hard clip edge."; fail=1; }
grep -q 'padding(.leading, DSDock.agentSeat)' "$TMP/main.nc" \
  && { echo "✗ MainSurface pads the strip past the bar again — that draws the scroll view's"; \
       echo "  clip as a flat line against the bar's round glass instead of melting."; fail=1; }
grep -q 'static func agentSeat' "$DOCK" \
  || { echo "✗ DSDock.agentSeat is gone — the shared metric both layers read."; fail=1; }
# The bar's mark is the SAME SIZE as a chip's (§591d). `DSDock.agentSize`
# mirrors `SourceChips.iconSize`, which is private to that view and cannot be
# read from the design layer — so the two are pinned here instead, in both
# states. A 44 among 46s reads as a shrunken chip rather than a distinction,
# and a bar that did not fold would grow relatively larger exactly when the row
# got tighter.
# THE FOLD IS CONTINUOUS (2026-09-05): the strip's mark size is READ off
# DSDock's fold form rather than mirrored as a literal, so the chips and the
# bar cannot be different sizes at any point of the travel.
# The seat OUTGREW the chip (prd §1093): it stands at the chip's frame so a
# 46pt face scrolling under it never matches it; the chips read `chipMark`.
grep -q 'iconSize: CGFloat { DSDock.chipMark(fold: fold) }' "$TMP/chips.nc" \
  || { echo "✗ SourceChips.iconSize no longer reads DSDock.chipMark(fold:) — the strip's"; \
       echo "  marks can jump mid-fold, or have grown to the seat's size (prd §1093)."; fail=1; }
grep -q 'static func agentSize(fold: CGFloat)' "$DOCK" \
  || { echo "✗ DSDock.agentSize lost its fold form — the continuous fold has no metric."; fail=1; }
grep -q 'DSDock.agentSize(fold: chrome.fold)' "$TMP/doors.nc" \
  || { echo "✗ DockDoors no longer sizes itself off ShellChrome.fold — it would jump 46→40"; \
       echo "  while the chips beside it slide, or RootShell would re-render per scroll tick."; fail=1; }
grep -q 'DSDock.SeatInset()' "$TMP/root.nc" \
  || { echo "✗ RootShell no longer seats the bar through DSDock.SeatInset — the bar's"; \
       echo "  bottom inset would stop following the fold, or the shell body would read it."; fail=1; }
# `DSDock.SlabInset` is DELETED with the phone's strip (prd §930): the band
# holds no slab, so nothing pads one. `SeatInset` above is the one fold-follower.
grep -q 'DSDock.SlabInset()' "$TMP/main.nc" \
  && { echo "✗ MainSurface pads a slab again — the strip is the rooms tray since §930."; fail=1; }
strip_comments "Casberi/Casberi/Shell/ShellChrome.swift" > "$TMP/chrome.nc"
grep -q 'func trackFold' "$TMP/chrome.nc" && grep -q 'func settleFold' "$TMP/chrome.nc" \
  || { echo "✗ ShellChrome lost trackFold/settleFold — the fold is a direction flip again."; fail=1; }
grep -q 'chrome.minimized = down' "$TMP/chrome.nc" \
  && { echo "✗ minimizesChrome writes the boolean from scroll DIRECTION again — the dock"; \
       echo "  would blink on a reversed scroll instead of following the finger."; fail=1; }
grep -q 'onScrollPhaseChange' "$TMP/chrome.nc" \
  || { echo "✗ minimizesChrome no longer settles the fold when the scroll goes idle — a slow"; \
       echo "  drag could leave the dock half-folded forever."; fail=1; }
# THE PAGE FOLLOWS THE FINGER (2026-09-05).
strip_comments "Casberi/Casberi/Shell/PageSwipeCatcher.swift" > "$TMP/pan.nc"
grep -q 'override func touchesMoved' "$TMP/pan.nc" \
  || { echo "✗ PageSwipeCatcher no longer reports the finger's moves — the room fires on"; \
       echo "  release again instead of following the drag."; fail=1; }
grep -q 'struct PagerDrag' "$TMP/main.nc" \
  || { echo "✗ MainSurface lost PagerDrag — the room does not follow the finger, or the"; \
       echo "  offset is read in MainSurface's own body (a re-render per touch move)."; fail=1; }
grep -q 'chrome.pageDragX = 0' "$TMP/main.nc" \
  || { echo "✗ go(to:) no longer resets the drag in the committing transaction — the incoming"; \
       echo "  room would mount offset by the last finger position."; fail=1; }
# THE CARD IS KEYED TO THE TURN, NOT TO THE SCREEN (prd §648, 2026-09-08).
# Every card signal in `PagerDrag` — corner, lit edge, scale, tilt, shadow —
# used to be scaled by `abs(x) / pagerFrame.width`, the fraction of the SCREEN
# crossed. A turn commits at 60pt, which on a 393pt screen is 0.153, so at the
# moment the page turned the tilt was 0.61° and the shadow was black at 0.076
# on a black page: the whole vocabulary was there and keyed to a distance the
# gesture never reaches. Reported as "the rooms don't seem to be moving like a
# card when you swipe". `pageDragProgress` reaches 1 at 66pt and `PagerCover`
# already read it, so the two halves of one carousel were on two ramps — that
# disagreement is the finding, and this is what stops it recurring. Nothing
# else can see it: the build is clean, the app turns pages perfectly, and a
# screenshot cannot photograph a ramp.
grep -q 'let lift: CGFloat = 0' "$TMP/main.nc" \
  || { echo "✗ PagerDrag lifts the page into a card again — since prd §1207 item 3 the"; \
       echo "  pages are one strip and the page slides flat (amends §648)."; fail=1; }
grep -q 'heading \* 4 \* lift' "$TMP/main.nc" \
  || { echo "✗ the tilt is no longer on the same ramp as the rest of the card — §632's 4° is"; \
       echo "  the ruling, and it is only reached if it rides the turn."; fail=1; }
grep -q 'abs(x) / width' "$TMP/main.nc" \
  && { echo "✗ the screen-width share is back in PagerDrag — that is the §648 defect itself."; fail=1; }
grep -q 'let p = min(1, abs(chrome.pageDragProgress))' "$TMP/main.nc" \
  || { echo "✗ PagerCover no longer runs on the drag's progress — the two halves of the"; \
       echo "  carousel would disagree about when a turn is a turn, which is §648's cause."; fail=1; }
# THE PAGE IS NOT CLIPPED AT REST, AND THE BAND PAINTS NO PLATE (prd §677,
# 2026-09-10, user: "why is there a black bar. the shapes and glass bar doesn't
# go over the screen?"). Three layers made that bar: `PagerDrag`'s clip (radius
# 0 at rest still clips to the page's bounds, which stop at the band), §649's
# opaque page-colour plate behind the band, and the soft scroll-edge fade over
# the whole inset. The clip is `PageClip`, a Shape that reaches below the page
# at rest and is the rounded card only while lifted; the plate is gone; the
# bottom edge fade is hidden. Seen on the simulator: rows run under the folder
# and the dock, and the glass refracts them. §649's scrim guards are retired
# with the scrim — a fixed ramp on a plate that no longer exists is not a rule.
grep -q 'clipShape(PageClip(lift: lift))' "$TMP/main.nc" \
  || { echo "✗ PagerDrag no longer clips through PageClip (prd §677) — a plain clipShape cuts"; \
       echo "  every row beneath the bottom band at the band's top edge: the black bar."; fail=1; }
grep -q 'struct PageClip: Shape' "$TMP/main.nc" \
  || { echo "✗ PageClip is gone (prd §677)."; fail=1; }
awk '/private var bandInset: some View/,/private var bandContent: some View/' "$TMP/main.nc" \
  | grep -qE 'DS\.page|DS\.themedPage|Color\.black' \
  && { echo "✗ the bottom band paints an opaque plate again (prd §677 retired §649's scrim) —"; \
       echo "  the glass would float over the page colour with nothing to refract."; fail=1; }
strip_comments "Casberi/Casberi/Design/Glass.swift" > "$TMP/glass677.nc"
grep -q 'scrollEdgeEffectHidden(true, for: .bottom)' "$TMP/glass677.nc" \
  || { echo "✗ the feed's bottom scroll-edge fade is back (prd §677) — over a band that holds"; \
       echo "  a folder or a rail it is ~160pt of page colour, i.e. the plate by another name."; fail=1; }
# THE LEAN MOVED INTO ITS OWN LEAF (2026-09-06, prd §632 second amendment) —
# THE SELECTION TRAVELS ON A GLIDE AND NEVER LEANS (prd §667). `ChipLean` —
# the fill drifting toward the neighbour under a drag and snapping back on
# landing, its travel on whatever bouncy spring the change came in — is
# DELETED. One object (`SelectionTravel`) carries both the word chips' fill and
# the mark chips' ring, pins its transaction to `DS.Motion.glide` (bounce 0),
# and reads NO drag state, so nothing in the strip rebuilds per touch move.
grep -q 'struct SelectionTravel' "$TMP/chips.nc" \
  || { echo "✗ SelectionTravel is gone — the selection has no single object to travel as."; fail=1; }
[ "$(grep -c 'SelectionTravel(ns: ' "$TMP/chips.nc")" -ge 2 ] \
  || { echo "✗ the fill and the ring no longer both travel through SelectionTravel."; fail=1; }
# THE SELECTION DOES NOT TRAVEL, AND THE EFFECT IS GONE (prd §676). §667 pinned
# the travel to a glide, §697 guarded that on an animated transaction, §675 set
# the animation to nil — and the fill STILL deformed between chips, measured at
# 8 frames. `matchedGeometryEffect` is not an animation you switch off; it is a
# travel mechanism. It is removed, and the chip's tap no longer wraps its
# landing in an animation either.
grep -q 'matchedGeometryEffect(id: ChipSelection.id' "$TMP/chips.nc" \
  && { echo "✗ the selection travels again (prd §676) — matchedGeometryEffect interpolates the"; \
       echo "  fill's frame between chips, which is the deform the user called a slide."; fail=1; }
grep -qE 't\.animation = DS\.Motion\.glide|\$0\.animation = DS\.Motion\.glide' "$TMP/chips.nc" \
  && { echo "✗ the selection is pinned to a spring again (prd §676)."; fail=1; }
grep -q 'withAnimation(DS.Motion.folder) { onTap(label) }' "$TMP/chips.nc" \
  && { echo "✗ the chip's tap wraps its landing in an animation again (prd §676) — every state"; \
       echo "  the tap touches would animate, the selection included. The folder springs from"; \
       echo "  MainSurface, after the room's mount (§668)."; fail=1; }
# THE STRIP'S BODY DOES NOT READ THE BRIDGE STORE (prd §697). `bridges.bridges`
# is written twice per landing sync; a read in `chip(_:)` rebuilt all eleven
# chips per write. The broken-seat ring and the spoken label are leaves.
awk '/private func chip\(_ label:/,/fileprivate static func chipAccessibilityLabel/' "$TMP/chips.nc" \
  | grep -q 'bridges\.bridges' \
  && { echo "✗ chip(_:) reads bridges.bridges again — every bridge write rebuilds the strip (prd §697)."; fail=1; }
grep -q 'struct ChipAttentionRing' "$TMP/chips.nc" && grep -q 'struct ChipSpokenLabel' "$TMP/chips.nc" \
  || { echo "✗ the broken-seat ring or the spoken label is no longer a leaf (prd §697)."; fail=1; }
[ "$(grep -c 'chipAccessibilityLabel(' "$TMP/chips.nc")" -eq 2 ] \
  || { echo "✗ chipAccessibilityLabel is called from more than one place — it was built twice"; \
       echo "  per chip per body, once for a modifier that is inert on a phone (prd §697)."; fail=1; }
grep -qE 'ChipLean|leanPitch|pageDragProgress' "$TMP/chips.nc" \
  && { echo "✗ the lean is back in the strip — the indicator moves forward under a drag and"; \
       echo "  swings back on landing (prd §667), and every chip rebuilds per touch move."; fail=1; }
# SCRUB TO PICK (2026-09-05; SwiftUI's own sequence since 2026-09-09, prd §660).
# The UIKit catcher is DELETED and must stay deleted: it was attached to
# SwiftUI's private hosting scroll view by walking superviews and delivered
# from an overridden `state` setter, and it never once began on the user's
# phone ("i've never been able to scrub it on my device").
[ -f "Casberi/Casberi/Shell/DockScrubCatcher.swift" ] \
  && { echo "✗ the UIKit scrub catcher is back — it never fired on a device (prd §660)."; fail=1; }
# THE SCRUB IS DELETED (prd §662h, user: "kill it"). A hold-then-slide on a
# screen with no pointer was a hidden gesture nobody would find; in its
# sequenced form it FROZE THE STRIP'S SCROLL DEAD (§662g, measured on build
# 543), and its UIKit form cost the day. NOTHING in the strip may claim a
# touch: no SwiftUI drag or press, no UIKit recognizer, no scroll freeze. The
# wave stays for the POINTER (iPad, Mac) — the Mac dock's own case.
grep -qE 'DragGesture\(|LongPressGesture\(|sequenced\(before|UIGestureRecognizerRepresentable|UILongPressGestureRecognizer|scrollDisabled\(' "$TMP/chips.nc" \
  && { echo "✗ a finger gesture or a scroll freeze is back inside the dock's strip — the scrub is"; \
       echo "  DELETED (prd §662h); a drag on scroll content freezes the scroll (§662g)."; fail=1; }
grep -qE 'scrubbing|scrubX|scrubBegan|DockHold' "$TMP/chips.nc" \
  && { echo "✗ scrub state is back in SourceChips — deleted with the gesture (prd §662h)."; fail=1; }
grep -q 'guard let x = hoverX else { return 1 }' "$TMP/chips.nc" \
  || { echo "✗ the wave no longer rides the POINTER alone — it is the Mac dock's magnification"; \
       echo "  under a cursor, kept when the finger's scrub went (prd §662h)."; fail=1; }
# THE WAVE IS A TRANSFORM, AND IT DOES NOT RIDE A SCROLL (prd §660).
# Layout magnification changed the scroll's content size under a decelerating
# flick, which is the "doesn't scroll properly" half of the report; and a wave
# parked in viewport space rebuilt the strip once per frame for the length of
# every flick while magnifying nothing a finger could see.
grep -q 'scaleEffect(m, anchor: .bottom)' "$TMP/chips.nc" \
  || { echo "✗ the dock's magnification is layout again — it would resize the scroll's content"; \
       echo "  under a running deceleration (prd §660)."; fail=1; }
grep -qE 'waveViewportX|waveTick|waveReaches' "$TMP/chips.nc" \
  && { echo "✗ the parked magnifier is back — a strip rebuild per frame for the length of"; \
       echo "  every flick, magnifying nothing the finger is over (prd §660)."; fail=1; }
# FLAT CHIPS ON THE SLAB'S GLASS (prd §660). Eleven interactive glass elements
# in a GlassEffectContainer, inside the dock's own glass slab, inside a scroll
# view — glass on glass on scrolling content, which is what the strip cost.
awk '/private func chip\(_ label:/,/private func chipAccessibilityLabel/' "$TMP/chips.nc" \
  | grep -q 'dsGlass(' \
  && { echo "✗ a dock chip wears its own glass again — the SLAB is the glass and the chips"; \
       echo "  are ink on it (prd §660)."; fail=1; }
grep -q 'DSGlassContainer(spacing: Self.chipGap)' "$TMP/chips.nc" \
  && { echo "✗ the chip run is back inside a GlassEffectContainer — glass on glass."; fail=1; }
grep -q 'mask { stripMelt }' "$TMP/chips.nc" \
  && { echo "✗ the melt is a viewport mask again — it exists only to reach hoisted glass,"; \
       echo "  which flat chips do not have, and it renders the strip offscreen."; fail=1; }
grep -q 'visualEffect { content, proxy in' "$TMP/chips.nc" \
  || { echo "✗ the melt is gone — chips would hit the agent bar as a hard line."; fail=1; }
# The chip peek is DELETED (prd §836): on the phone the scrub's press cancelled
# it before it could fire, and the iPad/Mac rail it survived on did not need it.
grep -q 'ChipPeekModifier' "$TMP/chips.nc" \
  && { echo "✗ the chip peek is back (prd §836) — a long-press preview of a room the"; \
       echo "  person was about to open anyway."; fail=1; }
grep -q 'static func chipMark(minimized: Bool) -> CGFloat { minimized ? 40 : 46 }' "$DOCK" \
  || { echo "✗ DSDock.chipMark is no longer 46 at rest, 40 folded — the strip's marks"; \
       echo "  and DS.Face.seat have drifted apart."; fail=1; }
# prd §1093: the seat stands at the chip's FRAME, larger than any 46pt face
# that scrolls under it, so its centre still lands on the row's.
grep -q 'static func agentSize(minimized: Bool) -> CGFloat { minimized ? 48 : 56 }' "$DOCK" \
  || { echo "✗ DSDock.agentSize is no longer 56 at rest, 48 folded — the seat is back to a"; \
       echo "  face's size and disappears over one (prd §1093)."; fail=1; }
grep -q 'static func chipFrame(minimized: Bool) -> CGFloat { minimized ? 48 : 56 }' "$DOCK" \
  || { echo "✗ DSDock.chipFrame moved — re-derive agentSize, which stands at it (prd §1093)."; fail=1; }
grep -q 'AvatarDoor(mark: lit, size: size \* DSDock.faceShare)' Casberi/Casberi/Shell/TopDoors.swift \
  || { echo "✗ the face inside the seat no longer grows with its disc (prd §1093)."; fail=1; }

# --- 3. the bar stands in the LEADING corner --------------------------------
grep -q 'VStack(alignment: .leading, spacing: DS.Space.s2)' "$TMP/root.nc" \
  || { echo "✗ the floating cluster is no longer leading-aligned — the bar would sit at the"; \
       echo "  dock's far end, covering the LAST chip instead of standing before the first."; fail=1; }
grep -q 'frame(maxWidth: .infinity, alignment: .leading)' "$TMP/root.nc" \
  || { echo "✗ the floating cluster no longer pins to the leading edge."; fail=1; }

# --- 4. "All" scrolls on the phone, and only on the phone -------------------
grep -q 'axis == .vertical ? labels.filter { $0 != "All" } : labels' "$TMP/chips.nc" \
  || { echo "✗ scrollingLabels no longer forks on axis — either \"All\" is pinned on the phone"; \
       echo "  again (costing a visible chip AND rendering it twice), or the RAIL lost its"; \
       echo "  pin, which renders \"All\" twice there instead."; fail=1; }

# --- 5. the leading seat is the FACE alone, and the catalogue is the strip's
#        LAST item ---------------------------------------------------------
# THE OCTOPUS IS GONE (prd §697, 2026-09-11), and the grid door that stood
# beside the face for a few hours went to the strip's tail the same day (prd
# §700, user: "have the app icon not be fixed on the tab bar. only make the
# avatar be fixed"). The face is the one mark that is about you and the one
# that must survive into a pushed room; the catalogue is a place, and places
# scroll. The failure this guards is arithmetic and invisible: the melt, the
# reserved padding and the bar's own frame all read `agentSeat`, and a seat
# that counts a mark that is not there leaves 54pt of air before "All".
grep -q 'static func clusterWidth(fold: CGFloat) -> CGFloat { agentSize(fold: fold) }' "$DOCK" \
  || { echo "✗ DSDock.clusterWidth no longer spans exactly ONE mark — the seat holds the"; \
       echo "  face alone (prd §700); a wider cluster leaves air before All, a narrower"; \
       echo "  one runs All under the face."; fail=1; }
grep -q 'clusterInset + clusterWidth(fold: fold) + seam' "$DOCK" \
  || { echo "✗ DSDock.agentSeat no longer spans the door CLUSTER."; fail=1; }
grep -q 'DockDoors(' "$TMP/root.nc" \
  || { echo "✗ RootShell no longer hosts DockDoors — the face must stand on the shell's"; \
       echo "  own layer, which survives into a pushed room; the strip does not."; fail=1; }
grep -q 'AvatarChip(' "$TMP/doors.nc" \
  || { echo "✗ the face is gone from the dock's leading seat."; fail=1; }
# The face is a TOGGLE (user, 2026-09-12: "if you press your avatar again it
# closes that screen"). It is the one door that stands ON TOP of the screen it
# opens, so a second press that re-presents the same screen is a control that
# looks live and does nothing — §83's dead control. Both seats (the phone's
# fixed dock seat and the iPad rail's own avatar) must route through
# `HomeRoute.toggle`, never `present`. It opened ACCOUNTS since
# prd §796 (user, 2026-09-17: "what if the avatar icon was for apps and we put
# a settings button"); it was Settings from §700 to then.
# Since prd §1133f both seats TOGGLE the rooms tray, which holds every room,
# app, place and the search; a rail face that opened Apps left the iPad and
# the Mac no way to a room's apps once §1133 deleted the title pill.
# On the PHONE since prd §1280 the face goes to the Feed (user: "if we have
# for wallet we should have for feed"); the bar is the tray's door there. It is
# still never a dead control: pressed with the tray up it closes it, and on
# the Feed it returns to the top. The rail's face keeps the toggle (below).
grep -q 'chrome.goToFeed()' "$TMP/root.nc" \
  || { echo "✗ the phone's face no longer goes to the Feed (prd §1280)."; fail=1; }
SHELLCHROME="$ROOT/Casberi/Casberi/Shell/ShellChrome.swift"
awk '/func goToFeed\(\)/{f=1} f{print} f&&/^    }/{exit}' "$SHELLCHROME" > "$TMP/gofeed.nc"
grep -q 'feedTop += 1' "$TMP/gofeed.nc" \
  || { echo "✗ goToFeed no longer returns the Feed to its top — pressed on the Feed the face"; \
       echo "  would do nothing, §83's dead control (prd §1280)."; fail=1; }
grep -q 'sourceRequest = "All"' "$TMP/gofeed.nc" \
  || { echo "✗ goToFeed no longer lands on the Feed (prd §1280)."; fail=1; }
# The rail's face goes to the Feed too since prd §1714 (the tray it opened
# is deleted, §1715): the two faces are one door and behave identically.
grep -q 'chrome.goToFeed()' "$TMP/main.nc" \
  || { echo "✗ the rail's face no longer goes to the Feed as the phone's does (prd §1714)."; fail=1; }
# THE APPS SCREEN IS DELETED (prd §1234): Sources' Apps is the one catalogue,
# and every door that asked for the catalogue lands there. Its switcher,
# Settings rows and Casberi row went with it (§1033, §933, §1111).
[ ! -f "Casberi/Casberi/Screens/AppsScreen.swift" ] \
  || { echo "✗ the Apps screen is back — Sources' Apps is the catalogue (prd §1234)."; fail=1; }
grep -q "let door: Node = door == .apps ? .casberi : door" "Casberi/Casberi/Shell/HomeRoute.swift" \
  || { echo "✗ a door asking for the catalogue no longer lands on Sources (prd §1234)."; fail=1; }
grep -rq 'openSettings = ' Casberi/Casberi --include='*.swift' \
  && { echo "✗ HomeRoute.openSettings is back — the doors present Settings outright (prd §933)."; fail=1; }
# SETTINGS ARE ON THE ACCOUNT PAGE (prd §1808, amending §1111): the deep
# link and -openSettings open Account, and Apps holds no Settings folder (a
# second way into Settings is a second meaning).
[ "$(grep -c 'chrome.openSettings()' "$TMP/root.nc")" -ge 2 ] \
  || { echo "✗ RootShell's settings doors (the deep link, -openSettings) no longer open"; \
       echo "  the Account page, where Casberi's settings are (prd §1808)."; fail=1; }
! grep -rq 'SourcesSettingsFolder\|CasberiFolder(' Casberi/Casberi --include='*.swift' \
  || { echo "✗ the Settings folder is back in Apps — settings are on Account (prd §1808)."; fail=1; }
grep -qE '^[[:space:]]*case casberi[[:space:]]*$' "Casberi/Casberi/Shell/HomeRoute.swift" \
  || { echo "✗ HomeRoute.Node lost Casberi's own settings page (prd §1111)."; fail=1; }
# `.settings` is the Mac's own Settings page since §1893 (the Mac has no
# Account page to hold them); it must say so, or it is §1111's second node back.
! grep -qE '^[[:space:]]*case settings[[:space:]]*$' "Casberi/Casberi/Shell/HomeRoute.swift" \
  || grep -q "SETTINGS' OWN PAGE on the Mac (prd §1893)" "Casberi/Casberi/Shell/HomeRoute.swift" \
  || { echo "✗ a second Settings node is back — Settings is .casberi, and .settings the Mac's alone (prd §1111, §1893)."; fail=1; }
strip_comments "Casberi/Casberi/Shell/LibrarySearch.swift" > "$TMP/tray.nc"
# The rooms tray is deleted (prd §1715): its search is Library's field, and
# the Settings it finds opens the Account page, where Casberi's settings are
# (prd §1808), never a second screen.
[ ! -f "Casberi/Casberi/Shell/RoomsTray.swift" ] \
  || { echo "✗ the rooms tray is back — Search is Library's field (prd §1715)."; fail=1; }
grep -q 'chrome.openSettings()' "$TMP/tray.nc" \
  || { echo "✗ the search's Settings hit no longer opens the Account page (prd §1808)."; fail=1; }
grep -q 'route.present(' "$TMP/tray.nc" \
  && { echo "✗ the search presents a screen of its own — it stands in Library (prd §1715)."; fail=1; }
# The Addresses screen is deleted (prd §1323): the directory is Sources ›
# Contacts, so a door or a case naming it is a screen nothing should reach.
grep -qE '^[[:space:]]*case addresses[[:space:]]*$' "Casberi/Casberi/Shell/HomeRoute.swift" \
  && { echo "✗ HomeRoute.Node has an addresses case again — the directory is the Contacts app's page (prd §1323, 2026-10-30)."; fail=1; }
# THE CATALOGUE DOOR IS DELETED (prd §798, 2026-09-17, user: "you forgot to
# get rid of the account icon"). It stood in the fixed seat for a few hours
# (§697), went to the strip's tail (§700) and took a word there (§793) — by
# which point the face beside it opened the SAME screen (§796), so the dock
# carried two doors to Accounts and one of them was a tile among the places
# that is not a place.
#
# Guarded negatively in three files, because every part of it is the kind of
# thing a later pass restores by hand while "fixing" something else: the tile
# itself, the cell it was reserved in (a tail nobody draws but everybody
# counts is a hole at the end of the slab), and the view it drew.
strip_comments "Casberi/Casberi/Shell/TopDoors.swift" > "$TMP/topdoors.nc"
cat "$TMP/chips.nc" "$TMP/doors.nc" "$TMP/topdoors.nc" > "$TMP/seat.nc"
grep -q 'AppsDoor' "$TMP/seat.nc" \
  && { echo "✗ AppsDoor is back — the catalogue door is deleted (prd §798); the face"; \
       echo "  beside it opens Accounts already (§796)."; fail=1; }
grep -q 'catalogueMark\|catalogueChip' "$TMP/chips.nc" \
  && { echo "✗ the strip draws a catalogue door again (prd §798) — on the phone's tail or"; \
       echo "  at the iPad rail's head. The face is the door to Accounts."; fail=1; }
python3 - "$TMP/chips.nc" <<'PY3' || fail=1
import sys
src = open(sys.argv[1]).read()
i = src.find("private var categoryCell: CGFloat")
j = src.find("private static let restingTiles", i) if i >= 0 else -1
cell = src[i:j] if i >= 0 and j > i else ""
if not cell:
    sys.exit("✗ categoryCell not found in SourceChips — this guard is testing nothing")
if "tailTile" in cell:
    sys.exit("✗ categoryCell reserves a cell past the last category again (prd §798) — the\n"
             "  tail it was held for is deleted, so at three categories the tiles would\n"
             "  spread around a gap nothing stands in.")
if "+ allTile" not in cell:
    sys.exit("✗ categoryCell no longer counts the All tile — it is a tile since prd §767\n"
             "  and takes a cell like every category beside it.")
PY3
# THE BREAKAGE ALARM SURVIVES THE DOOR (prd §798, §83). The grid glyph filled,
# turned `DS.attention` and pulsed when a connection broke; deleting it must
# not delete the one signal in the shell that a bridge needs you. It rides the
# face now, as the dashed ring the chips already mean "broken" by — and the
# SPOKEN name has to say it too, because a ring is no use to VoiceOver.
grep -q 'DoorAlarm(' "$TMP/topdoors.nc" \
  || { echo "✗ the face no longer carries the breakage alarm (prd §798, §83) — the grid"; \
       echo "  door that used to pulse is deleted, so this is the only one left."; fail=1; }
grep -q 'bridges.attentionCount > 0' "$TMP/topdoors.nc" \
  || { echo "✗ DoorAlarm no longer reads the bridge store's attention count — it is a LEAF"; \
       echo "  for prd §670's reason, and it must read the fact it draws."; fail=1; }
grep -q 'dash: \[3, 3\]' "$TMP/topdoors.nc" \
  || { echo "✗ the alarm ring is not DASHED (2026-07-21) — solid means selected and dashed"; \
       echo "  means broken; the same hue in both jobs is indistinguishable."; fail=1; }
grep -q 'Apps, needs attention' "$TMP/topdoors.nc" \
  || { echo "✗ the face's spoken name no longer says a connection needs attention."; fail=1; }

# --- 6. a CATEGORY still springs its folder out of its own chip -------------
# Unchanged by §697: the octopus's folder is gone, every category's is not.
grep -q 'DockSpringRow(' "$TMP/main.nc" \
  || { echo "✗ MainSurface no longer uses DockSpringRow — a category's folder does not"; \
       echo "  spring out of its chip, which is the whole of the Mac-dock ruling."; fail=1; }
[ -f "Casberi/Casberi/Shell/DockFolderRow.swift" ] \
  || { echo "✗ DockFolderRow.swift is gone — the springing folder has no row."; fail=1; }
grep -q 'openFolder == .doors' "$TMP/main.nc" \
  && { echo "✗ the octopus's folder is back (prd §697): with the ask deprecated it held"; \
       echo "  two doors, and two doors are drawn in the dock now."; fail=1; }
grep -q 'openFolder == .doors' "$TMP/chips.nc" \
  && { echo "✗ SourceChips draws the doors folder again."; fail=1; }

# --- 7. the ask is DELETED, and deleted EVERYWHERE ---------------------------
# prd §697b turned the ask off behind one flag; the 2026-10-01 ruling deleted it
# (user: "re the ask side, we don't need it"). Each line below is a door a
# person would meet BY ACCIDENT if it came back — a Home Screen tile, a Siri
# phrase, a Control Center button, an icon long-press, a link. §377's lesson is
# that a feature reachable by five doors is a feature turned off at four of
# them, so these are checked one by one.
for gone in AgentBar DoorsStrip SourcesTray SourcesOverlay DoorsPanel; do
  [ -f "Casberi/Casberi/Shell/$gone.swift" ] \
    && { echo "✗ $gone is back — it was deleted with the ask."; fail=1; }
done
for gone in Casberi/Shared/AskSurface.swift Casberi/CasberiWidgets/TodayWidget.swift \
            Casberi/CasberiWidgets/KeptAskWidget.swift Casberi/Casberi/Model/TodayBrief.swift \
            Casberi/Casberi/Model/KeptAskStore.swift Casberi/Casberi/Model/MCPServer.swift; do
  [ -f "$gone" ] && { echo "✗ ${gone:t} is back — it was deleted with the ask (2026-10-01)."; fail=1; }
done
# Quick actions returned with a new ask (owner, 2026-12-18): Move, Risks,
# Transactions and Hide balances, in Shell/QuickActions.swift. The Daily
# Brief stays gone; the set the app registers replaces whatever an older
# build left on the icon.
grep -q 'Daily Brief\|dailyBrief' "Casberi/Casberi/Shell/QuickActions.swift" \
  && { echo "✗ the Daily Brief is a quick action again — it went with the ask."; fail=1; }
grep -qE 'AskCasberiIntent|SearchCasberiIntent|WeekSynthesisIntent' "Casberi/Casberi/Model/CasberiIntents.swift" \
  && { echo "✗ an ask-side Shortcuts intent is back — Siri would offer a feature the app no"; \
       echo "  longer has."; fail=1; }
for w in TodayWidget KeptAskWidget BriefControl; do
  grep -q "${w}()" "Casberi/CasberiWidgets/CasberiWidgets.swift" \
    && { echo "✗ $w is back in the widget bundle — it went with the ask."; fail=1; }
done
grep -qE 'case "(ask|brief)":' "$TMP/root.nc" \
  && { echo "✗ RootShell routes casberi://ask or casberi://brief again — both went with the ask."; fail=1; }
# ...and NO widget may mint those links: a tap would open nothing. Swept per
# file over a COMMENT-STRIPPED copy (the files explain the rule by naming the
# link). `DOCK_WIDGETS_DIR` exists so the check can be proven on a scratch copy.
WIDGETS_DIR="${DOCK_WIDGETS_DIR:-Casberi/CasberiWidgets}"
for wf in "$WIDGETS_DIR"/*.swift; do
  strip_comments "$wf" > "$TMP/widget.nc"
  grep -qE 'casberi://(brief|ask)' "$TMP/widget.nc" \
    && { echo "✗ ${wf:t} mints a casberi://brief or casberi://ask link — both routes are"; \
         echo "  gone with the ask, so the tap would open nothing."; fail=1; }
done

# --- 7. a folder tap LANDS and opens; the standing chip only toggles ---------
# prd §663 (2026-09-09) overturned the §591 amendment this guard used to pin
# ("a folder tap doesn't switch what is on your screen"): a tap that changes
# nothing on screen is a two-tap navigation, and the strip is the app's tab
# bar. So the folder branch MUST reach go(to:) — but only for ANOTHER
# category's chip; the chip of the category you are standing in toggles its
# folder and moves nothing, or a re-tap would re-land you where you are.
grep -q 'if CategoryFold.isCategory(label)' "$TMP/main.nc" \
  || { echo "✗ a category chip tap no longer branches on isCategory — the folder would"; \
       echo "  never spring, and the landing (prd §663) would be a bare source switch."; fail=1; }
python3 - <<'GATE' || fail=1
import sys
src = open("Casberi/Casberi/Shell/MainSurface.swift", encoding="utf-8").read()
i = src.find("if CategoryFold.isCategory(label)")
if i < 0:
    sys.exit(0)
# BOUNDED BY THE BRANCH, NOT BY A CHARACTER COUNT (fixed 2026-09-10, caught by
# this guard's own run): it read a fixed 3400-character window, and a comment
# added to the branch pushed the line below out of it, so `find` returned -1 and
# the ordering check failed on correct code. The comment that follows the branch
# is the real end of it.
tail = src.find('// "All" and any bare source are not folders', i)
branch = src[i:tail if tail > i else i + 6000]
# The branch has TWO arms now (prd §668): standing here toggles the folder and
# returns; anywhere else LANDS first and springs the folder after the flight,
# so nothing overlaps the room's mount. Both arms must survive.
if "let standingHere = BridgeCatalog.category(forSource: filter.source) == label" not in branch:
    print("✗ the category tap no longer asks whether you are standing in it — prd §663:")
    print("  another category's chip goes there; the standing chip only toggles.")
    sys.exit(1)
if "if standingHere {" not in branch or "chrome.openFolder = opening ? .category(label) : nil" not in branch:
    print("✗ the standing chip's tap is no longer the folder's own toggle (prd §663/§668).")
    sys.exit(1)
if "go(to: label, landNow: true)" not in branch:
    print("✗ a category tap no longer LANDS in the room (prd §663).")
    sys.exit(1)
# THE SEQUENCING (prd §668, re-based by §671): the land comes first, the
# folder's spring follows it inside a generation-guarded wait — past the
# ROOM'S MOUNT since §671 (the tap lands on its own frame, so there is no
# flight to wait past), capped at the flight's length. A folder sprung in the
# same frame as the room's build is the stutter §668 fixed.
land_at = branch.find("go(to: label, landNow: true)")
spring_at = branch.find("chrome.openFolder = .category(label)")
if land_at < 0 or spring_at < 0:
    print("✗ the category tap's land or its folder spring is missing from the branch (prd §668).")
    sys.exit(1)
if land_at > spring_at:
    print("✗ the folder springs before the room is dealt (prd §668) — the spring, the card's")
    print("  flight and the room's mount would overlap again, which is the reported stutter.")
    sys.exit(1)
if "roomMounted(after: mountsBefore" not in branch or "flightGeneration == generation" not in branch:
    print("✗ the folder's spring is no longer a generation-guarded wait PAST the room's")
    print("  mount (prd §668/§671) — level with the landing, this task and the landing are")
    print("  both due, this one can run first, and the guard throws the folder away: the")
    print("  tap lands and no folder ever comes up. Measured on the simulator (§668).")
    sys.exit(1)
# §671: a tap LANDS NOW. Every tap route passes `landNow: true`; the swipe's
# `step` does not, because the finger already moved the page there.
src = open("Casberi/Casberi/Shell/MainSurface.swift").read()
if src.count("landNow: true") < 4:
    print("✗ fewer than four tap routes land on their own frame (prd §671): the category")
    print("  chip, the plain chip, a folder's venue pick and a room's own switcher all pass")
    print("  `landNow: true` to `go(to:)`.")
    sys.exit(1)
# §676: a tap CUTS. §671's departing card — a picture of the room being left,
# flown across the screen — was the "sort of scroll when you click the icons"
# the user reported for four builds running; measured at 8 frames of travel on
# a warm snapshot cache, which is why §671's own check (run on a COLD cache,
# where no picture exists) read as a clean cut.
if "cutNow(to: target)" not in src:
    print("✗ a tap no longer cuts (prd §676) — it is flying a card or a cover across the")
    print("  screen again, which is the slide reported through builds 554-557.")
    sys.exit(1)
if "DepartingCard" in src or "departNow" in src:
    print("✗ the departing card is back (prd §676).")
    sys.exit(1)
if "swipeCommit = true" not in src:
    print("✗ cutNow no longer pins the transition to .identity (prd §676) — the rooms would")
    print("  slide past each other on a tap instead of cutting.")
    sys.exit(1)
GATE

# --- 8. the inclusion pass (2026-09-06, prd §630) ------------------------------
# Every glass surface honours Reduce Transparency, through the token — so a raw
# material anywhere else is a surface the setting cannot reach.
strip_comments "Casberi/Casberi/Design/Glass.swift" > "$TMP/glass.nc"
[ "$(grep -c 'accessibilityReduceTransparency' "$TMP/glass.nc")" -ge 3 ] \
  || { echo "✗ Glass.swift no longer reads accessibilityReduceTransparency on each of"; \
       echo "  dsGlass / dsGlassProminent / dsGlassBlob — a glass surface the setting can't reach."; fail=1; }
# DSTray's glass pane and its Reduce Transparency check were deleted (prd §712):
# a tray is `surfaceSheet`, already opaque, so it has nothing to read — and it
# is no longer exempt from the raw-material check below.
grep -q 'func dsOpaqueGlass' "$TMP/glass.nc" \
  || { echo "✗ dsOpaqueGlass is gone — the opaque form of glass has no one recipe."; fail=1; }
# Comment-stripped, because two files DOCUMENT a material they no longer draw.
raw=""
for f in $(grep -rl 'Material' Casberi/Casberi Casberi/Shared --include='*.swift' 2>/dev/null \
           | grep -v 'Design/Glass.swift'); do
  strip_comments "$f" | grep -q '\.regularMaterial\|\.ultraThinMaterial\|\.thinMaterial\|\.thickMaterial' \
    && raw="$raw $f"
done
[ -z "$raw" ] \
  || { echo "✗ a raw material outside Glass.swift — route it through dsGlass so"; \
       echo "  Reduce Transparency reaches it: $raw"; fail=1; }
# Money says its direction without colour: the pill's glyph and the down line's dash.
strip_comments "Casberi/Casberi/Design/TokenChartView.swift" > "$TMP/chart.nc"
grep -q 'static func directionGlyph' "$TMP/chart.nc" && grep -q 'static func lineDash' "$TMP/chart.nc" \
  || { echo "✗ TokenChartStyle lost directionGlyph/lineDash — Differentiate Without Colour has no form."; fail=1; }
[ "$(grep -c 'accessibilityDifferentiateWithoutColor' "$TMP/chart.nc")" -ge 2 ] \
  || { echo "✗ the delta pill or the price line no longer reads Differentiate Without Colour."; fail=1; }
# The dock's four feels, each fired from the moment it names.
strip_comments "Casberi/Casberi/Design/Haptics.swift" > "$TMP/haptics.nc"
for h in snap spring fly pour; do
  grep -q "static func $h()" "$TMP/haptics.nc" \
    || { echo "✗ DSHaptic.$h is gone — the dock's grammar lost a feel."; fail=1; }
  grep -q "trigger: HapticBus.shared.$h" "$TMP/haptics.nc" \
    || { echo "✗ HapticBus.$h has no sensoryFeedback mapping — a bump into silence."; fail=1; }
done
grep -q 'DSHaptic.snap()' "$TMP/chrome.nc" \
  || { echo "✗ the fold's hysteresis crossing no longer snaps."; fail=1; }
grep -q 'DSHaptic.spring()' "$TMP/main.nc" && grep -q 'DSHaptic.fly()' "$TMP/main.nc" \
  || { echo "✗ MainSurface lost the folder's spring or the card's fly."; fail=1; }
grep -q 'DSHaptic.pour()' "Casberi/Casberi/Design/TileRain.swift" \
  || { echo "✗ the rain no longer pours in the hand."; fail=1; }
# A pointer magnifies the strip; a trackpad turns the page.
grep -q 'onContinuousHover' "$TMP/chips.nc" && grep -q 'guard let x = hoverX else { return 1 }' "$TMP/chips.nc" \
  || { echo "✗ the strip's hover no longer feeds the magnification wave — the Mac dock read is gone."; fail=1; }
strip_comments "Casberi/Casberi/Shell/PageSwipeCatcher.swift" > "$TMP/pager.nc"
grep -q 'allowedScrollTypesMask = .continuous' "$TMP/pager.nc" \
  || { echo "✗ the pager's pan no longer accepts trackpad scrolls."; fail=1; }
grep -q 'guard !touchDriven' "$TMP/pager.nc" \
  || { echo "✗ the pager's scroll-event path lost its touchDriven guard — a finger's move"; \
       echo "  would arrive twice (touches override + target-action)."; fail=1; }
# No coach capsule for the dock (user, 2026-09-06: "we don't need that coach
# tip about the bar, apple would never have that") — a tip above the dock is
# the chrome explaining itself, which the Mac dock never does.
grep -q 'DockCoach' "$TMP/root.nc" \
  && { echo "✗ RootShell mounts a dock coach again — ruled out 2026-09-06 (prd §630)."; fail=1; }

# --- 9. a pushed screen leaves the seat's column clear (2026-09-19) ---------
# The seat survives into every pushed screen ON PURPOSE (prd §767: it is the
# back door there) and is hosted on `RootShell`'s ZStack, OUTSIDE the stack's
# safe area — while the only thing that reserves room for it, `bandInset`, is a
# `.safeAreaInset` applied INSIDE the stack, which a push covers. So a pushed
# screen reserves nothing and its last row comes to rest under the seat's
# glass. Reported on a bridge's account page, where that row is `Disconnect`
# (user, iOS 27 / iPhone 17 Pro Max: "the back button is directly over
# disconnect for me… I'm afraid I'll accidentally disconnect").
#
# Nothing else can see it: it builds, every screen paints, and the screen sweep
# photographs a page that is entirely correct apart from the 66 points the seat
# stands in. Three screens had already noticed and each spelled its own
# clearance by hand, which is exactly how a rule stays invisible: three right,
# the rest wrong, and nothing naming the difference.
strip_comments "$DOCK" > "$TMP/dock.nc"
grep -q 'static var seatClearance' "$TMP/dock.nc" \
  || { echo "✗ DSDock.seatClearance is gone — nothing states what a pushed screen owes the"; \
       echo "  seat, and its last row comes to rest under the back door (2026-09-19)."; fail=1; }
awk '/static var seatClearance/,/^    }/' "$TMP/dock.nc" > "$TMP/clearance.nc"
# Every grep below reads a FILE, never a pipe. `cmd | grep -q X` lets grep
# close the pipe the moment it matches, and under `pipefail` that SIGPIPE
# becomes the pipeline's own status — the size-dependent race
# `logic-selftests.yml` records against its own summary line: green on a small
# input, red on a large one.
grep -q 'agentSize(minimized: false)' "$TMP/clearance.nc" \
  && grep -q 'agentBottomInset(minimized: false)' "$TMP/clearance.nc" \
  || { echo "✗ DSDock.seatClearance no longer DERIVES from the seat — a hand-kept number"; \
       echo "  drifts the moment agentSize moves, as it already did once (44 → 46)."; fail=1; }
grep -q 'fold' "$TMP/clearance.nc" \
  && { echo "✗ DSDock.seatClearance follows the fold — it is a scroll view's bottom content"; \
       echo "  inset, so a height that tracks the fold re-insets it on every scroll tick:"; \
       echo "  the bouncing screen prd §674 fixed."; fail=1; }
grep -qF 'dsSeatClearance(!node.isContacts || !ContactsPage.ownsFoot(route))' "$TMP/main.nc" \
  || { echo "✗ MainSurface's pushed-screen resolver no longer leaves the seat's column clear"; \
       echo "  (DSDock.seatClearance) — every pushed screen ends its last row under the"; \
       echo "  back door again, Disconnect included."; fail=1; }
# ON THE RESOLVER, not on a screen: the line has to sit inside the block that
# resolves every push, beside the two modifiers that already make the seat the
# back door. Applied to one screen instead, it is the hand-kept clearance this
# check exists to retire.
awk '/navigationDestination\(for: HomeRoute.Node.self\)/,/^        \}/' "$TMP/main.nc" \
  > "$TMP/resolver.nc"
grep -qF 'dsSeatClearance(!node.isContacts || !ContactsPage.ownsFoot(route))' "$TMP/resolver.nc" \
  || { echo "✗ MainSurface's clearance has drifted out of the resolver that hides the top"; \
       echo "  chevron — the two are one arrangement (prd §767) and belong together, or"; \
       echo "  every screen has to remember the rule again."; fail=1; }

# --- 10. the keyboard COVERS the dock, it never lifts it (2026-09-21) -------
# prd §865, AMENDED the same day after the first run on a simulator — the
# original was written on a machine with neither Xcode nor a device, and it
# shipped a fix that compiled, passed every guard here, and changed nothing at
# all on any of the four fields it named.
#
# What the measurement showed, and what this now pins instead:
#
#   • THE SEAT NEEDS A FRAME, NOT JUST AN OPT-OUT. The cluster is a layer of
#     RootShell's `ZStack(alignment: .bottom)`. `ignoresSafeArea` on a CHILD
#     does not undo a parent whose bounds the keyboard already compressed, so
#     bottom-alignment kept placing it at the top of the keyboard. It stays put
#     only with a full-height frame beneath the opt-out.
#   • THE BAND CANNOT USE A MODIFIER AT ALL. It is the content of a
#     `.safeAreaInset(edge: .bottom)`, which both RESERVES its height and
#     POSITIONS it. Inside the content the opt-out cannot move it; at the mount
#     it strips the scroll view's keyboard inset too and the focused field's
#     baseline lands UNDER the keyboard (§865's own "edge widens", from the
#     other side — also measured). The reserved HEIGHT is what yields.
#   • SO THE FLAG IS BACK, FOR ONE HALF, WITH A FLOOR. `ShellChrome.keyboardUp`
#     is the band's and only the band's. An iPad hardware keyboard posts the
#     same notices for its ~55pt shortcut bar, so a floor is not optional:
#     without it that strip folds the dock away on every tap into a field.
strip_comments "$DOCK" > "$TMP/dock.nc"
grep -q 'func dsStaysUnderKeyboard()' "$TMP/dock.nc" \
  || { echo "✗ DSDock.dsStaysUnderKeyboard is gone — nothing states that the keyboard covers"; \
       echo "  the dock, and the seat rises onto the line being typed (prd §865)."; fail=1; }
awk '/func dsStaysUnderKeyboard\(\)/,/^    }/' "$TMP/dock.nc" > "$TMP/kbd.nc"
grep -q 'ignoresSafeArea(.keyboard, edges: .bottom)' "$TMP/kbd.nc" \
  || { echo "✗ dsStaysUnderKeyboard no longer ignores the keyboard on the BOTTOM EDGE ALONE —"; \
       echo "  a wider opt-out stops the scroll view rising too, so the field it exists to"; \
       echo "  reveal goes under the keyboard instead of under the dock (prd §865)."; fail=1; }
# THE PIN. Without it the opt-out is a no-op: measured, the shipped §865 moved
# nothing on any of its four fields.
grep -q 'frame(maxHeight: .infinity, alignment: .bottom)' "$TMP/kbd.nc" \
  || { echo "✗ dsStaysUnderKeyboard no longer pins the seat to the TRUE bottom. An opt-out"; \
       echo "  on a child does not undo a parent the keyboard already compressed, so the"; \
       echo "  seat lands on top of the keyboard again — the shipped §865 exactly (prd §865)."; fail=1; }
# THE SEAT'S HALF: exactly one caller, and it is RootShell's.
[ "$(grep -c 'dsStaysUnderKeyboard()' "$TMP/root.nc")" = "1" ] \
  || { echo "✗ RootShell's seat does not opt out of the keyboard exactly once — the face"; \
       echo "  rises onto the content while the band beside it stays (prd §865)."; fail=1; }
# NOT ON THE BAND. It is a `safeAreaInset`, where this modifier is either a
# no-op (in the content) or an inversion (at the mount). Both measured.
grep -q 'dsStaysUnderKeyboard()' "$TMP/main.nc" \
  && { echo "✗ MainSurface calls dsStaysUnderKeyboard. The band is a safeAreaInset: inside"; \
       echo "  its content the modifier cannot move it, and at its mount it strips the"; \
       echo "  scroll view's keyboard inset and drops the focused field's baseline under"; \
       echo "  the keyboard. The band collapses on keyboardUp instead (prd §865)."; fail=1; }
# A SHEET'S STEP IS THE SEAT'S OTHER MOUNT (prd §1304): the same disc in the
# same place, so it takes the same opt-out — exactly once, and on the disc in
# its OVERLAY, never on the step's content (which would stop the field rising).
STEP="Casberi/Casberi/Design/DSSheetStep.swift"
strip_comments "$STEP" > "$TMP/step.nc"
[ "$(grep -c 'dsStaysUnderKeyboard()' "$TMP/step.nc")" -le 1 ] \
  || { echo "✗ DSSheetStep opts out of the keyboard more than once (prd §865, §1304)."; fail=1; }
if grep -q 'dsStaysUnderKeyboard()' "$TMP/step.nc"; then
  awk '/\.overlay\(alignment: \.bottomLeading\)/,/^                }/' "$TMP/step.nc" \
    | grep -q 'dsStaysUnderKeyboard()' \
    || { echo "✗ DSSheetStep's keyboard opt-out is not on the back disc in its overlay —"; \
         echo "  on the step's content it stops the scroll view rising and the focused"; \
         echo "  field lands under the keyboard (prd §865, §1304)."; fail=1; }
fi
# NOWHERE ELSE.
stray=$(grep -rl 'dsStaysUnderKeyboard()' Casberi --include='*.swift' \
        | grep -v -e "$DOCK" -e "$ROOTS" -e "$STEP" || true)
[ -z "$stray" ] \
  && : || { echo "✗ dsStaysUnderKeyboard has a caller outside the seat's own files:"; \
       echo "$stray" | sed 's/^/    /'; \
       echo "  On a scroll view it stops the CONTENT rising, so the focused field lands"; \
       echo "  under the keyboard — the fix inverted, still compiling (prd §865)."; fail=1; }
# THE BAND'S HALF: the flag exists, the band reads it, and it has a floor.
grep -qE 'var keyboardUp[ :=]' "$TMP/chrome.nc" \
  || { echo "✗ ShellChrome.keyboardUp is gone — the band reserves its height under a"; \
       echo "  keyboard, so the field sits a dock's height above it (prd §865)."; fail=1; }
grep -q 'static let keyboardFloor:' "$TMP/chrome.nc" \
  || { echo "✗ ShellChrome.keyboardFloor is gone — an iPad hardware keyboard posts the same"; \
       echo "  notices for its ~55pt shortcut bar, which would fold the dock away on every"; \
       echo "  tap into a field (prd §865)."; fail=1; }
grep -q 'if !chrome.keyboardUp { bandInset }' "$TMP/main.nc" \
  || { echo "✗ MainSurface's band is not gated on keyboardUp AT ITS MOUNT — it keeps reserving its height"; \
       echo "  — the .safeAreaInset line is what reserves the height, so the gate has to"; \
       echo "  be there. Otherwise the band keeps reserving under a keyboard, which is the"; \
       echo "  gap §865 was warned about (prd §865)."; fail=1; }
grep -q 'ShellChrome.keyboardFloor' "$TMP/main.nc" \
  || { echo "✗ MainSurface writes keyboardUp without the height floor — an iPad shortcut"; \
       echo "  bar then counts as a keyboard and folds the dock away (prd §865)."; fail=1; }
# THE SEAT DOES NOT USE THE FLAG. It is structural, and a flag there would need
# a re-show on every screen change — the failure ShellChrome.scrolling has been
# fixed for twice.
grep -q 'keyboardUp' "$TMP/root.nc" \
  && { echo "✗ RootShell's seat drives itself off the keyboard flag. The seat's half is"; \
       echo "  structural (dsStaysUnderKeyboard); a flag there needs a re-show on every"; \
       echo "  screen change, which is how ShellChrome.scrolling stuck twice (prd §865)."; fail=1; }


# --- 11. THE RAIL LAYOUT DRAWS ONE FACE, AND ACCOUNTS HAS A PANE (prd §875, §876) --
# The seat on the rail layout is only Back: mounted when something is pushed or
# when there is no rail, never beside the rail's own face.
grep -q 'padShell.railInset == 0 || !sceneState.route.path.isEmpty' "$TMP/root.nc" \
  || { echo "✗ RootShell mounts the dock seat at rest beside the rail's face — two"; \
       echo "  Accounts faces in one frame (prd §875)."; fail=1; }
strip_comments "Casberi/Casberi/Shell/HomeRoute.swift" > "$TMP/route.nc"
# Every push goes through `place`, or one caller skips the pane.
[ "$(grep -c 'path.append(' "$TMP/route.nc")" -eq 1 ] \
  || { echo "✗ HomeRoute appends to path outside place(_:) — that push skips the"; \
       echo "  Accounts pane (prd §876)."; fail=1; }
# The catalogue is Sources' Apps (prd §1234); a row there opens an account
# page through `openAccount`, which replaces the pane's page itself.
strip_comments "Casberi/Casberi/Screens/SettingsHome.swift" > "$TMP/apps.nc"
grep -q 'route.openAccount(' "$TMP/apps.nc" \
  || { echo "✗ an Accounts row no longer REPLACES the pane's page — rows would stack"; \
       echo "  pages behind each other (prd §876)."; fail=1; }
# Every SettingsPage case is opened by a row, or it is a page nothing reaches.
strip_comments "Casberi/Casberi/Screens/AccountScreen.swift" > "$TMP/settings.nc"
# Feed order left Settings for the Feed's Reorder tile (prd §1345).
# Diagnostics is deleted (prd §1450), so no row opens it.
for page in data notifications language; do
  grep -q "open(.$page)" "$TMP/settings.nc" \
    || { echo "✗ no Settings row opens .$page through open(_:sheet:) — on the Mac it"; \
         echo "  would still raise a sheet over the pane (prd §876)."; fail=1; }
done


# --- 12. THE SWIPE SLIDES ON THE PAGE'S OWN GROUND, AND THE COVER DRAWS NO GROUND (prd §1207 item 3, amending §898, §898c, §898e) --
# The ground under a room swipe is the shell's own coat — the crown's
# #1a1a1a under the dark card, black under the light one, flat (`SwipeGround`,
# `DS.swipeTable`) — lit on the turn's ramp and gone at rest; the cover is
# the next room's bare mark and name in white ink and paints
# nothing behind them. Drifts a build cannot see: the ground mounted inside
# the pager (it stops at the status bar and the band — "you have black in
# the background still"); the cover painting a page or a picture again,
# which hides the table; a snapshot capture coming back for a reader that no
# longer exists (§723); the table sliding back to a hue or a grey (§542);
# the frosted sheet §898c deleted coming back with its per-size render.
grep -q 'SwipeGround()' "$TMP/main.nc" \
  || { echo "✗ the shell's coat no longer mounts SwipeGround — the swipe is dealt on"; \
       echo "  the page colour again (prd §898)."; fail=1; }
grep -q 'DS.themedPage.opacity(min(1, abs(chrome.pageDragProgress)' "$TMP/main.nc" \
  || { echo "✗ SwipeGround is off the turn's ramp — the table and the card would disagree"; \
       echo "  about when a turn is a turn (§648's cause, again)."; fail=1; }
awk '/^private struct PagerCover/,/^}/' "$TMP/main.nc" > "$TMP/cover.nc"
[ -s "$TMP/cover.nc" ] \
  || { echo "✗ PagerCover is gone or renamed — the swipe no longer names its destination."; fail=1; }
grep -qE 'dsPageBackground|RoomSnapshots|Image\(uiImage|themedPage|clipShape' "$TMP/cover.nc" \
  && { echo "✗ PagerCover paints a ground, a picture or a card again — over the table"; \
       echo "  that is a black rectangle sliding in (prd §898)."; fail=1; }
grep -q 'DS.headInk' "$TMP/cover.nc" \
  || { echo "✗ the cover's word is not the title's ink — the next page arriving names"; \
       echo "  itself as its title will (prd §1207 items 2, 3)."; fail=1; }
grep -q 'drawHierarchy' "$TMP/main.nc" \
  && { echo "✗ a window snapshot is back in MainSurface — nothing reads one since §898."; fail=1; }
awk '/^private struct SwipeGround/,/^}/' "$TMP/main.nc" > "$TMP/ground-view.nc"
grep -qE 'BrandSheet|\.task\(|Image\(uiImage|GeometryReader' "$TMP/ground-view.nc" \
  && { echo "✗ SwipeGround renders a sheet again — the table is the other page, flat, a"; \
       echo "  colour and a ramp and nothing else (prd §898c)."; fail=1; }
[ ! -f "Casberi/Casberi/Design/BrandSheet.swift" ] \
  || { echo "✗ BrandSheet.swift is back — §898c deleted the frosted sheet with the pink"; \
       echo "  it was lit for (§723)."; fail=1; }
strip_comments "Casberi/Casberi/Design/DesignTokens.swift" > "$TMP/tokens.nc"
grep -q 'swipeTable' "$TMP/tokens.nc" \
  && { echo "✗ DS.swipeTable is back — the dealt card and its table are retired by prd"; \
       echo "  §1207 item 3; a token nothing reads is a deleted feature's model."; fail=1; }
[ ! -f "Casberi/Casberi/Shell/RoomSnapshots.swift" ] \
  || { echo "✗ RoomSnapshots.swift is back — a store with no reader (prd §723, §898)."; fail=1; }

# --- 13. AN APP'S SETTINGS OPEN FROM APPS, NO ROOM DRAWS A SLIDERS DISC, AND A
# TRAY MARK HAS NO HOLD (prd §1050f, amending §1033) ---------------------------
# §1033 put a sliders disc beside each room's name; once rooms merged, the disc
# no longer named one app, and the user ruled one door: a connected row in
# Apps opens that app's account page. A hold on a tray mark stays deleted.
strip_comments "Casberi/Casberi/Shell/LibrarySearch.swift" > "$TMP/tray.nc"
strip_comments "Casberi/Casberi/Screens/SettingsHome.swift" > "$TMP/apps.nc"
[ ! -f "Casberi/Casberi/Shell/RoomAccountDoor.swift" ] \
  && ! grep -q 'RoomAccountDoor' Casberi/Casberi/Screens/FeedScreen*.swift \
  || { echo "✗ a room draws a sliders disc again — settings open from Apps (prd §1050f)."; fail=1; }
# Pushed beside Sources since §1321 item 2 (`pushBridge`); either call opens it.
grep -Eq 'route\.(openAccount|pushBridge)\(BridgeRouter\.destination\(forID:' "$TMP/apps.nc" \
  || { echo "✗ a connected row in Apps no longer opens its account page (prd §1050f)."; fail=1; }
# §1159 amended this: an app's icon in a tray row holds Open, then Settings,
# its account page through the one call Settings' row makes. Any other hold in
# the tray is still §1033's deleted one.
if grep -q '\.contextMenu' "$TMP/tray.nc"; then
  grep -q 'accountPage(BridgeRouter.destination(forID:' "$TMP/tray.nc" \
    && grep -q 'route.openAccount(dest)' "$TMP/tray.nc" \
    || { echo "✗ a tray mark holds something other than §1159's Open · Settings — §1033 deleted it."; fail=1; }
  [ "$(grep -c '\.contextMenu' "$TMP/tray.nc")" -le 1 ] \
    || { echo "✗ the tray holds more than one menu — only an app's icon takes §1159's."; fail=1; }
fi

if [ $fail -eq 0 ]; then
  echo "✓ dock self-test"
else
  exit 1
fi
