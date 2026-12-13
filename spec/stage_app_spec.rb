# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"
require "rubygems/package"

# stage_app.rb is a top-level script (no module — it IS the driver entry),
# so it is specced as a subprocess the way tools/build invokes it: env in,
# exit status + stage.log text out. The fixture gems are built with
# rubygems' own writer — no network, no fixtures repo.
RSpec.describe "tools/stage_app.rb" do
  STAGE_APP = File.expand_path("../tools/stage_app.rb", __dir__)

  let(:dir) { Dir.mktmpdir("stage-app") }
  let(:gempkgs) { File.join(dir, "gempkgs") }
  let(:stage) { File.join(dir, "stage") }

  after { FileUtils.remove_entry(dir) }

  # A pure-ruby gem whose only cargo is an executable; built twice with
  # different names so the second install collides with the first gem's
  # binstub — rubygems' Gem::Installer#check_executable_overwrite, the
  # 1.19.3 lutaml failure shape (tebako-packages/metanorma#236).
  def build_gem(name)
    src = File.join(dir, "src-#{name}")
    FileUtils.mkdir_p(File.join(src, "exe"))
    File.write(File.join(src, "exe", "probe-exe"), "#!/usr/bin/env ruby\n")
    spec = Gem::Specification.new do |s|
      s.name = name
      s.version = "0.0.1"
      s.summary = "closure staging probe"
      s.authors = ["probe"]
      s.files = ["exe/probe-exe"]
      s.bindir = "exe"
      s.executables = ["probe-exe"]
    end
    Dir.chdir(src) { Gem::Package.build(spec, true) }
    FileUtils.mv(File.join(src, "#{name}-0.0.1.gem"), gempkgs)
  end

  def run_stage_app
    env = {
      # never let the rspec process's bundler env steer the subprocess
      "RUBYOPT" => nil, "RUBYLIB" => nil,
      "BUNDLE_GEMFILE" => nil, "BUNDLE_BIN_PATH" => nil,
      "CERT_DIR" => File.join(dir, "certs"),
      "STAGE_DIR" => stage, "GEMPKGS_DIR" => gempkgs,
      "GEM_HOME" => stage, "GEM_PATH" => stage,
      "GEM_SPEC_CACHE" => File.join(stage, "spec_cache"),
    }
    Open3.capture3(env, RbConfig.ruby, STAGE_APP, chdir: dir)
  end

  it "names the gem, the exception class, and rubygems' own error line on an install failure" do
    FileUtils.mkdir_p(gempkgs)
    build_gem("probe-aaa")
    build_gem("probe-bbb")
    out, err, status = run_stage_app
    expect(status.exitstatus).to eq(1)
    # rubygems' own report of the real reason (InstallError → alert_error)
    expect(err).to match(/Error installing.*probe-bbb/)
    expect(err).to match(/"probe-exe" from probe-bbb conflicts with installed executable from probe-aaa/)
    # the tool's own terminal line: failing file + exception class + status
    expect(err).to match(%r{stage_app: install of #{Regexp.escape(gempkgs)}/probe-bbb-0\.0\.1\.gem failed: Gem::SystemExitException: Exiting RubyGems with exit_code 1 \(exit 1\)})
    expect(out).not_to include("STAGE-OK")
  end

  it "stages a conflict-free set and prints STAGE-OK" do
    FileUtils.mkdir_p(gempkgs)
    build_gem("probe-aaa")
    out, _err, status = run_stage_app
    expect(status.exitstatus).to eq(0)
    expect(out).to include("Successfully installed probe-aaa-0.0.1")
    expect(out).to include("STAGE-OK")
    expect(File.read(File.join(stage, "specifications", "probe-aaa-0.0.1.gemspec"))).to include("probe-aaa")
  end
end
