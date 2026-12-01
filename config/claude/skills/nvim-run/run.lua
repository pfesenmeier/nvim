-- Runs inside the user's nvim (loaded with `dofile` over RPC by `nvim-run`).
-- Starts a command in a terminal buffer shown in a split under Claude's own
-- terminal, and copies its raw output to a log file the client streams back.
--
-- The client owns the run: when it goes away (finished, interrupted, killed)
-- the job is stopped, so nothing outlives the Bash call that started it.

local api, fn, uv = vim.api, vim.fn, vim.uv

local H = {}

--- The terminal buffer whose job is one of `pids` (the client's ancestors).
--- Same lookup as nvim-state's `own_terminal`.
H.own_terminal = function(pids)
  local set = {}
  for _, p in ipairs(pids or {}) do
    set[tonumber(p)] = true
  end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].buftype == 'terminal' then
      local ok, pid = pcall(fn.jobpid, vim.b[buf].terminal_job_id)
      if ok and set[pid] then return buf end
    end
  end
end

--- A window showing Claude's terminal, preferring the current tab.
H.claude_win = function(own)
  local wins = fn.win_findbuf(own)
  local tab = api.nvim_get_current_tabpage()
  for _, w in ipairs(wins) do
    if api.nvim_win_get_tabpage(w) == tab then return w end
  end
  return wins[1]
end

--- The run window an earlier run opened for this Claude terminal.
H.run_win = function(own)
  for _, w in ipairs(api.nvim_list_wins()) do
    if vim.w[w].nvim_run_owner == own then return w end
  end
end

H.is_running = function(buf)
  local chan = api.nvim_buf_is_valid(buf) and vim.b[buf].terminal_job_id
  return chan and fn.jobwait({ chan }, 0)[1] == -1 or false
end

--- Shows the run's status in the tabline, when the huey terminal module is set
--- up. By buffer rather than pid, since the exit is reported after the job is gone.
H.report = function(buf, record)
  if not (_G.HueyTerm and _G.HueyTerm.report_buf) then return end
  record.app = 'nvim-run'
  pcall(_G.HueyTerm.report_buf, buf, record)
end

--- Writes the exit code next to the log. Written then renamed, so the client
--- never reads a half-written file.
H.write_exit = function(log, code)
  local tmp = log .. '.exit.tmp'
  local fd = uv.fs_open(tmp, 'w', 420)
  if not fd then return end
  uv.fs_write(fd, tostring(code))
  uv.fs_close(fd)
  uv.fs_rename(tmp, log .. '.exit')
end

--- An existing window in Claude's tab to run in: the one to the right of
--- Claude's window, else any other non-floating window there.
H.other_win = function(claude)
  local right = api.nvim_win_call(claude, function() return fn.win_getid(fn.winnr('l')) end)
  if right ~= 0 and right ~= claude then return right end
  for _, w in ipairs(api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(claude))) do
    if w ~= claude and api.nvim_win_get_config(w).relative == '' then return w end
  end
end

--- Puts `buf` in the run window: the one an earlier run used, else the split
--- already open in Claude's tab, else a new vertical split right of Claude.
--- Never changes the current window.
--- @return integer? win
--- @return boolean created
--- @return integer? replaced the buffer the window showed before
H.show = function(own, buf)
  local claude = H.claude_win(own)
  local win = H.run_win(own) or (claude and H.other_win(claude))
  if win then
    local replaced = api.nvim_win_get_buf(win)
    api.nvim_win_set_buf(win, buf)
    vim.w[win].nvim_run_owner = own
    return win, false, replaced
  end
  if not claude then return nil, false end
  win = api.nvim_open_win(buf, false, { split = 'right', win = claude })
  vim.w[win].nvim_run_owner = own
  return win, true
end

