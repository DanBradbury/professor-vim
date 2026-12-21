#!/usr/bin/env bash
# Called only in a fresh fixture directory, never in the project repository.
set -euo pipefail
[[ ! -e .git && ! -e plugin && ! -e benchmark ]]
git init -q
mkdir benchmark plugin
cat > benchmark/load.vim <<'EOF'
function! Benchmark() abort
  runtime plugin/test.vim
endfunction
function! Verify() abort
  call assert_equal(1, g:loaded_test)
  for key in ['GH_TOKEN', 'GITHUB_TOKEN', 'GITHUB_ENV', 'GITHUB_OUTPUT', 'SSH_AUTH_SOCK', 'ACTIONS_RUNTIME_TOKEN']
    call assert_equal(v:null, getenv(key))
  endfor
endfunction
EOF
printf 'samples: 4\nwarmups: 0\n' > professor.yml
for delay in 1 40; do
  printf 'sleep %sm\nlet g:loaded_test = 1\n' "$delay" > plugin/test.vim
  git add plugin/test.vim
  git -c user.name=Test -c user.email=test@example.org -c commit.gpgsign=false commit -qm "sleep $delay"
done
