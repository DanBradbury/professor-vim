require "minitest/autorun"
require "tmpdir"
require_relative "../lib/report"

class HistoryTest < Minitest::Test
  def run_at(i, value)
    {created_at: "2026-01-0#{i}", samples: 10, warmups: 1, platform: "linux", vim: ["9.2"],
     context: {repository: "example/plugin", branch: "main", suite: "abc", runner: ["Ubuntu"], run_id: i.to_s, pr: "3"},
     targets: [{commit: i.to_s * 40}],
     benchmarks: [{name: "startup", iterations: 1, status: "pass", params: {size: 500},
                   limits: {minimum_delta_ms: 1, regression_pct: 15},
                   results: [{median_ms: value, mad_ms: 0, samples_ms: [value]}]}]}
  end

  def test_advisory_drift_and_links
    runs = [10, 11, 10, 11, 12, 13, 14].each_with_index.map { |v, i| run_at(i + 1, v) }
    refute_includes Professor::Report.new(runs.take(6)).markdown, "Sustained"
    report = Professor::Report.new(runs.reverse)
    assert_includes report.markdown, "10.0000 → 14.0000 ms since 555555555555"
    assert_includes report.html, "https://github.com/example/plugin/commit/#{'5' * 40}"
    assert_includes report.html, "example/plugin/pull/3"
    assert_includes report.html, "example/plugin/actions/runs/7"
    assert_includes report.html, "+40.0%"
    assert_equal "pass", runs.last[:benchmarks].first[:status]
  end

  def test_does_not_mix_incompatible_workloads_or_legacy_data
    original = run_at(1, 10)
    variants = %i[runner branch suite cpus pr].map { |k| run_at(1, 10).tap { |r| r[:context][k] = "changed" } }
    variants << original.merge(vim: ["9.1"])
    variants << original.merge(samples: 11)
    variants << original.except(:context)
    variants << run_at(1, 10).tap { |r| r[:benchmarks].first[:params][:size] = 20 }
    variants << run_at(1, 10).tap { |r| r[:benchmarks].first[:limits][:regression_pct] = 20 }
    variants.each do |variant|
      series = [original, variant].map { |r| Professor::History.points(r).first[:series] }
      refute_equal(*series)
    end
    assert_includes Professor::Report.new([variants[7]]).html, "legacy data"
  end

  def test_restore_bounded_snapshot_and_escape
    Dir.mktmpdir do |dir|
      points = Professor::History.points(run_at(1, 10))
      points.first.merge!(repository: "javascript:alert(1)", branch: "<script>alert(1)</script>")
      File.write(File.join(dir, "valid.json"), JSON.generate(points))
      File.write(File.join(dir, "bad.json"), '[{"ms":{}}]')
      prior = nil
      assert_output("", /Ignoring invalid/) { prior = Professor::History.read(dir) }
      assert_equal points, prior
      html = Professor::Report.new([run_at(2, 11)], prior: prior).html
      assert_includes html, "2 runs"
      refute_match(/<script>|javascript:/, html)
    end
  end
end
