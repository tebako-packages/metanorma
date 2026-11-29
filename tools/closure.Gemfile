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

# rouge 5.x demands strscan ~> 3.1; the 3.3 line's runtime default is
# strscan 3.0.9 (4.0 bundles 3.1.x), and the closure files are shared
# byte-identical across lines — so 5.x is uninstallable on 3.3 (the 1.18.8
# monitor legs: 'Unable to activate rouge-5.1.0, strscan-3.0.9 conflicts
# with strscan (~> 3.1)'). No 1.18.8 edge floors rouge past 4.7.0 (the
# 1.18.7 line's version); pin there, both lines, parity. Mirrors the
# liquid pin's class (docs/build-notes.md § resolution policy).
gem "rouge", "4.7.0"

gem "ukiryu"   # inactive-but-declared; its git ~> 3.0 pin is also WHY the
               # published 3.3 closure ships git 3.1.1 — parity, not drift
