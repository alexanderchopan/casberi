#!/bin/zsh
# Builds website/claim/claim.js from tools/claim-page/claim.js: the page's own
# logic and the parts of viem it uses, in one file served from casberi.app
# itself (no CDN). viem comes from the privacy-pools engine's node_modules,
# pinned by its package-lock. Not minified, so the served file can be read.
# Then writes the bundle's SHA-384 into claim.html's integrity attribute.
set -euo pipefail
cd "$(dirname "$0")/../.."
ENGINE=tools/privacy-pools-engine
NODE_PATH="$PWD/$ENGINE/node_modules" "$ENGINE/node_modules/.bin/esbuild" tools/claim-page/claim.js \
  --bundle --format=iife --platform=browser --target=es2020 --legal-comments=eof \
  --outfile=website/claim/claim.js --log-level=warning
sri="sha384-$(openssl dgst -sha384 -binary website/claim/claim.js | openssl base64 -A)"
perl -pi -e "s|integrity=\"sha384-[^\"]*\"|integrity=\"$sri\"|" website/claim.html
print "✓ website/claim/claim.js $(wc -c < website/claim/claim.js | tr -d ' ') bytes · $sri"
