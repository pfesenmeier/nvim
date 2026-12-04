# Runs nvim with the environment nushell sets up in env.nu.
# Started by bin/nvim-nu, which loads env.nu first.
def --wrapped main [...args] { exec nvim ...$args }
