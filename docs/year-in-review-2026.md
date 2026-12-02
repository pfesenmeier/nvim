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

## Adopting New Tech

- New Version Control UI - jjui
- MiniMax
  - rewrite of config
  - started unit testing
- Neovim 0.12
  - :connect command
  - builtin package manager (previous paq, Lazyvim)
- zoxide
- pnpm for install node, npm, more secure defaults

## Projects

### How to Juggle Multiple Projects

- Nushell Jobs
- Windows Terminal + Tmux
- Move everything inside neovim

### How to Handle Multiple Installs

- previous: lose scripts, csv, lua tables
- nushell table

### Integrating TUIs into the editor using Terminal tricks

- 'go to file' shortcut through jjui (remote send)
- clickable links in claude code (skill terminal sequence)
- agent status in bufline, notification (terminal code listers)

### Keeping up with Claude Code and Herdr

- Workspaces explorer / agent hub
- Skills:
    - Querying editor
    - Running tests and long-running processes in a separate pane

### Capabilities

1. Treesitter, Lsp, filewatcher, http
1. Terminals
1. Remote backends

### Lessons Learned

Sources of context:
1. Neovim + mini help docs and source code
1. Learning new ui patterns from others in the space:
  - tmux, rex, herdr
