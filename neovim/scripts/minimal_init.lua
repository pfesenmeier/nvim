-- Minimal init for 'tests/'. Run from the 'neovim' directory:
--   nvim --headless --noplugin -u scripts/minimal_init.lua -c 'lua MiniTest.run()'
-- or `nvim-test [tests/test_x.lua]` from anywhere.

-- `package.path` rather than mini.nvim's `let &rtp.=','.getcwd()`: adding this
-- directory to 'runtimepath' would source 'plugin/', whose files call
-- `Config.later`, which does not exist without the real 'init.lua'.
local cwd = vim.fn.getcwd()
package.path = cwd .. '/lua/?.lua;' .. cwd .. '/lua/?/init.lua;' .. package.path

-- The huey plugin, as 'init.lua' installs it; 'tests/test_nvim_run.lua' uses it
local huey = vim.fn.stdpath('data') .. '/site/pack/core/opt/huey/lua'
package.path = huey .. '/?.lua;' .. huey .. '/?/init.lua;' .. package.path

if #vim.api.nvim_list_uis() == 0 then
  vim.cmd('set rtp+=' .. vim.fn.stdpath('data') .. '/site/pack/core/opt/mini.nvim')
  require('mini.test').setup()
end
