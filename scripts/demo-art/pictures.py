"""Every picture the furnished demo shows, one row per subject.

`key` is the asset: `sample-pic-<key>` unless `asset` names another (the Photos
room's screenshots keep `sample-screenshot-N`, because their `sourceRef` is
`sample:demo-shot-N` and the sheet resolves the picture from the ref).
`size` is CSS pixels, `scale` the device scale factor. `subject` is what the
picture shows — it is the brief the family module draws from, and it has to
agree with the row in `DemoSeedAll.swift` that names the key.

Families:
  ui          — screens and documents: phone screenshots, drawings, figures
  cover       — made editorial images: thumbnails, article heads, bookmark and page covers
  sleeve      — made square/capsule art: albums, podcast episodes, game headers
  scene_home  — drawn photographs of food, rooms, objects and craft
  scene_out   — drawn photographs of places, streets, weather and moments
  mark        — made app icons for the demo's own apps (Privy's app wallets)
"""

PHONE = (390, 844)
P = []


def pic(key, family, size, subject, scale=1, asset=None):
    row = {"key": key, "family": family, "size": size, "subject": subject, "scale": scale}
    if asset:
        row["asset"] = asset
    P.append(row)


# ── The DEBUG dev seed's screenshots (DemoCorpus) ───────────────────────
# The DEBUG dev seed's four shots (DemoCorpus) — drawn, like everything else
# here, rather than the four stock football photographs they used to be.
pic("shot-1", "scene_out", (800, 600), "Wordless camera photo for 'Saturday's match — our view': the view from high stadium seats down to a green pitch, crowd in the stand opposite, floodlights", asset="sample-screenshot-1")
pic("shot-2", "scene_out", (800, 600), "Wordless camera photo for 'Sunday five-a-side': a small fenced artificial pitch in the morning, a ball, two small goals, bags by the fence", asset="sample-screenshot-2")
pic("shot-3", "scene_out", (800, 600), "Wordless camera photo for 'Watch party — Sunday's final': a living room from behind a sofa, friends' silhouettes, a big glowing TV showing a pitch, scarves", asset="sample-screenshot-3")
pic("shot-4", "scene_out", (800, 600), "Wordless camera photo for 'Match day — from Dani's story': fans in scarves walking toward a stadium at dusk along a street, flags", asset="sample-screenshot-4")

# ── Privy: the demo's app wallets (DemoSeedAll, prd §1338) ─────────────────
# Made-up apps, so their marks are drawn, never a real product's logo.
for slug, name in (("tidepool", "Tidepool"), ("lantern", "Lantern"), ("kitebox", "Kitebox"),
                   ("mossline", "Mossline"), ("pebble-arcade", "Pebble Arcade"), ("sundial", "Sundial")):
    pic(f"privy-{slug}", "mark", (180, 180), f"App icon for the made-up app {name}: a rounded square in its colours, one motif, no words", scale=1)

PICTURES = P

# The keys must be unique — the whole point of this table.
_seen = set()
for _p in P:
    assert _p["key"] not in _seen, f"duplicate key {_p['key']}"
    _seen.add(_p["key"])
