# frozen_string_literal: true

# checks.rhoella-seam — the native-core data seam's acceptance (tebako#1192;
# materialize_dirs in manifests/payload.yaml; tebako spec 22 §4a). The
# asciidoctor entrypoint requires this file (-r), so File.expand_path here
# IS the entrypoint shim's and the cwd is the host scratch dir (a host
# drive). rhoella's Rust core reads the sealed rhoella-cldr package with
# std::fs; on windows that read is served only for a declared subtree,
# spelled on the VFS drive.
#
# The last line printed is the verdict:
#   RHOELLA_SEAM_OK   — every link held; the core verified the package
#                       from the drive-qualified VFS path itself
#   RHOELLA_SEAM_SKIP — no TEBAKO_VFS_DRIVE: an older driver, or the
#                       mapping was skipped for a foreign drive (the host
#                       wins). The seam is not live; rhoella's host-copy
#                       fallback serves this boot (the agreed degradation)
#   RHOELLA_SEAM_FAIL — a link broke; the reason follows here and on stderr
# The check's expect.stdout admits OK and SKIP only, so FAIL — or a crash
# before any verdict — fails the check. The verdict is printed, never
# aborted: asciidoctor swallows SystemExit from a -r file.
module RhoellaSeamCheck
  module_function

  def probe(exported)
    fail_ = lambda do |reason|
      warn "rhoella-seam: #{reason}"
      "RHOELLA_SEAM_FAIL (#{reason})"
    end

    return "RHOELLA_SEAM_SKIP (TEBAKO_VFS_DRIVE not exported — the seam is not live)" if exported.to_s.empty?

    letter = exported.to_s[/\A([A-Za-z]):?\/?\z/, 1]
    return fail_.call("malformed TEBAKO_VFS_DRIVE #{exported.inspect}") unless letter
    drive = "#{letter.upcase}:"
    return fail_.call("cwd (#{Dir.pwd}) is on the VFS drive — the check needs a host drive") if Dir.pwd.upcase.start_with?(drive)

    require "rhoella"
    return fail_.call("the rhoella native core is not installed") unless Rhoella::Native.available?

    # 1. The entrypoint shim: rhoella resolves the package through
    #    File.expand_path, which must spell the rooted VFS path on the drive.
    dir = Rhoella::Cldr.resolved_package_dir
    return fail_.call("no sealed rhoella-cldr package resolved") unless dir
    return fail_.call("#{dir.inspect} is not spelled on #{drive} — File.expand_path is not drive-qualified") unless dir.upcase.start_with?("#{drive}/")

    # 2. The interpreter tier, on that same path.
    return fail_.call("the interpreter cannot read #{dir}") unless File.directory?(dir) && File.file?(File.join(dir, "manifest.json"))

    # 3. The engine's own read — the binding directly, so a dead seam
    #    cannot hide behind rhoella's host-copy fallback.
    RhoellaNative::Cldr.set_data_dir(dir)
    return fail_.call("the native core did not verify the package at #{dir}") unless RhoellaNative::Cldr.verify

    "RHOELLA_SEAM_OK drive=#{drive} release=#{RhoellaNative::Cldr.release} dir=#{dir}"
  rescue StandardError, LoadError => e
    fail_.call("#{e.class}: #{e.message}")
  end
end

puts RhoellaSeamCheck.probe(ENV["TEBAKO_VFS_DRIVE"])
