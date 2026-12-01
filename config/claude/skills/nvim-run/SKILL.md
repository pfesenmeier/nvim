---
name: nvim-run
description: Run tests, builds and long-running processes (dev servers, watchers) in a terminal buffer of the user's Neovim, which this Claude session runs inside ($NVIM), so the user can watch them live. Use instead of plain Bash for `dotnet test`, `dotnet build`, `bin/nvim-test`, `npm test`, `cargo test`, dev servers and similar, whenever $NVIM is set. Not for quick commands like rg, jj, ls or cat.
argument-hint: "<cmd> [args...]"
---

Runs a command in a terminal buffer of the user's Neovim without taking focus. It shows in the window an earlier run used; else in the split already open in Claude's tab (preferring the one to its right); else in a new vertical split to the right of Claude's window. Output is written to stdout as it arrives, with colours and progress-bar redraws removed. A foreground Bash call returns it all when the command exits; a background one can be read while it runs (see below). The exit code is the command's own.

```bash
~/.claude/skills/nvim-run/nvim-run <cmd> [args...]
```

- The command is an argv list, not a shell string. For pipes, `&&`, redirects or globs, wrap it: `nvim-run bash -c 'dotnet build && dotnet test Foo.Tests'`.
- It runs in this shell's cwd and environment, with `PAGER=cat` and `GIT_PAGER=cat`.
- **Long-running processes** (dev servers, watchers) go with `run_in_background: true` on the Bash call. Output streams into the background task's output file, and stopping the task stops the process.
- **Tests and builds** run in the foreground. There is no need to watch them mid-run.

## Watching a background run

Read the background task's output file whenever needed. To be told when something happens, watch that file with a separate command. Do not wrap `nvim-run` itself in a watcher: when the watcher ends or times out, the process stops with it.

- **Wait for one signal** (server ready, or it died): a second Bash call with `run_in_background: true` that exits on the first match. You get one notification.

  ```bash
  until rg -q 'Now listening on|error|\[nvim-run\] exit' <outfile>; do sleep 0.5; done
  ```

- **A notification for every match** (each rebuild of a watcher passing or failing): the Monitor tool, tailing the output file and filtering it.

  ```bash
  tail -n0 -f <outfile> | rg --line-buffered 'Build succeeded|error|FAILED|\[nvim-run\] exit'
  ```

  Monitor times out after 30 minutes at most; start it again if the watch is still needed.

Always match failures and the `[nvim-run] exit` line as well as the success line. Otherwise a crash looks the same as still starting.
- **Without Neovim** (`$NVIM` unset, or this shell isn't in one of its terminals) it just runs the command directly. That makes it always safe to call.
- The last line of output is `[nvim-run] exit N (nvim buffer B)`. The run stays in buffer B for the user to scroll, and the next run replaces it.

## Caveats

- The command gets a real terminal, not a pipe, so interactive programs act interactive. Pass non-interactive flags (`--yes`, `--no-input`, `CI=1` where that only affects prompts). A prompt waits for the user to type in the run buffer, and Claude's Bash timeout still applies.
- Interrupting Claude, a Bash timeout or stopping a background task stops the process in Neovim too.
- `nvim-run` itself is not pre-approved, so each command goes through the usual permission check. `dotnet build` and `dotnet test` are allowed in settings.
