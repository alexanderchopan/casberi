#!/bin/zsh
# helios-build.sh — rebuild Vendor/HeliosKit/helios.xcframework.zip: Ethereum
# chain verification for Your account (a16z/helios, an Ethereum light client).
#
# Takes Helios at the pinned commit, applies Vendor/HeliosKit/patches/*.patch
# in order (the two upstream consensus-core fixes, #871 and #872, and
# Casberi's: per-session proxies so the beacon host is read over Tor, four
# proofs at once with a second node for a slow one, no hickory-dns, no OpenSSL), builds the C interface
# in Vendor/HeliosKit/rust for the device and the arm64 simulator, and wraps
# both as a LIBRARY xcframework (linked, never embedded), as
# tor-repackage.sh does for Tor.
#
# Needs rustup (Homebrew) with toolchain $TOOLCHAIN and the two iOS targets;
# the first run installs them. ~4 min a slice on an M-series Mac. The work
# folder is a cache in ~/Library/Caches (never /tmp: a restart empties it).
# Re-run to check the vendored zip came from this source, or to move Helios:
# change REV, refresh the patches, run, commit the zip and the Cargo.lock.
set -euo pipefail
cd "$(dirname "$0")/.."
CHECK=0; [[ "${1:-}" == --check ]] && CHECK=1
# --check: compare the rebuilt libraries with the vendored zip's, byte for
# byte, and leave the vendored zip alone (best-wallet spec I, 2026-12-09).
compare_libs() { # rebuilt-xcframework-dir vendored-zip name
  local fresh=$1 zip=$2 name=$3 old bad=0
  old=$(mktemp -d "${TMPDIR:-/tmp}/libcheck.XXXXXX")
  unzip -q "$zip" -d "$old"
  for slice in "$fresh"/*/; do
    local s=$(basename "$slice")
    # The same code, byte for byte but each object's tool-version stamp
    # (`lib-compare.py` says why).
    if [[ -f "$old/${fresh:t}/$s/$name" ]] && python3 scripts/lib-compare.py "$fresh/$s/$name" "$old/${fresh:t}/$s/$name" >/dev/null; then
      echo "  same $s/$name"
    else echo "  ✗ differs $s/$name"; bad=1; fi
  done
  rm -rf "$old"
  return $bad
}
ROOT="$PWD"
REV="77a88ee29cae45c9fdc7d9c776b58cb2fd78f8b5"   # 0.12.1, 2026-11-25
VERSION="0.12.1"
TOOLCHAIN="1.94.0"                                # Helios's rust-toolchain.toml
KIT="$ROOT/Vendor/HeliosKit"
OUT="$KIT/helios.xcframework.zip"
WORK="$HOME/Library/Caches/casberi-helios"

echo "helios-build: $VERSION ($REV)"
command -v rustup >/dev/null || { echo "✗ rustup not found (brew install rustup)"; exit 1; }
rustup toolchain install "$TOOLCHAIN" --profile minimal >/dev/null 2>&1 || true
rustup target add --toolchain "$TOOLCHAIN" aarch64-apple-ios aarch64-apple-ios-sim >/dev/null
BIN="$(dirname "$(rustup which --toolchain "$TOOLCHAIN" cargo)")"
export PATH="$BIN:$PATH"

mkdir -p "$WORK"
if [[ ! -d "$WORK/helios/.git" ]]; then
  git clone -q https://github.com/a16z/helios.git "$WORK/helios"
fi
git -C "$WORK/helios" fetch -q origin "$REV" 2>/dev/null || git -C "$WORK/helios" fetch -q origin
git -C "$WORK/helios" checkout -q -f "$REV"
git -C "$WORK/helios" clean -qfdx -e target
for p in "$KIT"/patches/*.patch; do
  git -C "$WORK/helios" apply "$p" || { echo "✗ $(basename "$p") does not apply"; exit 1; }
  echo "  patch $(basename "$p")"
done

rsync -a --delete --exclude target "$KIT/rust/" "$WORK/wrapper/"
# The lock is committed; the first run seeds it from Helios's own, so every
# crate is the version Helios was released and tested with.
LOCKED=(--locked)
if [[ ! -f "$KIT/rust/Cargo.lock" ]]; then
  cp "$WORK/helios/Cargo.lock" "$WORK/wrapper/Cargo.lock"
  LOCKED=()
fi
export HELIOS_VERSION="$VERSION"
export IPHONEOS_DEPLOYMENT_TARGET="18.0"
for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  echo "  build $target"
  (cd "$WORK/wrapper" && cargo build -q --release "${LOCKED[@]}" --target "$target")
done
(( CHECK )) || cp "$WORK/wrapper/Cargo.lock" "$KIT/rust/Cargo.lock"

STAGE=$(mktemp -d "$WORK/stage.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/ios" "$STAGE/sim"
cp "$WORK/wrapper/target/aarch64-apple-ios/release/libcasberi_helios.a" "$STAGE/ios/libhelios.a"
cp "$WORK/wrapper/target/aarch64-apple-ios-sim/release/libcasberi_helios.a" "$STAGE/sim/libhelios.a"
# NOT stripped: `strip`, even `-S`, rewrites aws-lc's hand-written assembly
# objects (s2n-bignum) so their relocations point at no section, and the
# app's link fails ("address not in any section", measured 2026-12-06). The
# release profile builds without debug info, and the app's link strips.
xcodebuild -create-xcframework \
  -library "$STAGE/ios/libhelios.a" -library "$STAGE/sim/libhelios.a" \
  -output "$STAGE/helios.xcframework" >/dev/null
if (( CHECK )); then
  compare_libs "$STAGE/helios.xcframework" "$OUT" libhelios.a && echo "✓ helios: the vendored zip is the pinned commit and patches, rebuilt" || { echo "✗ helios: the vendored zip is not what the pinned source rebuilds to"; exit 1; }
  exit 0
fi
(cd "$STAGE" && zip -qry -X helios.xcframework.zip helios.xcframework)
mv "$STAGE/helios.xcframework.zip" "$OUT"
echo "  ok   $OUT ($(du -h "$OUT" | cut -f1))"
