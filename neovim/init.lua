-- ┌────────────────────┐
-- │ Welcome to MiniMax │
-- └────────────────────┘
--
-- This is a config designed to mostly use MINI. It provides out of the box
-- a stable, polished, and feature rich Neovim experience. Its structure:
--
-- ├ init.lua          Initial (this) file executed during startup
-- ├ plugin/           Files automatically sourced during startup
-- ├── 10_options.lua  Built-in Neovim behavior
-- ├── 20_keymaps.lua  Custom mappings
-- ├── 30_mini.lua     MINI configuration
-- ├── 40_plugins.lua  Plugins outside of MINI
-- ├ snippets/         User defined snippets (has demo file)
-- ├ after/            Files to override behavior added by plugins
-- ├── ftplugin/       Files for filetype behavior (has demo file)
-- ├── lsp/            Language server configurations (has demo file)
-- ├── snippets/       Higher priority snippet files (has demo file)
--
-- Config files are meant to be read, preferably inside a Neovim instance running
-- this config and opened at its root. This will help you better understand your
-- setup. Start with this file. Any order is possible, prefer the one listed above.
-- Ways of navigating your config:
-- - `<Space>` + `e` + (one of) `iokmp` - edit 'init.lua' or 'plugin/' files.
-- - Inside config directory: `<Space>ff` (picker) or `<Space>ed` (explorer)
-- - Navigate existing buffers with `[b`, `]b`, or `<Space>fb`.
--
-- Config files are also meant to be customized. Initially it is a baseline of
-- a working config based on MINI. Modify it to make it yours. Some approaches:
-- - Modify already existing files in a way that keeps them consistent.
-- - Add new files in a way that keeps config consistent.
--   Usually inside 'plugin/' or 'after/'.
--
-- Documentation comments like this can be found throughout the config.
-- Common conventions:
--
-- - See `:h key-notation` for key notation used.
-- - `:h xxx` means "documentation of helptag xxx". Either type text directly
--   followed by Enter or type `<Space>fh` to open a helptag fuzzy picker.
-- - "Type `<Space>fh`" means "press <Space>, followed by f, followed by h".
--   Unless said otherwise, it assumes that Normal mode is current.
-- - "See 'path/to/file'" means see open file at described path and read it.
-- - `:SomeCommand ...` or `:lua ...` means execute mentioned command.

-- ┌────────────────┐
-- │ Plugin manager │
-- └────────────────┘
--
-- This config uses `vim.pack` - built-in plugin manager. Its main entry
-- point is a `vim.pack.add()` function, which acts like a "smarter `:packadd`":
-- load plugin after making sure it is installed from source. The state of
-- installed plugins is recorded in the lockfile named 'nvim-pack-lock.json'.
-- Example usage:
-- - `vim.pack.add({ ... })` - use inside config to add one or more plugins.
-- - `:lua vim.pack.update()` - update all plugins; execute `:write` to confirm.
-- - `:lua vim.pack.del({ ... })` - delete specific plugins.
--
-- See also:
-- - `:h vim.pack-examples` - how to use it
-- - `:h vim.pack-lockfile` - lockfile info
-- - `:h vim.pack-events` - available events and plugin hooks examples
-- - `:h vim.pack.update()` - more details about confirmation step

-- Define config table to be able to pass data between scripts
-- It is a global variable which can be use both as `_G.Config` and `Config`
_G.Config = {}

-- Define custom autocommand group and helper to create an autocommand.
-- Autocommands are Neovim's way to define actions that are executed on events
-- (like creating a buffer, setting an option, etc.).
--
-- See also:
-- - `:h autocommand`
-- - `:h nvim_create_augroup()`
-- - `:h nvim_create_autocmd()`
local gr = vim.api.nvim_create_augroup('custom-config', {})
Config.new_autocmd = function(event, pattern, callback, desc, once)
  local opts =
    { group = gr, pattern = pattern, callback = callback, desc = desc, once = once }
  vim.api.nvim_create_autocmd(event, opts)
end

-- Define custom `vim.pack.add()` hook helper. Plugin data is passed as
-- argument to the callback. See `:h vim.pack-events`.
-- Example usage: see 'plugin/40_plugins.lua'.
-- If any plugin requires installation hooks, add them after this function
-- and before the first `vim.pack.add()` call.
Config.on_packchanged = function(plugin_name, kinds, callback, desc)
  local f = function(ev)
    local name, kind = ev.data.spec.name, ev.data.kind
    if not (name == plugin_name and vim.tbl_contains(kinds, kind)) then return end
    if not ev.data.active then vim.cmd.packadd(plugin_name) end
    callback(ev.data)
  end
  Config.new_autocmd('PackChanged', '*', f, desc)
end

-- 'mini.nvim' - all-in-one plugin powering most MiniMax features.
-- See 'plugin/30_mini.lua' for how it is used.
-- Load now to have 'mini.misc' available for custom loading helpers.
vim.pack.add({ 'https://github.com/nvim-mini/mini.nvim' })

-- Agents, workspaces and nvim servers; set up in 'plugin/30_mini.lua' and
-- 'plugin/50_libraries.lua'. Added here, before 'plugin/', since both use it
vim.pack.add({ 'https://github.com/pfesenmeier/plex.nvim' })

