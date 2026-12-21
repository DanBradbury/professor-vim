# Professor Vim

Measure how a Vim plugin changes startup, commands and background work. Compare revisions in fresh Vim processes, set budgets and inspect function profiles when a slowdown repeats. The CLI and offline report need no gems, database or running service.

## Your first benchmark in five minutes

From a plugin checkout containing a `plugin/*.vim` entry point, with Ruby 3.3+ and a full Vim on PATH, run the following.

```sh
git clone https://github.com/DanBradbury/professor-vim.git "$HOME/professor-vim"
export PATH="$HOME/professor-vim/bin:$PATH"
professor init
professor bench startup --samples 3
professor compare HEAD WORKTREE --advisory
```

Open `professor-results/index.html`. With no plugin edits, the comparison shows how much timings vary on your machine. Edit the plugin and repeat the last command. Add `/professor-results/` to your plugin's `.gitignore`.

`init` writes `professor.yml` and a generic startup test if no suite exists. It preserves existing files. Use `professor init --workflow` to also create [a GitHub workflow](templates/performance.yml). **The v1 tag is pending approval.** Until published, replace `@v1` with the full reviewed commit containing these changes.

### Requirements

- Use mainline Vim 9.1 or 9.2 with `+eval`, `+float`, `+reltime` and JSON functions. Checks and profiling require `+profile`. Check `vim --version`. On Ubuntu install `vim-nox`. On macOS use Homebrew Vim if Apple's Vim lacks profiling. Select an executable with `--vim PATH`.
- Use Ruby 3.3 or newer with its standard library on Linux or macOS. The CLI uses POSIX process groups. Native Windows and Neovim are outside the tested targets. Git comparisons need Git and tar.
- Only run code you trust on your machine. A fresh Vim and temporary home isolate settings. Scripts can still access your files and network.

## Write a useful test

Replace `benchmark/startup.vim` with a test of a specific outcome. For a self-contained example, put `command! Example echo 'ready'` in `plugin/example.vim` in a scratch project.

```vim
function! Benchmark() abort
  runtime plugin/example.vim
endfunction

function! Verify() abort
  call assert_equal(2, exists(':Example'))
endfunction
```

Each sample starts a fresh headless Vim with no user vimrc, swap or automatic plugin loading. Professor places the target first on runtimepath, followed by Vim's runtime. It sources the benchmark, runs optional `Setup()`, times `Benchmark()`, then calls required `Verify()`. A failed assertion, exception, missing result or timeout fails the run. Always verify observable work so skipped work cannot look like a speedup.

- Use `$PROFESSOR_PROJECT` for the target, `$PROFESSOR_SUITE` for shared fixtures and `$HOME` for scratch files. Keep the suite and plugin unchanged across samples.
- For first use, keep the default of one operation. Startup measures initialization inside Vim and excludes process launch and terminal painting.
- For steady-state commands, load the plugin in `Setup()` and set `let g:professor_iterations = 100`. Professor divides loop time, including function dispatch, by the iteration count. Verification runs once per batch.
- To measure async completion, wait inside `Benchmark()` with a timeout. To measure time to first display, wait in `Verify()` instead.

### Parameterize a workload

Each top-level `benchmark/*.vim` file normally defines one case. This optional `benchmark/cases.yml` replaces the single `startup` case with two named variants.

```yaml
startup:
  startup_10:  {plugins: 10}
  startup_500: {plugins: 500}
```

Add a setup function to the script. Adapt the fixture to the data your plugin actually reads.

```vim
function! Setup() abort
  let g:example_plugins = []
  for i in range(g:professor_params.plugins)
    call add(g:example_plugins, 'tool' . i)
  endfor
endfunction
```

`professor bench startup` runs both sizes. `professor bench startup_500` selects one. The parameter dictionary is available before sourcing, including during retries and profiles. Unlisted scripts receive an empty dictionary. Use unique, stable names for scripts and variants. Budgets, profiles and history refer to case names.

## Compare revisions locally

```sh
professor bench startup --warmups 2 --samples 20
professor compare HEAD WORKTREE
professor compare main HEAD startup --json > result.json
professor compare HEAD HEAD --advisory
professor compare main HEAD --check --profile --output professor-results
professor report professor-results/history/*.json > history.html
professor --help
```

`WORKTREE` includes local edits. Git revisions are exported with `git archive`, excluding Git metadata, untracked files and submodule contents. Both revisions use the **same current checkout's suite and budget**, including uncommitted edits. Inspect changes to those files in code review. A new test must work against both targets.

### Read the numbers

