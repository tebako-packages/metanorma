# Runs INSIDE the tebako runtime ruby (driven by tools/build via the
# deploy-driver shim on POSIX, as a driver-image entry on windows — never
# the host ruby). Installs the pinned closure into the staging GEM_HOME;
# the source-only natives (brotli, ox, oga, ruby-ll, psych,
# websocket-driver, strscan) arrive pre-fetched and get per-triplet source
# builds against the SDK header dir (RUBYOPT preload, tools/sdk_patch.rb).
#
# ENV in:  STAGE_DIR      staging GEM_HOME (host path)
#          GEMPKGS_DIR    directory of sha256-verified .gem files
#          CERT_DIR       host dir for CA cert copies (memfs is C-invisible)
#          LIBYAML_SRC    extracted libyaml source dir (psych build)
#          MANUAL_NATIVES when set (windows leg), the seven source-only
#                         natives are SKIPPED — tools/stage_native_manual.rb
#                         builds them (no ExtConfBuilder spawn on Windows)
#          ABI_OUT        when set (windows leg), Gem::Platform.local is
#                         written here for tools/build's manifest fill
require "fileutils"

CERT_DIR = ENV.fetch("CERT_DIR")
FileUtils.mkdir_p(CERT_DIR)
require "rubygems/request"
# OpenSSL reads certificate files at the C level, where the memfs is
# invisible; give rubygems host-side copies of the vendored CA certs
# (same trick as tebako-cli's deploy driver).
module TebakoDeployCerts
  def get_cert_files
    super.map do |src|
      dst = File.join(CERT_DIR, File.basename(src))
      FileUtils.cp(src, dst) unless File.exist?(dst)
      dst
    end
  end
end
Gem::Request.singleton_class.prepend(TebakoDeployCerts)

stage = ENV.fetch("STAGE_DIR")
gempkgs = ENV.fetch("GEMPKGS_DIR")

# stage.log is read through tools/build's failure tail: keep stdout
# line-synced so rubygems' unbuffered stderr ERROR lines land BESIDE the
# "@ gem install" line they belong to — fully buffered stdout flushed at
# process exit and pushed the real error out of the tail window (the
# 1.19.3 closure hunt, tebako-packages/metanorma#236).
$stdout.sync = true

# The seven source-only natives the windows leg builds manually (prefix
# match on the .gem file name — each matches exactly one closure entry).
MANUAL_GEMS = %w[brotli- ox- oga- ruby-ll- psych- websocket-driver-
                 strscan-].freeze

require "rubygems/gem_runner"
Dir[File.join(gempkgs, "*.gem")].sort.each do |gem_file|
  base = File.basename(gem_file)
  # windows leg: these seven are built and installed by
  # tools/stage_native_manual.rb (no ruby shim / no memfs spawn on Windows —
  # rubygems' ExtConfBuilder subprocess cannot run there).
  next if ENV["MANUAL_NATIVES"] && MANUAL_GEMS.any? { |g| base.start_with?(g) }
  argv = ["install", gem_file, "--local", "--ignore-dependencies",
          "--no-document", "--install-dir", stage,
          "--bindir", File.join(stage, "bin")]
  # Per-triplet native build options (see docs/build-notes.md §3):
  # - brotli: --enable-vendor statically links the vendored brotli sources
  #   (default: link a system libbrotli — which a target machine may not
  #   have; the payload must be self-contained).
  # - psych: --with-libyaml-source-dir builds the pinned libyaml statically
  #   into the extension (psych ships neither precompiled gems nor vendored
  #   libyaml; PKG_CONFIG_LIBDIR=/nonexistent keeps a host libyaml out).
  argv += ["--", "--enable-vendor"] if base.start_with?("brotli-")
  argv += ["--", "--with-libyaml-source-dir=#{ENV.fetch('LIBYAML_SRC')}"] if base.start_with?("psych-")
  puts "   ... @ gem #{argv.join(' ')}"
  begin
    Gem::GemRunner.new.run(argv)
  rescue SystemExit => e
    next if e.status.zero?
    # rubygems already wrote the real reason to stderr itself (its ERROR:
    # line — e.g. an executable conflict); the SystemExitException that
    # follows carries only "Exiting RubyGems with exit_code N", and
    # re-raising it as a RuntimeError buried the failure under the
    # cause's backtrace (#236). Emit the gem's identity + the exception's
    # class/message as the LAST line this tool writes, and exit with the
    # gem's own status instead of stacking a second exception.
    warn "stage_app: install of #{gem_file} failed: #{e.class}: #{e.message} (exit #{e.status})"
    exit(e.status || 1)
  rescue Exception => e
    # Not a rubygems verdict (I/O, VFS, ...): the natural raise reports
    # class + message + backtrace; this line adds the gem's identity.
    warn "stage_app: install of #{gem_file} failed: #{e.class}: #{e.message}"
    raise
  end
  Gem::Specification.reset
end
# the windows leg's manifest fill derives the abi line from the staging
# runtime itself (there is no shim to query up front)
File.write(ENV["ABI_OUT"], Gem::Platform.local.to_s) if ENV["ABI_OUT"]
puts "STAGE-OK"
