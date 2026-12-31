# frozen_string_literal: true

# The tool's main is guarded by __FILE__ == $PROGRAM_NAME: loading it here
# defines ReleaseMonitor without running the entrypoint.
load File.expand_path("../tools/monitor", __dir__)

RSpec.describe ReleaseMonitor do
  def upstream(*versions)
    versions.map do |v|
      { version: v, prerelease: v.include?("pre") }
    end
  end

  def verdict_for(upstream_versions:, packed: [], current:)
    allow(ReleaseMonitor).to receive(:upstream_versions).and_return(upstream_versions)
    allow(ReleaseMonitor).to receive(:packed_versions).and_return(packed)
    allow(ReleaseMonitor).to receive(:current_pin).and_return(current)
    ReleaseMonitor.verdict
  end

  it "skips the unshippable stable versions, named, and proposes the first clean one" do
    v = verdict_for(
      upstream_versions: upstream("1.19.2", "1.19.3", "1.19.4", "1.19.5", "1.19.6", "1.19.16"),
      packed: ["1.19.2"],
      current: "1.19.2"
    )
    expect(v[:action]).to eq("bump")
    expect(v[:candidate]).to eq("1.19.6")
    expect(v[:skipped_unshippable].map { |s| s[:version] }).to eq(%w[1.19.3 1.19.4 1.19.5])
    v[:skipped_unshippable].each do |s|
      expect(s[:reason]).to include("lutaml-model", "#236")
    end
  end

  it "reports no skipped versions once the clean band is reached" do
    v = verdict_for(
      upstream_versions: upstream("1.19.6", "1.19.7", "1.19.16"),
      packed: ["1.19.2", "1.19.3", "1.19.4", "1.19.5", "1.19.6"],
      current: "1.19.6"
    )
    expect(v[:candidate]).to eq("1.19.7")
    expect(v[:skipped_unshippable]).to eq([])
  end

  it "still proposes a prerelease when no unpacked stable remains" do
    v = verdict_for(
      upstream_versions: upstream("1.19.6", "1.20.0.pre.20261231"),
      packed: ["1.19.6"],
      current: "1.19.6"
    )
    expect(v[:action]).to eq("bump")
    expect(v[:track]).to eq("prerelease")
    expect(v[:candidate]).to eq("1.20.0.pre.20261231")
  end
end
