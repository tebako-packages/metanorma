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

# fontist: metanorma 2.5.39+ guards its font request on
# Fontist::Manifest::FONT_OPTIONS, which fontist introduced in 3.0.29 —
# without a floor the resolver holds the old line (3.0.11) and the boot
# dies on the uninitialized constant (packed-metanorma press run
# 47794407483, aarch64-linux-gnu, 2026-12-07). The owner's bump ruling
# (2026-12-07) raises it to 3.0.47: 3.0.11 cannot match the Google
# variable font's family (Fira Code Light vs "Fira Code"), and a font
# installed during a run was invisible to the same run's lookup
# (metanorma#821). 3.0.47 needs git ~> 6.0, so the ukiryu root leaves
# with the owner's removal ruling — it was an active:false manifest
# command whose only graph effect was pinning git to the 3.x line.
gem "fontist", "~> 3.0.47"

# rake: pinned to the ruby line's own bundled version (4.0 bundles
# 13.3.1, 3.3 bundles 13.1.0) so the payload never shows a second
# version of a gem the runtime already carries — Gem::Specification.reset
# warns per duplicated gem, and rake was the one users saw on every
# `metanorma version` (tebako-packages/metanorma#237).
gem "rake", RUBY_VERSION.start_with?("4.") ? "13.3.1" : "13.1.0"
