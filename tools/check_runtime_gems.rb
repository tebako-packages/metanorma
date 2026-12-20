#!/usr/bin/env ruby
# frozen_string_literal: true

# tools/check_runtime_gems.rb <closure-file> [runtime-gems-file] — the
# closure/runtime duplicate-version gate (tebako-packages/metanorma#245).
# tools/build runs it inside the line's runtime ruby during the payload
# check pass (the declaration-drift guard's neighbourhood): for every gem
# in the resolved closure it compares the version against the runtime's
# own default + bundled gem set (Gem::Specification.default_stubs + the
# stubs in Gem.default_dir) and FAILS the build when a closure gem
# duplicates a runtime gem at a DIFFERENT version. That is the #237 class:
# two visible versions of one gem make rubygems list the gem's dependency
# on every Gem::Specification.reset (the WARN users see on every
# `metanorma version`).
#
# The remedy is always the #241 shape — pin the closure gem to the
# runtime's version in tools/closure.Gemfile, then re-lock (e.g. rake
# 13.3.1, shared by both lines — google-protobuf needs ~> 13.3). The
# failure names it per gem.
#
# The runtime gem list comes from the live runtime when no second argument
# is given (the tools/build invocation); tests and fixtures pass a
# pre-dumped "<name> <version>" list instead.
#
# Intentional higher-version shadows are exempted ONLY by the explicit,
# documented SHADOW_ALLOWLIST below; each entry carries its constraint
# evidence, applies only when the closure version is HIGHER than the
# runtime's (a closure gem below the runtime copy still fails), and the
# OK line names every allowlisted shadow it exercised — nothing is silently
# exempt. Adding an entry requires evidence that the closure's constraint
# cannot be satisfied by the runtime's copy (docs/build-notes.md §18).
#
# Exit: 0 when no non-allowlisted duplicate mismatches (one OK line on
# stdout); 1 with the named error on stderr when one does.

require "rubygems" # Gem::Version / Gem::Specification — every ruby carries it

