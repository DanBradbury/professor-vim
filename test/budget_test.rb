ENV["MT_NO_PLUGINS"] = "1"
require "minitest/autorun"
require "tmpdir"
require "open3"
require_relative "../lib/budget"
require_relative "../lib/report"

class BudgetTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir("professor")
    @path = File.join(@dir, "professor.yml")
    File.write(@path, "defaults: {regression_pct: 20, minimum_delta_ms: 1}\n")
    @budget = Professor::Budget.new(@path)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def row(samples, base = 10)
    {name: "load", results: [{median_ms: base, samples_ms: [base] * samples.size},
                             {median_ms: samples.sort[samples.size / 2], samples_ms: samples}]}
  end

  def test_check_requires_consistency_and_both_thresholds
    [row([11, 11, 11]), row([1.5, 1.5, 1.5], 1), row([9, 9, 14, 14, 14])].each do |r|
      @budget.check(r) { flunk "unexpected retry" }
      assert_equal "pass", r[:status]
    end
    r = row([15] * 4)
    @budget.check(r) { row([10] * 4) }
    assert_equal "noisy", r[:status]
    @budget.check(r) { row([13] * 4) }
    assert_equal "fail", r[:status]
  end

  def test_bad_config
    ["defaults: {max_ms: -1}", "defaults: {max_s: 2}", "samples: many"].each do |text|
      File.write(@path, text)
      assert_raises(RuntimeError) { Professor::Budget.new(@path) }
    end
  end

  def test_check_with_real_vim
    File.write(@path, "samples: 2\nwarmups: 0\nbenchmarks:\n  work: {max_ms: 1}\n")
    Dir.mkdir(File.join(@dir, "benchmark"))
    File.write(File.join(@dir, "benchmark/work.vim"), <<~VIM)
      function! Benchmark()
        sleep 4m
      endfunction
      function! Verify()
      endfunction
    VIM
    cli = File.expand_path("../bin/professor", __dir__)
    %w[--check --advisory].each_with_index do |mode, index|
      out, err, status = Open3.capture3(cli, "compare", mode, "--json", "--", "WORKTREE", "WORKTREE", chdir: @dir)
      assert_equal [2, 0][index], status.exitstatus, err
      result = JSON.parse(out).fetch("benchmarks").first
      assert_equal ["absolute ceiling"], result.dig("retry", "reasons")
      assert_equal "fail", result["status"]
      assert result["functions"].any? { |f| f["name"] == "Benchmark()" }
    end
    dir = File.join(@dir, "professor-results")
    assert_equal 2, Dir[File.join(dir, "history/*.json")].size
    assert_includes File.read(File.join(dir, "index.html")), "Confirmation"
    assert_includes File.read(File.join(dir, "summary.md")), "absolute ceiling"
    assert File.size?(File.join(dir, "work-0.profile"))
  end
end
