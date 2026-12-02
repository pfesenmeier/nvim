# Dotfiles Year in Review 2026: Vibecoding Neovim Plugins

## Some stats
https://news.ycombinator.com/item?id=47687273

### What Changed the Most

    jj log --no-graph -r 'ancestors(trunk()) & committer_date(after:"1 year ago")' \
      -T 'self.diff().files().map(|f| f.path() ++ "\n").join("")' \
      | sort | uniq -c | sort -nr | head -20

### Is This Project Accelerating or Dying

    jj log --no-graph -r 'ancestors(trunk())' \
      -T 'self.committer().timestamp().format("%Y-%m") ++ "\n"' \
      | sort | uniq -c

1. Treesitter, Lsp, filewatcher, http
1. Terminals
1. Remote backends
1. Help docs and source code
1. Examples of best practices - mini.nvim
1. Competitors
  - tmux, rex, herdr
1. Demos
  - Terminal buffer progress
  - Workspace Picker
  - Static Site Generator
  - Workspace Explorer
  - Skills:
    - Editor State
    - Running Tests
