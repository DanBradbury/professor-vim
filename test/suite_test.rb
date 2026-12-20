ENV["MT_NO_PLUGINS"] = "1"
require "minitest/autorun"
require "tmpdir"
require "open3"
require "json"
require_relative "../lib/suite"

class SuiteTest < Minitest::Test
  CLI = File.expand_path("../bin/professor", __dir__)

  def with_suite
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        Dir.mkdir("benchmark")
        File.write("benchmark/startup.vim", <<~VIM)
          let g:professor_iterations = g:professor_params.size
          function! Benchmark() abort
            let g:runs = get(g:, 'runs', 0) + 1
          endfunction
          function! Verify() abort
            call assert_equal(g:professor_params.size, g:runs)
          endfunction
        VIM
        File.write("benchmark/plain.vim", "throw 'must not run'")
        yield
      end
    end
  end

  def test_select_scripts_or_cases
    with_suite do
      File.write("benchmark/cases.yml", "startup:\n  small: {size: 1}\n  big: {size: 4}\n")
      suite = Professor::Suite.new
      assert_equal %w[plain small big], suite.names
      assert_equal %w[small big], suite.select(%w[startup big]).keys
      assert_equal %w[big], suite.select(["big"]).keys
      assert_equal({}, suite.select([])["plain"].params)
      assert_raises(RuntimeError) { suite.select(["unknown"]) }
    end
  end

  def test_invalid_manifests
    with_suite do
      ["missing: {one: {}}", "startup: {}", "startup: {one: 5}",
       "startup: {plain: {}}", "startup: {'../unsafe': {}}",
       "startup: {same: {}}\nplain: {same: {}}"].each do |yaml|
        File.write("benchmark/cases.yml", yaml)
        assert_raises(RuntimeError, yaml) { Professor::Suite.new }
      end
    end
  end

  def test_parameters_reach_both_targets_and_profiles
    with_suite do
      File.write("benchmark/cases.yml", "startup:\n  small: {size: 1}\n  big: {size: 4}\n")
      File.write("professor.yml", "benchmarks: {big: {max_ms: 1000}}")
      out, err, status = Open3.capture3(CLI, "compare", "WORKTREE", "WORKTREE", "startup", "--profile",
                                      "--samples", "1", "--warmups", "0", "--json", "--check")
      assert status.success?, err
      rows = JSON.parse(out)["benchmarks"]
      assert_equal %w[small big], rows.map { |row| row["name"] }
      assert_equal [1, 4], rows.map { |row| row["iterations"] }
      assert_equal 4, rows.last.dig("params", "size")
      assert_equal 1000, rows.last.dig("limits", "max_ms")
      assert File.size?("professor-results/big-1.profile")
    end
  end
end
