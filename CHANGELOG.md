# Proposed v1.0.0 release notes

**Unreleased.** Professor Vim measures plugin workloads in isolated Vim processes and checks performance budgets locally and on GitHub Actions.

## For plugin developers

- Start with `professor init` or add `--workflow` for a read-only GitHub job. Parameterize workloads with `benchmark/cases.yml`. The CLI needs no Sinatra or SQLite installation.
- Compare Git revisions or the working tree with alternating paired samples. Suspected violations get a second batch. Profile confirmed failures in separate processes.
- Use advisory mode while calibrating. Switch to `check` or `enforce` to fail on confirmed regressions after publishing diagnostics. The Action sets up Ruby and can install a profiling-enabled Vim on hosted Ubuntu.
- Track candidate medians by branch, PR, case and environment in offline HTML reports. GitHub artifacts persist across runs within the configured retention period. Sustained historical slowdowns are advisory.

## Compatibility and security

- Existing benchmark hooks, budget keys, `mode: check`, JSON timing fields and the runner's `professor-results/results.json` location remain available. A missing default budget file now uses built-in limits. Explicit missing paths remain errors.
- Check out both revisions with `fetch-depth: 0` and `persist-credentials: false`. Grant only `contents: read` and, for history, `actions: read`. Preconfigured toolchains can use `setup: 'false'`.
- Updated Rack to 3.2.9, rack-session to 2.1.2 and sqlite3 to 2.10.2. Added lockfile checksums, weekly dependency updates and automated advisory checks.
- The optional interactive viewer binds to loopback and escapes uploaded source. Upload and clear requests now require `X-Professor-Vim: 1`. Requests are limited to 16 MiB. Imports are synchronous and transactional. Existing SQLite sessions remain readable.

See the [quick start and migration examples](README.md) and [release checklist](RELEASING.md).
