# Release policy

Use [Semantic Versioning](https://semver.org/) for the CLI and composite Action together. The compatibility surface includes commands, exit codes, benchmark hooks, configuration, documented JSON fields, Action inputs, outputs and result paths. New optional fields and features are minor releases. Backward-compatible fixes are patches. Breaking changes require a major version and migration instructions. Mark candidates with an identifier such as `1.0.0-rc.1`.

Publish immutable annotated version tags such as `v1.0.0`. The moving major tag `v1` follows the latest approved compatible stable release. Consumers who require immutable builds should pin a reviewed commit. Keep the major alias off prereleases.

## Candidate checklist

- [ ] Review the diff, update `bin/professor --version`, and prepare [release notes](CHANGELOG.md). Record compatibility changes, security fixes and the exact candidate SHA. Remove prepublication warnings for the final release.
- [ ] Review open Dependabot alerts. Run `bundle exec bundle-audit check --update`. Verify lockfile checksums, macOS and Linux platforms, and the upstream commits for pinned Actions.
- [ ] Run the README tests with a profiling-enabled Vim. Smoke-test `init`, repeated initialization, a plain benchmark without Bundler, a checked comparison and an interactive upload in a temporary database.
- [ ] Verify CI on Ruby 3.3 and 4.0. Inspect the synthetic slowdown in both matrix jobs. Advisory must report the regression and succeed. Check must fail the composite step after the summary, JSON, HTML and both profiles are available.
- [ ] Run the same hosted workflow twice on the same ref and runner class. Confirm the second report links the previous run, retention works and expired snapshots are skipped. Test `history: '0'` without Actions read access.
- [ ] In a temporary Packview checkout, compare `40a4686` and `5dc9bcb` with the PR suite, `--advisory --profile`. Confirm all 12 cases, 24 profiles and `python3 benchmark/report.py --diagnostics` work. Check the direction of the three documented improvements. Do not enforce specific historical percentages.
- [ ] Review the generated consumer workflow, credential handling and report contents. Confirm a clean checkout and green required checks on the exact stable commit.
- [ ] **Obtain explicit maintainer approval for the exact commit, version, release notes and major-tag move before creating or publishing any release tags.**

## Publication after approval

1. Fetch remote tags and verify the candidate SHA again. Check that the new full version does not exist. Record the previous major-tag object ID if there is one.
2. Create a signed annotated full version tag pointing at the approved commit. Push just that tag. Publish the approved notes and verify the full tag in a disposable consumer workflow.
3. Create the major alias at that commit or update the existing alias with a lease against its recorded remote object ID. Verify both tags resolve to the same commit and rerun the consumer smoke test using the alias.
4. Record the release URL, checks and previous major SHA. For a bad release, obtain approval to restore the alias to the last known good commit and issue a new patch. Never rewrite a full version tag.
