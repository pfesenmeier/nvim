local helpers = dofile('tests/helpers.lua')

local child = helpers.new_child_neovim()
local eq = helpers.expect.equality
local new_set = MiniTest.new_set

-- The `nvim-run` Claude skill (config/claude/skills/nvim-run). Each case runs
-- the real client from a terminal in a child nvim, as Claude Code would from
-- its own terminal, so `$NVIM` points at the child.
local T = new_set({
  hooks = {
    pre_case = function()
      if vim.fn.has('win32') == 1 then MiniTest.skip('nvim-run is started through a shebang') end
      child.setup()
    end,
    post_once = child.stop,
  },
})

local nvim_run = vim.fs.normalize(vim.fn.fnamemodify('../config/claude/skills/nvim-run/nvim-run', ':p'))

--- Writes `body` to a temp shell script and returns its path, so commands
--- never need quoting through several layers.
local script = function(body)
  local path = vim.fn.tempname() .. '.sh'
  vim.fn.writefile(vim.split(body, '\n'), path)
  return path
end

--- Opens a "Claude" terminal running `sh` with `body`, alone in a new tab.
--- `_G.claude` and `_G.claude_win` are that terminal's buffer and window.
--- @param split? string a command that splits the tab first, e.g. 'rightbelow vnew';
---   the window it opens is `_G.other_win`
local start_claude = function(body, split)
  child.lua(
    [[
    local body, split = ...
    vim.cmd('tabnew')
    _G.claude_win = vim.api.nvim_get_current_win()
    if split ~= vim.NIL then
      vim.cmd(split)
      _G.other_win = vim.api.nvim_get_current_win()
      vim.api.nvim_set_current_win(_G.claude_win)
    end
    _G.claude = vim.api.nvim_get_current_buf()
    vim.fn.jobstart({ 'sh', body }, { term = true })
  ]],
    { script(body), split or vim.NIL }
  )
end

local wait_file = function(path)
  eq(child.wait_for(('vim.uv.fs_stat(%q) ~= nil'):format(path)), true)
end

--- Runs `nvim-run sh <body>` from the Claude terminal and waits for it.
--- @param split? string see `start_claude`
--- @return string stdout of the client
--- @return integer? exit code of the client
local run = function(body, split)
  local out, code = vim.fn.tempname(), vim.fn.tempname()
  start_claude(
    ('%q sh %q > %q 2>&1; echo $? > %q.tmp; mv %q.tmp %q; sleep 30'):format(
      nvim_run,
      script(body),
      out,
      code,
      code,
      code
    ),
    split
  )
  wait_file(code)
  return table.concat(vim.fn.readfile(out), '\n'), tonumber(vim.fn.readfile(code)[1])
end

local run_buf = function() return child.lua_get('vim.b[_G.claude].nvim_run_buf') end
local run_win = function() return child.lua_get('vim.fn.win_findbuf(vim.b[_G.claude].nvim_run_buf)[1]') end

