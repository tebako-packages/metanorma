#!/usr/bin/env ruby
# frozen_string_literal: true

# tools/check_closure.rb <closure-file> — the closure exclusion guard,
# build-side backstop. tools/build runs this before anything is resolved,
# fetched, or pressed: a closure carrying a mutually exclusive pair fails
# in seconds, not mid-leg after 237 downloads (tebako-packages/metanorma#236,
# all fourteen press legs red at the staging step).
#
# THE LUTAML SUBSUMPTION RULE (owner-locked; the one exclusion the evidence
# carries — do not add others without the same proof): lutaml >= 0.12
# vendors lutaml-model's executables (exe/lutaml-model and
# exe/lutaml-lml-lsp ship BYTE-IDENTICAL in lutaml 0.12.2 and lutaml-model
# 0.8.219), and rubygems refuses to install a gem whose executable is
# already binstubbed by another gem (Gem::Installer#check_executable_overwrite
# → Gem::InstallError, fatal non-interactively). Upstream, lutaml-model is
# being subsumed into lutaml (the 1.20.0 move); until every dependent rides
# lutaml, a closure resolving both is an invalid resolution — unshippable,
# never force-installable.
#
# The AUTHORING-time gate is tools/gen_closure (same rule against the
# resolved lock, where the dependency edges are still at hand — its error
# names every gem still pulling lutaml-model, with its requirement). This
# side reads only the committed closure rows (name-version + sha256, no
# edges), so it states the rule and points there. Keep the two in step.
#
# Exit: 0 when the closure is shippable (one OK line on stdout); 1 with
# the named error on stderr when the pair is present.

require "rubygems" # Gem::Version — every ruby the legs carry has it

module ClosureGuard
  class Error < StandardError; end

  # lutaml-model is conflicting while subsumed by lutaml >= 0.12. The band
  # is open-ended ON PURPOSE: a fixed lutaml must show the executables
  # left its gemspec (the upstream issue trail on #236), and the guard
  # relaxes by a deliberate edit, never by aging out.
  LUTAML_FLOOR = Gem::Version.new("0.12").freeze

  # Closure rows are "<name>-<version>[-<platform>] <sha256>". lutaml and
  # lutaml-model are pure ruby — never platform-suffixed — and the
  # anchored digit keeps lutaml-uml / lutaml-xsd / lutaml-openapi / ...
  # out of the match.
  ROW = /\A(lutaml|lutaml-model)-(\d+(?:\.\d+)*)\s*\z/.freeze

  def self.rows_from_text(text)
    text.lines.map(&:strip)
        .reject { |l| l.empty? || l.start_with?("#") }
        .map { |l| l.split(/\s+/).first }
  end

  # rows: bare "<name>-<version>" strings (see rows_from_text). Returns
  # nil when shippable; raises Error with the full named text when not.
  def self.check_rows(rows)
    lutaml_ver = nil
    model_ver = nil
    rows.each do |row|
      m = ROW.match(row) or next
      if m[1] == "lutaml"
        v = Gem::Version.new(m[2])
        lutaml_ver = v if lutaml_ver.nil? || v > lutaml_ver
      else
        model_ver = Gem::Version.new(m[2])
      end
    end
    return if lutaml_ver.nil? || model_ver.nil? || lutaml_ver < LUTAML_FLOOR

    raise Error,
          "closure is unshippable: lutaml #{lutaml_ver} and lutaml-model #{model_ver} " \
          "are mutually exclusive upstream (lutaml-model is subsumed by lutaml — " \
          "tebako-packages/metanorma#236); the gems still pulling lutaml-model are " \
          "named by tools/gen_closure at regeneration time. Refusing to stage " \
          "this closure."
  end
end

if __FILE__ == $PROGRAM_NAME
  file = ARGV[0] or abort "usage: ruby tools/check_closure.rb <closure-file>"
  begin
    ClosureGuard.check_rows(ClosureGuard.rows_from_text(File.read(file)))
    puts "closure exclusion check OK: no lutaml >= #{ClosureGuard::LUTAML_FLOOR} ∩ lutaml-model in #{File.basename(file)}"
  rescue ClosureGuard::Error => e
    abort "NAMED FAILURE: #{e.message}"
  end
end