module RuntimeGemGuard
  class Error < StandardError; end

  # Closure rows are "<name>-<version>[-<platform>] <sha256>"; the parser
  # sees the first token only. The greedy name group keeps iso-639 and
  # rake-compiler-dock intact (splitting at the last hyphen before a digit
  # version), and the platform suffix is the rubygems triplet spelling.
  ROW = /\A(.+)-(\d+(?:\.[0-9A-Za-z]+)*)((?:-(?:aarch64|x86_64|x64|arm64|arm|universal|java|i[3-6]86)-[a-z0-9_-]+)?)\z/.freeze

  AllowedShadow = Struct.new(:name, :closure_version, :runtime_version, :reason,
                             keyword_init: true)

  # The minimal, documented allowlist of intentional higher-version
  # shadows in the current closure graph (tebako-packages/metanorma#245).
  # Every entry is a gem the closure must carry ABOVE the runtime's own
  # default/bundled copy because a closure edge's requirement exceeds (or
  # the resolver floats past) the runtime's version — the evidence is the
  # requiring edge from the rendered tools/closure.Gemfile lock, matching
  # tools/gen_closure's SKIP_DEFAULTS reasoning and docs/build-notes §9.
  # Not an exemption for stale pins: an entry may pin the one allowed closure
  # version (rake 13.3.1 — google-protobuf's ~> 13.3 leaves no lower
  # satisfying choice on the 3.3 line), and an allowlisted gem whose closure
  # version drops BELOW the runtime version still fails.
  SHADOW_ALLOWLIST = {
    "base64" => "down ~> 0.3 / relaton ~> 0.3 / omnizip ~> 0.3.0 exceed the 3.3-line default 0.2.0 (closure 0.3.0)",
    "benchmark" => "ea ~> 0.5 exceeds the 3.3-line default 0.3.0 (closure 0.5.0)",
    "csv" => "relaton ~> 3.3 / table_tennis ~> 3.3 exceed the 3.3-line default 3.2.8 and the 4.0-line default 3.3.5 (closure 3.3.7)",
    "logger" => "bibtex-ruby ~> 1.7 exceeds the 3.3-line default 1.6.0 (closure 1.7.0)",
    "net-http" => "faraday-net_http ~> 0.5 exceeds the 3.3-line default 0.4.1; the resolver floats to 0.10.0 above the 4.0-line 0.9.1",
    "net-protocol" => "net-http 0.10.0 requires >= 0.3.0 while both runtime lines carry 0.2.2 (closure 0.4.0)",
    "rexml" => "json-ld ~> 3.2 / omnizip ~> 3.4.5 require above the runtime defaults 3.4.4 (closure 3.4.6)",
    "strscan" => "rouge 5 ~> 3.1 / liquid >= 3.1.1 exceed the 3.3-line default 3.0.9 (4.0 default 3.1.6; closure 3.1.8)",
    "uri" => "net-http requires uri >= 0.11.1; the resolver floats above the runtime defaults 1.1.1 (4.0) / 0.13.3 (3.3) (closure 1.1.2)",
    "rake" => {
      "reason" => "google-protobuf 4.36.2 requires rake ~> 13.3; the 3.3-line runtime bundles 13.1.0, so the closure carries the minimal satisfying 13.3.1 (the 4.0-line runtime bundles 13.3.1, where it matches)",
      "closure_version" => "13.3.1"
    }
  }.freeze

  def self.version(str)
    Gem::Version.new(str)
  rescue ArgumentError => e
    raise Error, "malformed version #{str.inspect}: #{e.message}"
  end

  # rows: bare "<name>-<version>[-<platform>]" strings (see rows_from_text).
  def self.rows_from_text(text)
    text.lines.map(&:strip)
        .reject { |l| l.empty? || l.start_with?("#") }
        .map { |l| l.split(/\s+/).first }
  end

  # Returns { name => version }. Fails closed on a row the grammar cannot
  # read and on two different versions of one closure gem.
  def self.parse_rows(rows)
    gems = {}
    rows.each do |row|
      m = ROW.match(row) or raise Error, "unparseable closure row: #{row.inspect}"
      name = m[1]
      ver = m[2]
      if gems.key?(name) && gems[name] != ver
        raise Error,
              "closure carries two versions of #{name}: #{gems[name]} and #{ver}"
      end
      gems[name] = ver
    end
    gems
  end

  # runtime-gems text is one "<name> <version>" per line (the live runtime
  # dump or a test fixture).
  def self.runtime_gems_from_text(text)
    gems = {}
    text.lines.map(&:strip).each do |line|
      next if line.empty? || line.start_with?("#")
      parts = line.split(/\s+/)
      unless parts.length == 2
        raise Error, "unparseable runtime gem row: #{line.inspect}"
      end
      version(parts[1]) # validate now; malformed data fails closed
      if gems.key?(parts[0]) && gems[parts[0]] != parts[1]
        raise Error,
              "runtime gem list carries two versions of #{parts[0]}: " \
              "#{gems[parts[0]]} and #{parts[1]}"
      end
      gems[parts[0]] = parts[1]
    end
    gems
  end

  # The runtime's own default + bundled set: default_stubs plus every stub
  # installed in the runtime's default gem dir (bundled gems live there).
  # GEM_HOME-staged or host-user gem dirs have a different base_dir and are
  # filtered out; default_stubs is unioned in regardless of its base_dir.
  def self.runtime_gems_from_specs(default_specs, bundled_specs)
    gems = {}
    (default_specs + bundled_specs).each do |spec|
      name = spec.name.to_s
      ver = spec.version.to_s
      if gems.key?(name) && gems[name] != ver
        raise Error,
              "runtime carries two versions of #{name}: #{gems[name]} and #{ver}"
      end
      gems[name] = ver
    end
    gems
  end

  def self.live_runtime_gems
    defaults = if Gem::Specification.respond_to?(:default_stubs)
                 Gem::Specification.default_stubs
               else
                 []
               end
    runtime_dir = Gem.default_dir
    bundled = Gem::Specification.stubs.select do |spec|
      spec.respond_to?(:base_dir) && spec.base_dir == runtime_dir
    end
    runtime_gems_from_specs(defaults, bundled)
  end

  # rows: bare closure row strings. runtime_gems: { name => version }.
  # Returns the allowlisted higher-version shadows it exercised (possibly
  # empty); raises Error naming every offending gem and the remedy when a
  # non-allowlisted duplicate at a different version is present.
  def self.check_rows(rows, runtime_gems, allowlist: SHADOW_ALLOWLIST)
    closure_gems = parse_rows(rows)
    allowed = []
    offending = []
    closure_gems.sort.each do |name, closure_ver|
      runtime_ver = runtime_gems[name]
      next if runtime_ver.nil? || runtime_ver == closure_ver

      cv = version(closure_ver)
      rv = version(runtime_ver)
      entry = allowlist[name]
      reason = entry.is_a?(Hash) ? entry["reason"] : entry
      pinned = entry.is_a?(Hash) ? entry["closure_version"] : nil
      if reason && cv > rv && (pinned.nil? || closure_ver == pinned)
        allowed << AllowedShadow.new(name: name, closure_version: closure_ver,
                                     runtime_version: runtime_ver, reason: reason)
      else
        remedy = if pinned
                   "pin #{name} to #{pinned} in tools/closure.Gemfile " \
                   "(the allowlist-pinned version: #{reason})"
                 else
                   "pin #{name} to #{runtime_ver} in tools/closure.Gemfile " \
                   "(the #241 shape)"
                 end
        detail = "#{name}: closure #{closure_ver} vs runtime #{runtime_ver} — #{remedy}"
        detail += " (the allowlist entry for #{name} permits higher-version shadows only)" if reason && pinned.nil?
        offending << detail
      end
    end
    return allowed if offending.empty?

    raise Error,
          "closure shadows runtime default/bundled gem(s) at a different " \
          "version (tebako-packages/metanorma#245): #{offending.join('; ')}. " \
          "Pin the closure gem in tools/closure.Gemfile and re-lock — the #241 shape."
  end
end

if __FILE__ == $PROGRAM_NAME
  file = ARGV[0] or abort "usage: ruby tools/check_runtime_gems.rb <closure-file> [runtime-gems-file]"
  abort "usage: ruby tools/check_runtime_gems.rb <closure-file> [runtime-gems-file]" if ARGV.length > 2
  begin
    rows = RuntimeGemGuard.rows_from_text(File.read(file))
    runtime = if ARGV[1]
                RuntimeGemGuard.runtime_gems_from_text(File.read(ARGV[1]))
              else
                RuntimeGemGuard.live_runtime_gems
              end
    allowed = RuntimeGemGuard.check_rows(rows, runtime)
    closure_count = RuntimeGemGuard.parse_rows(rows).size
    allowed_desc = if allowed.empty?
                     "none"
                   else
                     allowed.map { |a| "#{a.name} (#{a.closure_version} > #{a.runtime_version})" }.join(", ")
                   end
    puts "runtime gem shadow check OK: #{closure_count} closure gems vs " \
         "#{runtime.size} runtime default/bundled gems; " \
         "allowlisted higher-version shadows: #{allowed_desc}"
  rescue RuntimeGemGuard::Error => e
    abort "NAMED FAILURE: #{e.message}"
  end
end