T['runs in a vertical split right of Claude without taking focus'] = function()
  run('echo hello')
  local win = run_win()
  eq(child.lua_get('vim.w[...].nvim_run_owner', { win }), child.lua_get('_G.claude'))
  eq(child.api.nvim_get_current_win(), child.lua_get('_G.claude_win'))
  eq(#child.api.nvim_tabpage_list_wins(0), 2)
  -- on the same row, to the right
  local claude_pos = child.fn.win_screenpos(child.lua_get('_G.claude_win'))
  local run_pos = child.fn.win_screenpos(win)
  eq(run_pos[1], claude_pos[1])
  eq(run_pos[2] > claude_pos[2], true)
end

T['runs in the split already open in the tab'] = new_set({
  parametrize = { { 'rightbelow vnew' }, { 'leftabove vnew' }, { 'belowright new' } },
}, {
  test = function(split)
    run('echo hello', split)
    eq(run_win(), child.lua_get('_G.other_win'))
    eq(#child.api.nvim_tabpage_list_wins(0), 2)
    eq(child.api.nvim_get_current_win(), child.lua_get('_G.claude_win'))
  end,
})

T['prefers the window right of Claude'] = function()
  run('echo hello', 'leftabove vnew | wincmd p | rightbelow vnew')
  eq(run_win(), child.lua_get('_G.other_win'))
  eq(#child.api.nvim_tabpage_list_wins(0), 3)
end

T['streams clean output and passes the exit code through'] = function()
  local out, code = run([[
echo start
printf '\033[32mgreen\033[0m\n'
printf 'p 10%%\rp 100%%\n'
printf 'no newline'
exit 3]])
  eq(code, 3)
  local lines = vim.split(out, '\n')
  eq(vim.list_slice(lines, 1, 4), { 'start', 'green', 'p 100%', 'no newline' })
  eq(lines[5], ('[nvim-run] exit 3 (nvim buffer %d)'):format(run_buf()))
end

T['runs in the caller cwd with pagers off'] = function()
  local dir = helpers.new_temp_dir()
  local out = vim.fn.tempname()
  local code = vim.fn.tempname()
  start_claude(('cd %q; %q sh %q > %q 2>&1; echo $? > %q; sleep 30'):format(
    dir,
    nvim_run,
    script('pwd; echo "pager=$PAGER git=$GIT_PAGER"'),
    out,
    code
  ))
  wait_file(code)
  child.wait_for(('#vim.fn.readfile(%q) > 0'):format(code))
  local lines = vim.fn.readfile(out)
  eq(lines[1], dir)
  eq(lines[2], 'pager=cat git=cat')
end

T['reports the outcome to HueyTerm'] = function()
  child.lua([[require('huey.term').setup()]])
  run('exit 4')
  eq(child.wait_for([[(HueyTerm.get_status(vim.b[_G.claude].nvim_run_buf) or {}).state == "error"]]), true)
  local status = child.lua_get('HueyTerm.get_status(vim.b[_G.claude].nvim_run_buf)')
  eq(status.app, 'nvim-run')
  eq(status.msg, 'exit 4')
end

T['keeps the run window scrolled to the end'] = function()
  run('seq 1 200')
  local win = child.lua_get('vim.fn.win_findbuf(vim.b[_G.claude].nvim_run_buf)[1]')
  eq(child.wait_for(('vim.fn.getwininfo(%d)[1].topline > 150'):format(win)), true)
end

T['reuses the window and drops a finished run'] = function()
  local done1, done2 = vim.fn.tempname(), vim.fn.tempname()
  start_claude(('%q sh %q; : > %q; %q sh %q; : > %q; sleep 30'):format(
    nvim_run,
    script('echo one'),
    done1,
    nvim_run,
    script('echo two'),
    done2
  ))
  wait_file(done1)
  local first = run_buf()
  wait_file(done2)
  local second = run_buf()
  eq(first ~= second, true)
  eq(child.api.nvim_buf_is_valid(first), false)
  eq(#child.fn.win_findbuf(second), 1)
  -- still one run window
  eq(#child.lua_get('vim.tbl_filter(function(w) return vim.w[w].nvim_run_owner ~= nil end, vim.api.nvim_list_wins())'), 1)
end

T['keeps a run that is still going'] = function()
  local started, done = vim.fn.tempname(), vim.fn.tempname()
  start_claude(('%q sleep 60 & sleep 0.5; : > %q; %q sh %q; : > %q; sleep 30'):format(
    nvim_run,
    started,
    nvim_run,
    script('echo two'),
    done
  ))
  wait_file(done)
  local bufs = child.lua_get([[vim.tbl_filter(function(b)
    return vim.b[b].nvim_run ~= nil
  end, vim.api.nvim_list_bufs())]])
  eq(#bufs, 2)
  local running = bufs[1] ~= run_buf() and bufs[1] or bufs[2]
  eq(child.fn.jobwait({ child.lua_get('vim.b[...].terminal_job_id', { running }) }, 0)[1], -1)
end

T['stops the job when the client goes away'] = new_set({ parametrize = { { 'TERM' }, { 'KILL' } } }, {
  test = function(signal)
    local pidfile = vim.fn.tempname()
    start_claude(('%q sleep 60 & echo $! > %q.tmp; mv %q.tmp %q; wait; sleep 30'):format(
      nvim_run,
      pidfile,
      pidfile,
      pidfile
    ))
    wait_file(pidfile)
    eq(child.wait_for('vim.b[_G.claude].nvim_run_buf ~= nil'), true)
    local job = child.lua_get('vim.b[vim.b[_G.claude].nvim_run_buf].terminal_job_id')
    eq(child.fn.jobwait({ job }, 0)[1], -1)

    vim.uv.kill(tonumber(vim.fn.readfile(pidfile)[1]), 'sig' .. signal:lower())
    -- SIGKILL leaves it to the watchdog, which checks every second
    eq(child.wait_for(('vim.fn.jobwait({ %d }, 0)[1] ~= -1'):format(job), 5000), true)
  end,
})

T['runs the command itself outside nvim'] = function()
  local res = vim.system({ nvim_run, 'sh', '-c', 'echo direct; exit 5' }, { env = { NVIM = '' }, text = true }):wait()
  eq(res.code, 5)
  eq(res.stdout, 'direct\n')
end

T['runs the command itself when it is not in a terminal of that nvim'] = function()
  local server = child.lua_get('vim.v.servername')
  local res = vim.system({ nvim_run, 'sh', '-c', 'echo direct' }, { env = { NVIM = server }, text = true }):wait()
  eq(res.code, 0)
  eq(res.stdout, 'direct\n')
  eq(child.lua_get('#vim.tbl_filter(function(b) return vim.b[b].nvim_run ~= nil end, vim.api.nvim_list_bufs())'), 0)
end

T['fails clearly on a missing command'] = function()
  local code = vim.fn.tempname()
  local err = vim.fn.tempname()
  start_claude(('%q no-such-command 2> %q; echo $? > %q.tmp; mv %q.tmp %q; sleep 30'):format(
    nvim_run,
    err,
    code,
    code,
    code
  ))
  wait_file(code)
  eq(tonumber(vim.fn.readfile(code)[1]), 127)
  eq(vim.fn.readfile(err)[1]:find('nvim-run: ', 1, true) == 1, true)
  -- the window it opened for the run is closed again
  eq(#child.api.nvim_tabpage_list_wins(0), 1)
end

T['puts back what the split showed when the command is missing'] = function()
  local code = vim.fn.tempname()
  start_claude(('%q no-such-command; echo $? > %q.tmp; mv %q.tmp %q; sleep 30'):format(
    nvim_run,
    code,
    code,
    code
  ), 'rightbelow vnew')
  local before = child.lua_get('vim.api.nvim_win_get_buf(_G.other_win)')
  wait_file(code)
  eq(child.lua_get('vim.api.nvim_win_get_buf(_G.other_win)'), before)
end

return T