--- Keeps windows showing `buf` scrolled to its end as output arrives. A
--- terminal window only does that by itself while it is the current window.
--- The current window is left alone, so the user can scroll back in it.
H.follow = function(buf)
  local pending = false
  api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if pending then return end
      pending = true
      vim.schedule(function()
        pending = false
        if not api.nvim_buf_is_valid(buf) then return end
        local last = api.nvim_buf_line_count(buf)
        local cur = api.nvim_get_current_win()
        for _, w in ipairs(fn.win_findbuf(buf)) do
          if w ~= cur then pcall(api.nvim_win_set_cursor, w, { last, 0 }) end
        end
      end)
    end,
  })
end

--- @class nvim_run.StartOpts
--- @field argv string[]
--- @field cwd string
--- @field env table<string, string>
--- @field pids integer[] the client and its ancestors
--- @field client_pid integer
--- @field log string file the raw output is appended to

--- @param o nvim_run.StartOpts
--- @return table `{ buf }` on success, `{ fallback = why }` when the client
---   should run the command itself, `{ failed = why }` when it can't run at all
H.start = function(o)
  local own = H.own_terminal(o.pids)
  if not own then return { fallback = 'Claude terminal not found in nvim' } end

  local prev = vim.b[own].nvim_run_buf
  local buf = api.nvim_create_buf(true, false)
  -- shown before the job starts, so the pty gets the window's size
  local win, created, replaced = H.show(own, buf)
  H.follow(buf)

  local log = assert(uv.fs_open(o.log, 'a', 420))
  local timer = uv.new_timer()

  local ok, job = pcall(api.nvim_buf_call, buf, function()
    return fn.jobstart(o.argv, {
      term = true,
      cwd = o.cwd,
      env = o.env,
      clear_env = true,
      on_stdout = function(_, data)
        -- `data` is the chunk split on newlines; joining restores it
        uv.fs_write(log, table.concat(data, '\n'))
      end,
      on_exit = function(_, code)
        timer:stop()
        timer:close()
        uv.fs_close(log)
        H.write_exit(o.log, code)
        H.report(buf, code == 0 and { state = 'done' } or { state = 'error', msg = 'exit ' .. code })
      end,
    })
  end)

  if not ok or job <= 0 then
    timer:close()
    uv.fs_close(log)
    -- put the window back the way it was
    if win and created then
      api.nvim_win_close(win, true)
    elseif win and replaced and api.nvim_buf_is_valid(replaced) then
      api.nvim_win_set_buf(win, replaced)
    end
    api.nvim_buf_delete(buf, { force = true })
    local why = not ok and tostring(job) or ('not executable: ' .. tostring(o.argv[1]))
    return { failed = why }
  end

  vim.b[own].nvim_run_buf = buf
  vim.b[buf].nvim_run = { owner = own, argv = o.argv, cwd = o.cwd, started = os.time() }
  H.report(buf, { state = 'working', title = table.concat(o.argv, ' ') })

  -- the previous run is done with, unless it is still going (a dev server)
  if prev and prev ~= buf and api.nvim_buf_is_valid(prev) and not H.is_running(prev) then
    api.nvim_buf_delete(prev, { force = true })
  end

  -- stop the job once the client is gone, even if it was killed outright
  timer:start(
    1000,
    1000,
    vim.schedule_wrap(function()
      local alive, proc = pcall(api.nvim_get_proc, o.client_pid)
      if not alive or type(proc) ~= 'table' then pcall(fn.jobstop, job) end
    end)
  )

  return { buf = buf }
end

--- Stops the job in run buffer `buf`.
H.stop = function(o)
  local buf = o.buf
  if buf and api.nvim_buf_is_valid(buf) and vim.b[buf].terminal_job_id then
    pcall(fn.jobstop, vim.b[buf].terminal_job_id)
  end
  return true
end

H.commands = { start = H.start, stop = H.stop }

--- @param name string
--- @param opts table
return function(name, opts)
  local cmd = H.commands[name]
  if not cmd then return { failed = 'unknown command: ' .. tostring(name) } end
  return cmd(opts)
end
