# frozen_string_literal: true

# checks.rhoella-seam — the native-core data seam's acceptance (tebako#1192;
# materialize_dirs in manifests/payload.yaml; tebako spec 22 §4a). The
# asciidoctor entrypoint requires this file (-r), so File.expand_path here
# IS the entrypoint shim's and the cwd is the host scratch dir (a host
# drive). rhoella's Rust core reads the sealed rhoella-cldr package with
# std::fs; on windows that read is served only for a declared subtree,
# spelled on the VFS drive.
#
# The last line printed is the verdict — printed, never aborted:
# asciidoctor swallows SystemExit from a -r file.
#   RHOELLA_SEAM_OK   — the shim has a VFS drive context, rhoella resolves
#                       the package on it, and the core verified the
#                       package from that drive-qualified path itself
#   RHOELLA_SEAM_SKIP — no VFS drive context (POSIX, or a driver/mapping
#                       shape that offers none): the seam is not live and
#                       rhoella's host-copy fallback serves this boot (the
#                       agreed degradation)
#   RHOELLA_SEAM_FAIL — a link broke; the reason follows here and on stderr
# The check's expect.stdout admits OK and SKIP only.
module RhoellaSeamCheck
  module_function

  def probe
    fail_ = lambda do |reason|
      warn "rhoella-seam: #{reason}"
      "RHOELLA_SEAM_FAIL (#{reason})"
    end

    # The drive context is observed THROUGH the shim: a rooted VFS path
    # comes back drive-qualified when the mapping is live — from the
    # driver's marker when it survives (tebako#1198), else from the
    # runtime's own drive-qualified load paths (tebako#737's credential
    # scrub blanks the marker mid-boot; the OS mapping stays live).
    letter = File.expand_path("/")[/\A([A-Za-z]):\/\z/, 1]
    return "RHOELLA_SEAM_SKIP (no VFS drive context — the seam is not live)" unless letter

    drive = "#{letter.upcase}:"
    return fail_.call("cwd (#{Dir.pwd}) is on the VFS drive — the check needs a host drive") if Dir.pwd.upcase.start_with?(drive)

    require "rhoella"
    return fail_.call("the rhoella native core is not installed") unless Rhoella::Native.available?

    # 1. The shim's spelling: rhoella resolves the package through
    #    File.expand_path, which must land on the VFS drive.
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

puts RhoellaSeamCheck.probe
