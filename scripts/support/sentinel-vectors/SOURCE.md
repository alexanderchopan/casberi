# Safenet sentinel test vectors

`specs/` is copied unmodified from
https://github.com/safe-research/sentinel-test-vectors at commit
`1e4b594228b55279717dcf3715c75883584a3d43` (2026-09-03), Apache 2.0 (`LICENSE`).

29 Safe transactions, each with the verdict a Safenet sentinel must give
(`secure`, or `insecure` with the Charter rule it breaks). Read by
`scripts/safe-vectors-selftest.sh`, which holds Casberi's Safe sign-block
reader to them; `expected.tsv` is Casberi's own reading of each, pinned.

To take a newer set: replace `specs/`, update the commit above, run
`scripts/safe-vectors-selftest.sh --print` and review the diff of
`expected.tsv` line by line before keeping it.
