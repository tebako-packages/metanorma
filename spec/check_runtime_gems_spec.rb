# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

# The tool's main is guarded by __FILE__ == $PROGRAM_NAME: loading it here
# defines RuntimeGemGuard without running the entrypoint.
load File.expand_path("../tools/check_runtime_gems.rb", __dir__)

RSpec.describe RuntimeGemGuard do
  # The runtime's own default+bundled set, pre-dumped the way the live
  # probe emits it (rake is the 4.0-line bundled 13.3.1; strscan is the
  # 3.3-line default 3.0.9; json is a 3.3 default).
  let(:runtime_text) do
    "# runtime default+bundled fixture\nrake 13.3.1\nstrscan 3.0.9\njson 2.7.2\n"
  end
  let(:runtime_gems) { described_class.runtime_gems_from_text(runtime_text) }

  describe ".check_rows" do
    it "fails a duplicate at a different version with the named #241 remedy" do
      expect { described_class.check_rows(["json-3.0.1", "fontist-3.0.48"], runtime_gems) }
        .to raise_error(RuntimeGemGuard::Error) do |e|
          expect(e.message).to include(
            "json: closure 3.0.1 vs runtime 2.7.2 — " \
            "pin json to 2.7.2 in tools/closure.Gemfile (the #241 shape)"
          )
          expect(e.message).to include("tebako-packages/metanorma#245")
        end
    end

    it "reports every duplicate in one failure (no whack-a-mole)" do
      expect do
        described_class.check_rows(["rake-13.4.2", "json-3.0.1", "fontist-3.0.48"], runtime_gems)
      end.to raise_error(RuntimeGemGuard::Error) do |e|
        expect(e.message).to include("pin rake to 13.3.1")
        expect(e.message).to include("json: closure 3.0.1 vs runtime 2.7.2 — pin json to 2.7.2")
      end
    end

    it "passes a closure gem matching the runtime version" do
      expect(described_class.check_rows(["rake-13.3.1", "json-2.7.2"], runtime_gems)).to eq([])
    end

    it "passes a closure gem absent from the runtime entirely" do
      expect(described_class.check_rows(["rake-13.3.1", "fontist-3.0.48"], runtime_gems)).to eq([])
    end

    it "passes an allowlisted higher-version shadow and reports it (never silent)" do
      allowed = described_class.check_rows(["strscan-3.1.8"], runtime_gems)
      expect(allowed.map(&:name)).to eq(["strscan"])
      expect(allowed.first.closure_version).to eq("3.1.8")
      expect(allowed.first.runtime_version).to eq("3.0.9")
      expect(allowed.first.reason).to include("rouge 5")
    end

    it "still fails an allowlisted gem when the closure version is BELOW the runtime copy" do
      expect { described_class.check_rows(["strscan-3.0.8"], runtime_gems) }
        .to raise_error(RuntimeGemGuard::Error,
                        /strscan: closure 3\.0\.8 vs runtime 3\.0\.9.*permits higher-version shadows only/)
    end

    it "allows the constrained rake 13.3.1 shadow on the 3.3-line runtime" do
      runtime33 = described_class.runtime_gems_from_text("rake 13.1.0\njson 2.7.2\n")
      allowed = described_class.check_rows(["rake-13.3.1"], runtime33)
      expect(allowed.map(&:name)).to eq(["rake"])
      expect(allowed.first.closure_version).to eq("13.3.1")
      expect(allowed.first.runtime_version).to eq("13.1.0")
      expect(allowed.first.reason).to include("google-protobuf")
    end

    it "keeps the rake allowlist constrained to closure 13.3.1" do
      entry = described_class::SHADOW_ALLOWLIST["rake"]
      expect(entry["closure_version"]).to eq("13.3.1")
      expect(entry["reason"]).to include("google-protobuf 4.36.2 requires rake ~> 13.3")
      runtime33 = described_class.runtime_gems_from_text("rake 13.1.0\n")
      expect { described_class.check_rows(["rake-13.4.2"], runtime33) }
        .to raise_error(RuntimeGemGuard::Error, /pin rake to 13\.3\.1 in tools\/closure\.Gemfile/)
      expect { described_class.check_rows(["rake-13.0.0"], runtime33) }
        .to raise_error(RuntimeGemGuard::Error, /rake: closure 13\.0\.0 vs runtime 13\.1\.0.*pin rake to 13\.3\.1/)
    end

    it "does not mistake rake-compiler-dock for rake" do
      expect(described_class.check_rows(["rake-13.3.1", "rake-compiler-dock-1.12.0"], runtime_gems)).to eq([])
    end
  end

  describe ".parse_rows" do
    it "parses names carrying digits/hyphens and platform suffixes" do
      rows = ["iso-639-0.3.8", "nokogiri-1.19.4-arm64-darwin",
              "nokogiri-1.19.4-x86_64-linux-gnu", "rake-compiler-dock-1.12.0"]
      expect(described_class.parse_rows(rows)).to eq(
        "iso-639" => "0.3.8",
        "nokogiri" => "1.19.4",
        "rake-compiler-dock" => "1.12.0"
      )
    end

    it "fails closed on an unparseable closure row" do
      expect { described_class.parse_rows(["definitely-not-a-row"]) }
        .to raise_error(RuntimeGemGuard::Error, /unparseable closure row/)
    end

    it "fails closed when a closure carries two versions of one gem" do
      expect { described_class.parse_rows(["rake-13.4.2", "rake-13.3.1"]) }
        .to raise_error(RuntimeGemGuard::Error, /two versions of rake/)
    end
  end

  describe ".runtime_gems_from_text" do
    it "parses name/version rows and skips comments/blanks" do
      expect(described_class.runtime_gems_from_text("# header\n\nrake 13.3.1\n"))
        .to eq("rake" => "13.3.1")
    end

    it "fails closed on a malformed row" do
      expect { described_class.runtime_gems_from_text("rake\n") }
        .to raise_error(RuntimeGemGuard::Error, /unparseable runtime gem row/)
    end
  end

  describe ".runtime_gems_from_specs" do
    spec = Struct.new(:name, :version)

    it "unions default stubs and bundled specs" do
      defaults = [spec.new("json", "2.7.2")]
      bundled = [spec.new("rake", "13.3.1")]
      expect(described_class.runtime_gems_from_specs(defaults, bundled))
        .to eq("json" => "2.7.2", "rake" => "13.3.1")
    end

    it "fails closed when the runtime reports two versions of one gem" do
      expect do
        described_class.runtime_gems_from_specs([spec.new("rake", "13.3.1")],
                                                [spec.new("rake", "13.4.2")])
      end.to raise_error(RuntimeGemGuard::Error, /runtime carries two versions of rake/)
    end
  end

  describe "the entrypoint against closure/runtime fixtures" do
    let(:dir) { Dir.mktmpdir("runtime-gems") }
    let(:tool) { File.expand_path("../tools/check_runtime_gems.rb", __dir__) }

    after { FileUtils.remove_entry(dir) }

    def run_fixture(rows, runtime = nil)
      closure = File.join(dir, "closure.txt")
      File.write(closure, rows.map { |r| "#{r}  #{"a" * 64}" }.join("\n") + "\n")
      args = [RbConfig.ruby, tool, closure]
      if runtime
        rt = File.join(dir, "runtime-gems.txt")
        File.write(rt, runtime)
        args << rt
      end
      Open3.capture3({ "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil },
                     *args, chdir: dir)
    end

    it "exits 1 with the named remedy when a duplicate mismatches" do
      _out, err, status = run_fixture(["rake-13.4.2"], runtime_text)
      expect(status.exitstatus).to eq(1)
      expect(err).to match(/NAMED FAILURE: closure shadows runtime default\/bundled gem\(s\)/)
      expect(err).to match(/pin rake to 13\.3\.1 in tools\/closure\.Gemfile/)
    end

    it "exits 0 when the closure matches or is absent from the runtime" do
      out, err, status = run_fixture(["rake-13.3.1", "fontist-3.0.48"], runtime_text)
      expect(status.exitstatus).to eq(0)
      expect(err).to be_empty
      expect(out).to match(/runtime gem shadow check OK: 2 closure gems vs 3 runtime/)
      expect(out).to match(/allowlisted higher-version shadows: none/)
    end

    it "exits 0 on an allowlisted shadow and names it on stdout" do
      out, err, status = run_fixture(["strscan-3.1.8"], runtime_text)
      expect(status.exitstatus).to eq(0)
      expect(err).to be_empty
      expect(out).to match(/allowlisted higher-version shadows: strscan \(3\.1\.8 > 3\.0\.9\)/)
    end

    it "exits 0 on the 3.3 line's constrained rake 13.3.1 shadow" do
      out, err, status = run_fixture(["rake-13.3.1"], "rake 13.1.0\njson 2.7.2\n")
      expect(status.exitstatus).to eq(0)
      expect(err).to be_empty
      expect(out).to match(/allowlisted higher-version shadows: rake \(13\.3\.1 > 13\.1\.0\)/)
    end
  end

  describe "the committed closures" do
    it "parse cleanly under the gate's row grammar" do
      closure_dir = File.expand_path("../closure", __dir__)
      files = Dir[File.join(closure_dir, "1.19.2*.txt")]
      expect(files.length).to eq(14)
      files.each do |file|
        rows = described_class.rows_from_text(File.read(file))
        expect { described_class.parse_rows(rows) }.not_to raise_error
      end
    end
  end
end
