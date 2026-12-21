require "minitest/autorun"
require "open3"
require "tmpdir"
require "json"
require "fileutils"

class ActionTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  CLI = File.join(ROOT, "bin/professor")

  def setup
    @dir = Dir.mktmpdir
    @env = {"GITHUB_ACTION_PATH" => ROOT, "RUNNER_TEMP" => @dir, "GITHUB_OUTPUT" => "#{@dir}/output",
            "GITHUB_STEP_SUMMARY" => "#{@dir}/summary", "GITHUB_EVENT_NAME" => "push",
            "GITHUB_WORKFLOW" => "test", "GITHUB_JOB" => "bench", "GITHUB_REF" => "refs/heads/main",
            "BASE_REV" => "HEAD^", "TARGET_REV" => "HEAD", "MODE" => "check", "VIM_BIN" => "vim",
            "BUDGET" => "", "PROFILE_ALL" => "false", "HISTORY" => "5", "RETENTION" => "0", "SETUP" => "false",
            "PROFESSOR_RUNNER" => "", "GITHUB_TOKEN" => "dummy", "ACTIONS_RUNTIME_TOKEN" => "dummy"}
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def invoke(*args, success: true)
    out, err, status = Open3.capture3(@env, *args, chdir: @dir)
    assert_equal success, status.success?, out + err
    out + err
  end

  def test_real_revision_regression
    invoke("bash", "#{ROOT}/test/fixture.sh")
    invoke("bash", "#{ROOT}/scripts/prepare.sh")
    invoke("bash", "#{ROOT}/scripts/measure.sh")
    assert_includes File.read(@env["GITHUB_OUTPUT"]), "outcome=regression"
    assert_includes File.read(@env["GITHUB_STEP_SUMMARY"]), "relative regression"
    dir = File.join(@dir, "professor-results")
    assert File.size?(File.join(dir, "load-1.profile"))
    row = JSON.parse(File.read(File.join(dir, "results.json")))["benchmarks"].first
    assert_equal ["relative regression"], row.dig("retry", "reasons")
    assert_operator row["change_pct"], :>, 100
    assert row["functions"].any?
    assert File.size?(File.join(dir, "trend.json"))
  end

  def test_new_job_loads_only_the_shared_snapshot
    invoke("bash", "#{ROOT}/test/fixture.sh")
    @env.merge!("GITHUB_ACTIONS" => "true", "GITHUB_REPOSITORY" => "fixture/example",
                "GITHUB_RUN_ID" => "100", "GITHUB_REF_NAME" => "main", "GITHUB_HEAD_REF" => "")
    args = [CLI, "compare", "HEAD^", "HEAD", "--advisory", "--samples", "1"]
    invoke(*args, "--output", "first")
    prior = File.join(@dir, "prior")
    Dir.mkdir(prior)
    FileUtils.cp(File.join(@dir, "first/trend.json"), File.join(prior, "100.json"))
    @env.merge!("GITHUB_RUN_ID" => "200", "PROFESSOR_PRIOR" => prior)
    invoke(*args, "--output", "second")
    html = File.read(File.join(@dir, "second/index.html"))
    assert_includes html, "2 runs"
    assert_includes html, "fixture/example/actions/runs/100"
    assert_includes html, "fixture/example/actions/runs/200"
    assert_includes html, "<polyline"
    assert_equal 1, JSON.parse(File.read(File.join(@dir, "second/trend.json"))).size
  end

  def test_credentials_and_inputs
    invoke("git", "init", "-q")
    invoke("git", "config", "http.https://github.com/.extraheader", "dummy")
    script = "#{ROOT}/scripts/prepare.sh"
    assert_includes invoke("bash", script, success: false), "persist-credentials"
    @env["MODE"] = "ignore"
    assert_includes invoke("bash", script, success: false), "mode must"
    @env["GITHUB_EVENT_NAME"] = "pull_request_target"
    assert_includes invoke("bash", script, success: false), "read-only"
  end

  def test_init_and_optional_config
    Dir.mkdir(File.join(@dir, "plugin"))
    File.write(File.join(@dir, "plugin/example.vim"), "let g:example = 1")
    invoke(CLI, "init", "--workflow")
    assert File.file?(File.join(@dir, ".github/workflows/performance.yml"))
    config = File.join(@dir, "professor.yml")
    File.write(config, "samples: 1")
    invoke(CLI, "init")
    assert_equal "samples: 1", File.read(config)
    invoke(CLI, "bench", "--samples", "1")
    File.delete(config)
    args = [CLI, "compare", "WORKTREE", "WORKTREE", "--advisory", "--samples", "1"]
    invoke(*args)
    assert_includes invoke(*args, "--config", "missing.yml", success: false), "missing.yml"
    assert_includes invoke(*args, "--vim", "./missing", success: false), "Vim executable"
  end
end
