# Professor Vim
Vim Performance Monitor

![](screenshots/default_view.png)

**Who's this for?**
- Vim users who want to know what is causing vim to run slow 
- Plugin developers

## Design Philosophy
Lightweight vim profiling with minimal seutp. 
1. Set it and check results later.
2. Run tool only when needed.
3. Results are easy to understand filter.

## Getting Started
- Update your `~/.vimrc`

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
- Run the server (requires ruby to be installed)

```bash
bundle install
ruby server.rb
```