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

Each `benchmark/*.vim` file defines one case named after the file. For example, save this as `benchmark/startup.vim` and substitute your entry point and command.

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

Run the CLI tests with `ruby test/runner_test.rb` from Professor Vim's root (requires Minitest).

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
