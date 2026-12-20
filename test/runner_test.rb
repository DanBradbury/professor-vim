ENV["MT_NO_PLUGINS"] = "1"
require "minitest/autorun"
require "json"
require "open3"
require "tmpdir"
require "fileutils"

class RunnerTest < Minitest::Test
  CLI = File.expand_path("../bin/professor", __dir__)

  def setup
    @dir = Dir.mktmpdir("plugin with spaces")
    Dir.mkdir(File.join(@dir, "benchmark"))
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def write(name, text)
    File.write(File.join(@dir, name), text)
  end

  def invoke(*args)
    Open3.capture3(CLI, *args, "--json", "--warmups", "0", "--samples", "1", chdir: @dir)
  end

  def git(*args)
    out, err, status = Open3.capture3("git", "-c", "user.name=test", "-c", "user.email=test@example.org",
                                      "-c", "commit.gpgsign=false", *args, chdir: @dir)
    assert status.success?, err
    out.strip
  end

  def test_fresh_process_and_home_for_each_sample
    write("benchmark/noop.vim", <<~VIM)
      let g:professor_iterations = 3
      function! Setup() abort
        call assert_false(filereadable('marker'))
        call writefile(['ok'], 'marker')
        let g:counter = 0
      endfunction
      function! Benchmark() abort
        let g:counter += 1
      endfunction
      function! Verify() abort
        call assert_equal(3, g:counter)
        call writefile([$HOME], $PROFESSOR_SUITE . '/runs', 'a')
      endfunction
    VIM
    write("benchmark/ignored.vim", "throw 'should not run'")
    out, err, status = Open3.capture3(CLI, "bench", "noop", "--samples", "2", "--json", chdir: @dir)
    assert status.success?, err
    row = JSON.parse(out).fetch("benchmarks").fetch(0)
    assert_equal 3, row.fetch("iterations")
    assert_equal 2, row.fetch("results").first.fetch("samples_ms").length
    homes = File.readlines(File.join(@dir, "benchmark/runs"), chomp: true)
    assert_equal 3, homes.uniq.size
    homes.each { |home| refute File.exist?(home) }
  end

  def test_same_uncommitted_suite_against_different_revisions
    git("init", "-q")
    %w[first second].each do |version|
      write("plugin.vim", "let g:version = '#{version}'")
      git("add", "plugin.vim")
      git("commit", "-qm", version)
    end
    write("plugin.vim", "let g:version = 'local'")
    write("benchmark/load.vim", <<~VIM)
      function! Benchmark() abort
        runtime plugin.vim
      endfunction
      function! Verify() abort
        call writefile([g:version], $PROFESSOR_SUITE . '/runs', 'a')
      endfunction
    VIM
    before = git("status", "--porcelain")
    out, err, status = Open3.capture3(CLI, "compare", "HEAD^", "HEAD", "--samples", "2",
                                     "--warmups", "0", "--json", chdir: @dir)
    assert status.success?, err
    report = JSON.parse(out)
    assert_equal git("rev-parse", "HEAD"), report.fetch("targets").last.fetch("commit")
    times = report.fetch("benchmarks").first.fetch("results").first
    assert_in_delta times["samples_ms"].sum / 2.0, times["median_ms"], 1e-9
    _, err, status = invoke("compare", "HEAD", "WORKTREE")
    assert status.success?, err
    assert_equal %w[first second second first second local], File.readlines(File.join(@dir, "benchmark/runs"), chomp: true)
    assert_equal before, git("status", "--porcelain")
  end

  def test_failed_verification_never_reports_timing
    write("benchmark/broken.vim", <<~VIM)
      function! Benchmark()
      endfunction
      function! Verify()
        call assert_equal(1, 2)
      endfunction
    VIM
    out, err, status = invoke("bench")
    refute status.success?
    assert_empty out
    assert_match(/broken.*sample 1/, err)
    assert_includes err, "Expected 1 but got 2"
  end

  def test_timeout
    write("benchmark/stuck.vim", "sleep 10")
    _, err, status = invoke("bench", "--timeout", "1")
    refute status.success?
    assert_includes err, "timed out"
  end

  def test_invalid_input
    write("benchmark/one.vim", "throw 'must not run'")
    [["bench", "unknown"], ["bench", "--timeout", "0"], ["compare", "HEAD"]].each do |args|
      out, err, status = invoke(*args)
      refute status.success?
      assert_empty out
      refute_includes err, "must not run"
    end
  end
end