Professor discards one warmup and measures ten samples per target by default. Paired runs alternate target order each round to reduce ordering bias. Filesystem caches can stay warm across processes. Use `--timeout N` for the per-process limit in seconds (default 30).

The table shows median milliseconds per operation ± median absolute deviation (MAD). A negative percentage is faster. Positive means slower. For example, 10 → 8 ms is −20%. JSON retains samples in round order, resolved commits, environment and case settings. `change_pct` compares medians and is null for a zero baseline. `paired_delta_ms` is the median of candidate minus base within each round.

Repeat a comparison of the same commit on the intended runner before enforcing. If the change is close to the spread, increase samples, check background load and look at individual paired rounds. Compare only similar hardware and builds. A percentage alone can exaggerate tiny differences.

### Set budgets

`--advisory` and `--check` use `professor.yml` at the plugin root, or built-in defaults when absent. An explicit `--config PATH` must exist. Plain `bench` and unchecked `compare` use CLI options only.

```yaml
samples: 20
warmups: 2
defaults:
  regression_pct: 15
  minimum_delta_ms: 1
benchmarks:
  startup_500:
    max_ms: 45
  startup_10:
    minimum_delta_ms: 0.2
```

| Setting | Default | Meaning |
| --- | ---: | --- |
| `samples` | 10 | Positive integer, measured rounds |
| `warmups` | 1 | Nonnegative integer, discarded rounds |
| `regression_pct` | 15 | Relative increase over the base median, in percent |
| `minimum_delta_ms` | 1 | Minimum meaningful increase in ms/op |
| `max_ms` | unset | Independent ceiling for the candidate median in ms/op |

CLI sample and warmup flags win. Limits are finite, nonnegative numbers under `defaults` or `benchmarks.<case>`. Each case inherits unspecified defaults. Unknown cases and options are errors.

A relative violation requires a median increase above **both** thresholds, with at least 75% of paired differences also exceeding the larger threshold in milliseconds. The absolute ceiling applies independently, even after a speedup. A violation triggers one fresh batch. The same kind must recur for `fail`. An unconfirmed violation is `noisy`. This consistency check is a heuristic.

| Outcome | Advisory exit | Check exit |
| --- | ---: | ---: |
| Pass or noisy | 0 | 0 |
| Confirmed violation | 0 | 2 |
| Configuration, benchmark or tool error | 1 | 1 |

### Investigate a regression

Open the failing case in `index.html`. Compare the initial and confirmation batches, check which limit fired, then inspect the largest function self-time changes. A higher call count often points to repeated work. Higher self time at the same count points toward work inside that function. Self time excludes child calls.

Checks profile confirmed failures automatically. `--profile` profiles every selected case. These are separate Vim runs with setup and verification outside profiling. Function times cover a **batch** of operations. Use unprofiled timings for decisions. Inspect `CASE-0.profile` (base) and `CASE-1.profile` (candidate) for line-level costs. Raw files may expose local paths and source code. Review them before sharing.

### Example from Packview

