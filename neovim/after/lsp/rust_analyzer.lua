-- rust-analyzer, installed with `rustup component add rust-analyzer`.
-- Base config (cmd, filetypes, root detection) comes from nvim-lspconfig.
return {
  settings = {
    ['rust-analyzer'] = {
      -- Run clippy on save instead of plain `cargo check`
      check = { command = 'clippy' },
      cargo = { allFeatures = true },
      procMacro = { enable = true },
      -- Keep inlay hints short so lines don't overflow
      inlayHints = {
        closingBraceHints = { minLines = 25 },
        lifetimeElisionHints = { enable = 'skip_trivial' },
      },
    },
  },
}
