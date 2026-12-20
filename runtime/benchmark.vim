set nocompatible nomore noswapfile noloadplugins columns=120 lines=40
set encoding=utf-8
let &runtimepath = escape($PROFESSOR_PROJECT, ',') . ',' . escape($VIMRUNTIME, ',')
let &packpath = escape($HOME, ',')
let s:result = $PROFESSOR_RESULT

try
  let g:professor_params = json_decode($PROFESSOR_PARAMS)
  execute 'source ' . fnameescape($PROFESSOR_CASE)
  if exists('*Setup')
    call Setup()
  endif
  let s:count = get(g:, 'professor_iterations', 1)
  if type(s:count) != v:t_number || s:count < 1
    throw 'g:professor_iterations must be a positive integer'
  endif
  if !empty($PROFESSOR_PROFILE)
    execute 'profile start ' . escape($PROFESSOR_PROFILE, '|')
    profile func *
  endif
  if s:count == 1
    let s:start = reltime()
    call Benchmark()
    let s:elapsed = reltime(s:start)
  else
    let s:start = reltime()
    for s:i in range(s:count)
      call Benchmark()
    endfor
    let s:elapsed = reltime(s:start)
  endif
  if !empty($PROFESSOR_PROFILE)
    profile stop
  endif
  call Verify()
  if !empty(v:errors)
    throw join(v:errors, "\n")
  endif
  call writefile([json_encode({'iterations': s:count,
        \ 'ms': reltimefloat(s:elapsed) * 1000 / s:count})], s:result)
catch
  call writefile([json_encode({'error': v:throwpoint . "\n" . v:exception})], s:result)
  cquit 1
endtry
qa!
