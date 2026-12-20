# tebako-packages/metanorma

Feedstock for **metanorma** — the flagship `kind: app` payload of the
`tebako-packages` org (a runtime-required ruby application) and the org's
CI dogfood: its payload declares a spec-30 runtime edge on
[`openjdk`](https://github.com/tebako-packages/openjdk) (`engine: java` —
the mn2pdf PDF leg spawns the JVM from the store, never a host-PATH
lookup) and a spec-32 executable edge on `xml2rfc`, so installing it
exercises the full dispatch chain. Figure conversion (SVG→EMF, EPS→SVG)
runs in-process through vectory's pure-Ruby emfsvg/postsvg converters —
no external graphics binary.

- Upstream: [metanorma-cli](https://github.com/metanorma/metanorma-cli) 1.17.0 (RubyGems)
- Payload: `metanorma-1.17.0-<asset-platform>.tfs` (LimniFS image, per-triplet;
  legs: `aarch64-macos`, `x86_64-macos`, `x86_64-linux-gnu`,
  `aarch64-linux-gnu`, `x86_64-linux-musl`, `aarch64-linux-musl`,
  `x86_64-windows-ucrt`)
- Registry: `tfs:github:tebako-packages/metanorma` (see `tpkg-registry.yaml`)

## Layout

- `Tebakofile` — upstream, runtime, resolution pins, feedstock deps, platforms
- `manifests/payload.yaml` — the spec 03 payload manifest (filled at build)
- `tpkg-registry.yaml` — this feedstock's registry (pinned at release)
- `closure/1.17.0-<triplet>.txt` — the pinned, sha256-verified gem set
  (all seven triplets, both ruby lines)
- `tools/` — `build` (stage → image → manifest), `boot_smoke`,
  `smoke_verdict` (the windows leg's pinned exec verdict),
  `check_runtime_gems.rb` (the closure/runtime default+bundled gem
  duplicate-version gate), `check_closure.rb` (the closure exclusion
  guard), `stage_native_manual.rb` (windows native builds),
  `vendor_siblings.rb` (windows: vendored DLL siblings — zlib1.dll next to
  the payload's libpng16.dll, spec 22 §2.1's importer-dir rule), `resolve_closure` +
  `gen_closure` (re-resolve a new upstream version)
- `fixtures/` — the dogfood document (one figure through the vectory SVG→EMF path)
- `docs/build-notes.md` — dep-tree findings, what ran, what's deferred

## Why triplet-bound

metanorma's closure (268 gems) contains native extensions: nokogiri, ffi,
libpng, parsanol, sqlite3 (precompiled per platform) and brotli, ox, oga (+ ruby-ll),
psych, websocket-driver (compiled per triplet during the build). The payload ships
per-triplet and per ruby ABI line: the bare `1.17.0` entry rides ruby 4.0
(`~> 4.0.0`), and the conservative `1.17.0-ruby3.3` flavor rides ruby 3.3
(`~> 3.3.0`) — an ABI line, not a pure-ruby range. Details: `docs/build-notes.md`.

## Using

```console
$ tebako add-registry tfs:github:tebako-packages/index
$ tebako install metanorma@1.17.0    # pulls the ruby runtime + the java/python spawn edges
$ metanorma --version                 # via the shim layer
```

## The dogfood

`.github/workflows/dogfood.yml` is the roadmap-32 proof: a bare runner
installs the tebako CLI from the tebako-rs release, installs this payload
through the index, compiles a document whose figure converts through
vectory's in-process SVG→EMF path, and asserts the PDF's magic bytes —
plus a tight-jail variant. Gated until tebako-rs v0.1.0 ships (see the
workflow header).
