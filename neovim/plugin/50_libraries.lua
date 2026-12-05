-- Setup calls for the huey plugin (installed in 'init.lua') and for custom
-- libraries under neovim/lua/config/.
-- Add new modules here rather than creating a per-module plugin/ file.

local now, later = Config.now, Config.later

-- Runs now, not later, so 'mini.starter' can list projects when it opens
now(
  function()
    require('huey.projects').setup({
      pinned = { { name = 'nvim', path = vim.fs.joinpath(vim.uv.os_homedir(), 'nvim') } },
    })
  end
)

later(function()
  require('config.buffer').setup()
  require('config.visits').setup()
  require('config.jj').setup()
  require('huey.termlink').setup()
  vim.api.nvim_create_user_command(
    'HueyPrs',
    function() require('config.prs').open() end,
    { desc = 'Open pull requests of every project' }
  )
end)
