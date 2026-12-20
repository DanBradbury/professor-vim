# Professor Vim
Vim Performance Monitor

![](screenshots/default_view.png)

**Who's this for?**
- Vim users who want to know what is causing vim to run slow.
- Plugin developers who want to get some hard numbers with minimal work.

## Design Philosophy
Lightweight vim profiling tool with minimal seutp. 
1. Set it and check results later.
2. Run tool only when needed.
3. Results are easy to understand filter.

## Requirements
- ruby > 3.2

## Benchmark a plugin

The CLI runs independently of the web server and database. It uses Ruby's standard library, Vim with `+reltime` and JSON support, and POSIX process groups. Git comparisons also require Git and tar.

Put this project's `bin` directory on PATH and run these commands from the root of a plugin with a `benchmark/` directory.

```sh
professor bench
professor bench startup --samples 20
professor compare HEAD WORKTREE
professor compare main HEAD startup --json > result.json
professor --help
```

`WORKTREE` includes local edits. For Git revisions, Professor exports each commit with `git archive` into a temporary directory. Both targets use the same benchmark scripts from your current working tree, even if those scripts are uncommitted. Archives omit Git metadata, untracked files, and submodule contents. Only run trusted plugins, revisions, and tests. A temporary home isolates settings but does not restrict what code can access.

### Write a benchmark

By default each `benchmark/*.vim` file defines one case named after the file. For example, save this as `benchmark/startup.vim` and substitute your entry point and command.

```vim
function! Setup() abort
    let g:example_root = $HOME . '/data'
endfunction

function! Benchmark() abort
    runtime plugin/example.vim
endfunction

function! Verify() abort
    call assert_equal(2, exists(':Example'))
endfunction
```

Only `Benchmark()` is timed. `Setup()` is optional. Use the required `Verify()` to catch skipped work. An exception, failed assertion, missing result, or timeout aborts the run with a nonzero exit code. For async operations, wait for completion inside `Benchmark()`.

Every sample starts a fresh headless Vim with a temporary home and working directory, no user vimrc, and automatic plugin loading disabled. The target plugin directory (`$PROFESSOR_PROJECT`) comes first on runtimepath, followed by Vim's runtime. Use `$PROFESSOR_SUITE` to find shared fixtures in subdirectories of `benchmark/`. Write scratch files under `$HOME`. Keep project and suite files unchanged between samples.

For repeated actions, load the plugin in `Setup()` and set `let g:professor_iterations = 100`. Professor times the entire loop, including function dispatch, then divides by the iteration count. Verification runs once after the loop. Leave iterations at one for first-use measurements. Startup cases measure plugin initialization inside Vim, excluding process launch and terminal painting.

### Interpret results

By default each target runs one discarded warmup and ten measured samples per case. Comparisons alternate target order each round. Warmups can prime filesystem caches, while Vim state starts fresh every time. Use `--warmups 0`, `--samples N`, `--timeout SECONDS` (default 30 per process), or `--vim PATH` to adjust the run.

The table shows median milliseconds per operation and median absolute deviation (MAD), a measure of spread. Positive change means slower. `--json` includes raw samples in round order, Vim version, platform, resolved commit IDs, and summaries in target order. `change_pct` compares medians and is null for a zero baseline. `paired_delta_ms` is the median of candidate minus base within each round. Timing differences are informational. Compare a revision against itself to estimate noise.

Run the CLI tests with `ruby -e 'Dir["test/*_test.rb"].each { |f| require_relative f }'` from Professor Vim's root (requires Minitest).

### Run one script with several inputs

Optionally add `benchmark/cases.yml`. Each top-level key names a benchmark script without the extension. Its entries replace the default case for that script. Other scripts keep their single-case behavior.

```yaml
startup:
  small: {plugins: 10}
  large: {plugins: 500}
```

In `benchmark/startup.vim`, read `g:professor_params.plugins` during setup. Professor sets this dictionary before sourcing the file in each fresh Vim, including warmups, retries and profiling. Unlisted scripts get an empty dictionary.

Run `professor bench startup` for both sizes or `professor bench large` for one. Use unique case names across scripts and groups. Budgets, history and profile filenames use these names. JSON rows include nonempty `params`. Keep case names stable when consolidating existing scripts to preserve history.

## Check regressions and keep history

Add `professor.yml` at the plugin root. Limits use milliseconds per operation.

```yaml
samples: 20
warmups: 2
defaults:
  regression_pct: 15
  minimum_delta_ms: 1
benchmarks:
  startup:
    max_ms: 10
```

```sh
professor compare HEAD WORKTREE --advisory
professor compare main HEAD --check --profile
professor report professor-results/history/*.json > history.html
```

Both modes compare paired rounds. The candidate median must exceed the base median by more than both the percentage and minimum time limits. At least 75% of pairs must also exceed that same time difference. Independently, a candidate median above `max_ms` violates an absolute budget. A suspected violation triggers one new batch. A repeated violation of the same kind fails. An unconfirmed result is marked noisy. This is a consistency heuristic. Calibrate on repeated comparisons of unchanged code before enforcing. CLI sample and warmup counts override YAML.

Both modes write reports before returning. `--check` exits 2 on confirmed regressions. `--advisory` exits 0 for timing differences. Broken benchmarks and configuration errors fail either mode. Use `--config PATH` to select another budget file.

Checks automatically profile confirmed regressions in separate Vim processes with `+profile`. Use `--profile` for all cases. Function self times and call counts cover the full batch. They exclude fixture setup and verification. Raw profiles include source text and local paths. Review them before sharing.

`--output DIR` writes results.json, summary.md, index.html and timestamped history/*.json files. Checks and profiling default to professor-results. Reuse one directory per project and environment. Open index.html offline or set `PROFESSOR_HISTORY` to an absolute history folder and visit /benchmarks on the existing server. To combine CI runs, download artifacts into separate folders and pass their results.json paths to `professor report`. CI artifacts are per run.

## GitHub Actions

Check out full history with read-only permissions and credentials disabled. Provide Ruby 3.3+, Git, tar and a suitable Vim with profiling on PATH. The composite action uses only the CLI and uploads a summary, timings and diagnostic profiles. Replace the placeholder with a published Professor Vim commit.

```yaml
on: pull_request
permissions:
  contents: read
jobs:
  performance:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: DanBradbury/professor-vim@COMMIT_SHA
        with:
          base: ${{ github.event.pull_request.base.sha }}
          candidate: ${{ github.event.pull_request.head.sha }}
          mode: advisory
```

Use `mode: check` to enforce budgets or `profile: 'true'` for full profiling. The checkout supplies both the benchmark scripts and budget. Run only on isolated runners without secrets. Never use a privileged pull_request_target workflow to execute pull request code.

## Profile an interactive session
1. Update your `~/.vimrc` to include the following

```vim
function! StartProfile()
  :profile start profile.log
  :profile file *
  :profile func *
endfunction

function! UploadProfileLog()
  :profile stop
  call system('curl -F "file=@' . getcwd() . '/profile.log" http://localhost:4567/upload')
endfunction

call StartProfile()
autocmd VimLeavePre * call UploadProfileLog()
```
2. Run the server (requires ruby to be installed)

```bash
git clone https://github.com/DanBradbury/professor-vim && cd professor-vim
bundle install
ruby server.rb
```
