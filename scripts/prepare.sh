#!/usr/bin/env bash
set -euo pipefail
fail() { echo "::error::$1"; exit 1; }

[[ "$GITHUB_EVENT_NAME" != pull_request_target ]] || fail "Use pull_request in a read-only job without secrets."
[[ -n "$BASE_REV" && -n "$TARGET_REV" ]] || fail "Provide both base and candidate revisions."
[[ "$MODE" =~ ^(advisory|check|enforce)$ ]] || fail "mode must be advisory, check or enforce."
[[ "$PROFILE_ALL" =~ ^(true|false)$ && "$SETUP" =~ ^(true|false)$ ]] || fail "profile and setup must be true or false."
[[ "$HISTORY" =~ ^([0-9]|[1-4][0-9]|50)$ ]] || fail "history must be 0 through 50."
[[ "$RETENTION" =~ ^(0|[1-9][0-9]{0,2})$ ]] || fail "retention-days must be 0 through 999 within repository policy."
for tool in git tar shasum; do command -v "$tool" >/dev/null || fail "Missing dependency: $tool"; done
git rev-parse --is-inside-work-tree >/dev/null || fail "Check out the plugin with fetch-depth: 0."
if git config --local --includes --get-regexp '^(http\..*\.extraheader|credential\.helper|core\.sshcommand)$' >/dev/null; then
  fail "Git credentials detected. Use persist-credentials: false on actions/checkout."
fi
[[ ! -e "$RUNNER_TEMP/professor-results" && ! -L "$RUNNER_TEMP/professor-results" ]] || fail "Use one Professor Vim step per job."
key=$(printf '%s\0' "$GITHUB_WORKFLOW" "$GITHUB_JOB" "$GITHUB_REF" "$PROFESSOR_RUNNER" | shasum -a 256 | cut -c1-20)
{
  echo "key=$key"
  echo "history-name=professor-history-$key"
  echo "prior=$(mktemp -d "$RUNNER_TEMP/professor-prior.XXXXXX")"
} >> "$GITHUB_OUTPUT"
