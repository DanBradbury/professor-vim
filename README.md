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

## Usage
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