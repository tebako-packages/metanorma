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

# rake: google-protobuf 4.36.2 runtime-depends on rake ~> 13.3, so the
# closure must carry >= 13.3 — the ruby 3.3 line's bundled copy (13.1.0)
# cannot satisfy it (Gem::MissingSpecVersionError at activation, metanorma
# press run 50647483372). Pin the minimal satisfying 13.3.1 for BOTH
# lines: the 4.0 line's bundled copy is also 13.3.1 (exact match, no
# duplicate — the #237 warning class); the 3.3 line keeps one documented
# higher-version shadow, allowlisted with constraint evidence in
# tools/check_runtime_gems.rb (#245) until google-protobuf drops the rake
# dependency or the 3.3 runtime line bundles a newer rake.
gem "rake", "13.3.1"
