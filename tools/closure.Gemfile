# The closure resolution Gemfile — the ONE template both resolution paths
# render from: tools/resolve_closure (the maintainer's manual regen) and
# .github/workflows/release-monitor.yml (the automated roll's regen). The
# __VERSION__ placeholder is substituted by the caller (never edited in
# place — SSOT, spec 00 §10).
source "https://rubygems.org"

gem "metanorma-cli", "__VERSION__"

# Manifest-contract roots (the closure serves the manifest's declared
# commands): the current metanorma-cli graph no longer reaches these
# gems, but manifests/payload.yaml declares their commands — root them
# explicitly so declared providers never silently drop out of a fresh
# resolution (the 4.0-line fresh resolution dropped both;
# tools/build's declaration-drift guard caught them).
gem "lutaml-xsd"

# rouge rides ~> 5.0 (owner ruling 2026-12-05): metanorma-cli 1.19.0's
# isodoc (>= 3.7.37) requires it, so the 4.7.0 pin no longer resolves.
# 5.x demands strscan ~> 3.1 while the 3.3 line's runtime default is 3.0.9,
# so strscan 3.1.x ships on every leg — the windows leg builds it in its
# manual native pass (docs/build-notes.md § resolution policy).
gem "rouge", "~> 5.0"

gem "ukiryu"   # inactive-but-declared; its git ~> 3.0 pin is also WHY the
               # published 3.3 closure ships git 3.1.1 — parity, not drift
