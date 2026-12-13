# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

# The tool's main is guarded by __FILE__ == $PROGRAM_NAME: loading it here
# defines ClosureGuard without running the entrypoint.
load File.expand_path("../tools/check_closure.rb", __dir__)

RSpec.describe ClosureGuard do
  # the 1.19.3 closure's lutaml neighborhood (tebako-packages/metanorma#236)
  let(:both_rows) do
    ["lutaml-0.12.2", "lutaml-hal-0.2.9", "lutaml-jsonschema-0.1.29",
     "lutaml-model-0.8.219", "lutaml-openapi-0.1.6", "lutaml-path-0.2.5",
     "lutaml-store-0.3.14", "lutaml-uml-1.0.6", "lutaml-xsd-1.2.138"]
  end

  it "refuses a closure carrying both lutaml >= 0.12 and lutaml-model, named" do
    expect { described_class.check_rows(both_rows) }
      .to raise_error(ClosureGuard::Error,
                      /closure is unshippable: lutaml 0\.12\.2 and lutaml-model 0\.8\.219 are mutually exclusive upstream.*#236/)
  end

  it "passes a closure carrying lutaml >= 0.12 without lutaml-model (the move complete)" do
    expect(described_class.check_rows(both_rows - ["lutaml-model-0.8.219"])).to be_nil
  end

  it "passes the 1.19.2 shape — lutaml 0.11.x predates the vendored executables" do
    rows = both_rows.map { |r| r.sub("lutaml-0.12.2", "lutaml-0.11.10") }
    expect(described_class.check_rows(rows)).to be_nil
  end

  it "passes a closure with lutaml-model alone (no lutaml row at all)" do
    expect(described_class.check_rows(["lutaml-model-0.8.219", "fontist-3.0.49"])).to be_nil
  end

  it "keeps the lutaml-* siblings out of the match (uml, xsd, openapi, ...)" do
    expect(described_class.check_rows(["lutaml-uml-1.0.6", "lutaml-xsd-1.2.138"])).to be_nil
  end

  describe ".rows_from_text" do
    it "strips comments, blanks, and the sha256 column" do
      text = "# generated header\n\nlutaml-0.12.2  bcdef\nfontist-3.0.49  1234abc\n"
      expect(described_class.rows_from_text(text)).to eq(["lutaml-0.12.2", "fontist-3.0.49"])
    end
  end

  describe "the entrypoint against a closure fixture file" do
    let(:dir) { Dir.mktmpdir("closure") }
    let(:tool) { File.expand_path("../tools/check_closure.rb", __dir__) }

    after { FileUtils.remove_entry(dir) }

    def run_fixture(rows)
      path = File.join(dir, "closure.txt")
      File.write(path, rows.map { |r| "#{r}  #{"a" * 64}" }.join("\n") + "\n")
      Open3.capture3({ "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil },
                     RbConfig.ruby, tool, path, chdir: dir)
    end

    it "exits 1 with the named error when the pair is present" do
      _out, err, status = run_fixture(both_rows)
      expect(status.exitstatus).to eq(1)
      expect(err).to match(/NAMED FAILURE: closure is unshippable: lutaml 0\.12\.2/)
    end

    it "exits 0 on a shippable closure" do
      _out, err, status = run_fixture(both_rows - ["lutaml-model-0.8.219"])
      expect(status.exitstatus).to eq(0)
      expect(err).to be_empty
    end
  end
end