[Packview PR #1](https://github.com/DanBradbury/packview.vim/pull/1) uses 12 cases. Its [suite](https://github.com/DanBradbury/packview.vim/tree/5dc9bcba36d4/benchmark) varies plugin count and the number of real Git checkouts. It measures first display and final status separately. The [Ubuntu comparison](https://github.com/DanBradbury/packview.vim/actions/runs/50638260929) used 12 paired rounds from `40a4686` to `5dc9bcb`.

| Case | Base | Candidate | Change |
| --- | ---: | ---: | ---: |
| `startup_500` | 103.54 ms | 22.21 ms | −78.5% |
| `dashboard_dev` | 106.44 ms | 1.56 ms | −98.5% |
| `dashboard_dev_ready` | 106.68 ms | 7.57 ms | −92.9% |

The fixtures use empty local Git repositories. A large worktree may behave differently. Packview calculates its own scaling diagnostics from `results.json`.

## Run on GitHub Actions

Use a dedicated, disposable hosted runner without secrets, write access or OIDC. Disable persisted checkout credentials. Avoid privileged triggers such as `pull_request_target`. See [GitHub's guidance on untrusted code](https://docs.github.com/en/actions/reference/security/secure-use).

```yaml
name: Plugin performance
on: pull_request
permissions:
  contents: read
  actions: read
jobs:
  benchmark:
    runs-on: ubuntu-24.04
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: DanBradbury/professor-vim@v1
        with:
          base: ${{ github.event.pull_request.base.sha }}
          candidate: ${{ github.event.pull_request.head.sha }}
          mode: advisory
```

Pin a full reviewed SHA for reproducibility. The [generated workflow](templates/performance.yml) includes pushes to main and master for continuous branch history. Adapt the branch list as needed. Use one comparison per job.

| Input | Default | Use |
| --- | --- | --- |
| `base`, `candidate` | required, `HEAD` | Revisions present in the checkout |
| `mode` | `advisory` | `check` or `enforce` fails after publishing a confirmed violation |
| `profile` | `'false'` | Set `'true'` for all profiles |
| `config` | automatic | Custom budget path |
| `setup` | `'true'` | Set up Ruby 3.3 without bundling the plugin. Install vim-nox if the default Vim lacks profiling on hosted Ubuntu |
| `vim` | `vim` | Custom executable or absolute path |
| `history` | `'20'` | Previous runs to retrieve, 0–50. Zero disables snapshot uploads and retrieval |
| `retention-days` | `'0'` | Lifetime of both artifacts within repository policy. Zero uses GitHub's default |
| `runner-label` | empty | Stable hardware or matrix identifier. Give each matrix job a distinct label |

For a prebuilt toolchain like Packview's, set `setup: 'false'`. The action requires Bash, Git, tar and shasum. History retrieval uses Python 3, the GitHub CLI and `actions: read`. The token is passed only to the history reader before benchmarks run. Vim receives an allowlisted environment. Code still has the runner user's permissions. Never run untrusted code on a shared machine or alongside sensitive jobs.

Step outputs are `outcome` (`pass`, `regression` or `error`), `results` (absolute JSON path) and `artifact-url`. Read the job summary or download the report artifact and open `index.html`. The path remains `$RUNNER_TEMP/professor-results/results.json` for follow-up scripts. Use `if: always()` and check that the file exists after a failure.

## Keep performance history

Each CI run uploads an independent `trend.json` artifact of candidate medians. Before the next run, Professor retrieves recent snapshots for the workflow, job, ref and runner label through the [GitHub artifacts API](https://docs.github.com/en/rest/actions/artifacts). It reads a single bounded JSON file per archive. No branch writes, external service or deployment is required. Missing access or expired artifacts leave gaps. Concurrent jobs each see only already uploaded snapshots.

Open **Candidate trends** in the offline report. Each series separates repository, branch or PR, runner class, CPU count, platform, Vim build, suite and driver content, sample settings, parameters, iterations and case limits. A changed fixture starts a new series. Legacy JSON remains readable without drift alerts. The links take you to commits, PRs and runs with diagnostic artifacts while retained.

The baseline is the median of the oldest three comparable retained candidate medians. A sustained slowdown requires at least three subsequent consecutive points above both configured relative limits against that baseline. The report highlights the first observed commit in that streak. Use `professor compare` around that point to confirm the cause. Drift is advisory and never changes the exit code. Keep at least five previous points for detection. As older artifacts expire the baseline moves.

Locally, checks, profiling or `--output DIR` write `results.json`, `trend.json`, `summary.md`, `index.html` and timestamped `history/*.json`. Reuse a directory per project. Local history remains until you remove old JSON files. Combine full results from multiple directories with `professor report`.

## Profile an interactive Vim session

The optional Sinatra/SQLite viewer runs on loopback. From this repository run `bundle install` and `bundle exec ruby server.rb`. Open [the local viewer](http://127.0.0.1:4567/) to filter functions by session and inspect source lines. Set `PROFESSOR_HISTORY` to an absolute local history directory before starting the server to view it at `/benchmarks`.

In a Vim session with `+profile`, start recording, use the plugin, then stop and upload.

```vim
let g:profile_log = tempname()
execute 'profile start ' . g:profile_log
profile file *
profile func *
" Exercise the plugin here.
profile stop
echo system('curl -fsS -H "X-Professor-Vim: 1" -F ' . shellescape('file=@' . g:profile_log) . ' http://127.0.0.1:4567/upload')
if !v:shell_error
  call delete(g:profile_log)
endif
```

Existing upload scripts need the `X-Professor-Vim: 1` header. This protects against browser form posts. Any local process can supply it. Keep the viewer private. Uploads require a content length and must fit within 16 MiB including multipart overhead. Imports finish before the response. The local `performance.db` contains source text. Clear Database removes all sessions.

![Interactive function report](screenshots/default_view.png)

## Develop Professor Vim

```sh
# CLI tests need only Minitest and the command-line tools
ruby -e 'Dir["test/*_test.rb"].each { |f| require_relative f }'
# Full suite, including the optional server and CI history reader
bundle install
bundle exec ruby -e 'Dir["test/**/*_test.rb"].each { |f| require_relative f }'
python3 -m unittest discover -s test -p '*_test.py'
bundle exec bundle-audit check --update
```

See [release policy and checklist](RELEASING.md) and [proposed v1 notes](CHANGELOG.md).
