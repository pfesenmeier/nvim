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
  require('huey.hub.client').setup()
  require('huey.jj').setup()
  require('huey.termlink').setup()
  require('huey.prs').setup()
end)
