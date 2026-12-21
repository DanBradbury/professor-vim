#!/usr/bin/env bash
set -euo pipefail
out="$RUNNER_TEMP/professor-results"
flags=(--check)
if [[ "$PROFILE_ALL" == true ]]; then flags+=(--profile); fi
if [[ -n "$BUDGET" ]]; then flags+=(--config "$BUDGET"); fi
code=0
# Suppress workflow command interpretation of arbitrary Vim errors.
marker=$(ruby -rsecurerandom -e 'puts SecureRandom.hex(24)')
echo "::stop-commands::$marker"
env -u GH_TOKEN -u GITHUB_TOKEN -u SSH_AUTH_SOCK -u GITHUB_ENV -u GITHUB_OUTPUT -u GITHUB_PATH -u GITHUB_STEP_SUMMARY \
  "$GITHUB_ACTION_PATH/bin/professor" compare "${flags[@]}" --vim "${PROFESSOR_VIM:-$VIM_BIN}" \
  --output "$out" -- "$BASE_REV" "$TARGET_REV" || code=$?
echo "::$marker::"
case "$code" in
  0) outcome=pass ;;
  2) outcome=regression ;;
  *) exit "$code" ;;
esac
[[ -d "$out" && ! -L "$out" && -f "$out/results.json" && -f "$out/summary.md" ]] || exit 1
if [[ -n "$(find "$out" -type l -print -quit)" ]]; then
  echo "::error::Refusing to publish links in the result directory."
  exit 1
fi
echo "outcome=$outcome" >> "$GITHUB_OUTPUT"
echo "results=$out/results.json" >> "$GITHUB_OUTPUT"
cat "$out/summary.md" >> "$GITHUB_STEP_SUMMARY"