-- Experimental plugins (buffer, jj, prs, visits); set up in 'plugin/50_libraries.lua'.
-- Added here, before 'plugin/', since 'plugin/30_mini.lua' uses the jj diff source
vim.pack.add({ 'https://github.com/pfesenmeier/outland.nvim' })

-- Markdown files as slides; set up in 'plugin/50_libraries.lua'
vim.pack.add({ 'https://github.com/pfesenmeier/slidedeck.nvim' })

-- Loading helpers used to organize config into fail-safe parts. Example usage:
-- - `now` - execute immediately. Use for what must be executed during startup.
--   Like colorscheme, statusline, tabline, dashboard, etc.
-- - `later` - execute a bit later. Use for things not needed during startup.
-- - `now_if_args` - use only if needed during startup when Neovim is started
--   like `nvim -- path/to/file`, but otherwise delaying is fine.
-- - Others are better used only if the above is not enough for good performance.
--   Use only if you are comfortable with adding complexity to your config:
--   - `on_event` - execute once on a first matched event. Like "delay until
--     first Insert mode enter": `on_event('InsertEnter', function() ... end)`.
--   - `on_filetype` - execute once on a first matched filetype. Like "delay
--     until first Lua file": `on_filetype('lua', function() ... end)`.
--
-- See also:
-- - `:h MiniMisc.safely()`
-- - 'plugin/30_mini.lua' and 'plugin/40_plugins.lua'
local misc = require('mini.misc')
Config.now = function(f) misc.safely('now', f) end
Config.later = function(f) misc.safely('later', f) end
Config.now_if_args = vim.fn.argc(-1) > 0 and Config.now or Config.later
Config.on_event = function(ev, f) misc.safely('event:' .. ev, f) end
Config.on_filetype = function(ft, f) misc.safely('filetype:' .. ft, f) end

-- try new messaging system
require('vim._core.ui2').enable()

local sysname = vim.uv.os_uname().sysname:lower()

-- nushell sets these variables (env.nu, paths.nu, dotnet/env.nu, install/cmds).
-- When nvim was not started from nushell, fill in the same values here so
-- LSPs still work. Anything already set is left alone.
do
  local join = vim.fs.joinpath
  local home = vim.uv.os_homedir()
  local iswindows = sysname:match('windows') ~= nil

  local function default(name, value)
    if vim.env[name] == nil or vim.env[name] == '' then vim.env[name] = value end
  end

  local bin_dir = iswindows and join(home, 'AppData', 'Local') or join(home, '.local', 'bin')
  default('binDir', bin_dir)
  bin_dir = vim.env.binDir
  default('PNPM_HOME', join(home, '.local', 'share', 'pnpm'))
  default('DOTNET_ROOT', join(home, '.dotnet'))
  default('ROSLYNATOR_DIR', join(bin_dir, 'dotnet', 'roslynator'))

  local rid = iswindows and 'win-x64' or sysname:match('darwin') and 'osx-arm64' or 'linux-x64'
  local roslyn_dir = join(bin_dir, 'microsoft', 'roslyn-lsp', 'tools', 'net10.0', rid)
  default('ROSLYN_LSP', join(roslyn_dir, iswindows and 'Microsoft.CodeAnalysis.LanguageServer.exe' or 'Microsoft.CodeAnalysis.LanguageServer'))

  local dirs = {
    join(home, 'nvim', 'bin'),
    join(home, '.orbstack', 'bin'),
    join(vim.env.PNPM_HOME, 'bin'),
    bin_dir,
    join(bin_dir, 'artempyanykh', 'marksman'),
    roslyn_dir,
    vim.env.DOTNET_ROOT,
    join(vim.env.DOTNET_ROOT, 'tools'),
  }

  if not iswindows then
    default('HOMEBREW_PREFIX', sysname:match('darwin') and '/opt/homebrew' or '/home/linuxbrew/.linuxbrew')
    table.insert(dirs, join(vim.env.HOMEBREW_PREFIX, 'bin'))
    table.insert(dirs, join(vim.env.HOMEBREW_PREFIX, 'sbin'))
  end

  -- Prepend dirs that exist and are not on PATH yet
  local sep = iswindows and ';' or ':'
  local function key(p) return iswindows and vim.fs.normalize(p):lower() or vim.fs.normalize(p) end
  local on_path = {}
  for p in (vim.env.PATH or ''):gmatch('[^' .. sep .. ']+') do on_path[key(p)] = true end
  local missing = vim.tbl_filter(function(d) return not on_path[key(d)] and vim.uv.fs_stat(d) ~= nil end, dirs)
  if #missing > 0 then vim.env.PATH = table.concat(missing, sep) .. sep .. (vim.env.PATH or '') end
end

Config.env = {
  islinux = string.match(sysname, 'linux') ~= nil,
  ismacos = string.match(sysname, 'darwin') ~= nil,
  is_wsl_linux = vim.env.WSL_DISTRO_NAME ~= nil,
  iswindows = string.match(sysname, 'windows') ~= nil,
  -- see roslynator.nu
  roslynator_dir = vim.env.ROSLYNATOR_DIR,
  home = vim.uv.os_homedir(),
  -- see roslyn_lsp.nu
  roslyn_lsp = vim.env.ROSLYN_LSP,
  binDir = vim.env.binDir,
}
