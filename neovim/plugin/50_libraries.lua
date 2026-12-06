-- Setup calls for the huey and outland plugins (installed in 'init.lua').
-- Add new modules here rather than creating a per-module plugin/ file.

local now, later = Config.now, Config.later

-- Runs now, not later, so 'mini.starter' can list projects when it opens
now(
  function()
    -- Projects are added with `:HueyProjectAdd`
    require('huey.projects').setup()
  end
)

later(function()
  require('outland.buffer').setup()
  require('outland.visits').setup()
  require('outland.jj').setup()
  require('outland.prs').setup()
  require('huey.termlink').setup()
end)
