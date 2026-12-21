" Replace this generic startup check with assertions about your plugin.
function! Setup() abort
  let s:files = globpath(escape($PROFESSOR_PROJECT, ','), 'plugin/**/*.vim', 0, 1)
  if empty(s:files)
    throw 'No plugin/*.vim entry point found. Customize benchmark/startup.vim.'
  endif
endfunction

function! Benchmark() abort
  for file in s:files
    execute 'source ' . fnameescape(file)
  endfor
endfunction

function! Verify() abort
  " For example, call assert_equal(2, exists(':MyCommand'))
  call assert_true(!empty(s:files))
endfunction
