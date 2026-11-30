use packages/package_managers.nu
use packages/packages.nu
use ../misc/wsl.nu *
use cmds/dotnet_sdk.nu *

let managers = package_managers

def get-manager [name: string] {
  $managers | where name == $name | first
}

def is-single []: list<any> -> bool {
  length | let length
  $length == 1
}

def split-whitespace []: [string -> list<string>, nothing -> list<string>] {
  let input = $in | default ''

  $input | str trim | split row --regex '\s+'
}

def parse-install-cmd [cmd: string, packages: list<string>]: nothing -> list<string> {
  if ($cmd | str contains "{}") {
      let packages = $packages | str join " "
      $cmd | str replace "{}" $packages | split-whitespace
  } else {
     let $cmd = $cmd | split-whitespace
     [...$cmd, ...$packages]
  }
}

# a failure is printed and skipped so the remaining packages and managers still run
# exit codes in ok_exit_codes are not failures
def run-manager [manager: string, args: list<string>, use_sudo: bool = false, ok_exit_codes: list<int> = []] {
  try {
    if $use_sudo {
      ^sudo $manager ...$args
    } else {
      ^$manager ...$args
    }
  } catch {|err|
    if $err.exit_code? not-in $ok_exit_codes {
      print $"($manager) ($args | str join ' ') failed: ($err.msg)"
    }
  }
}

def install-packages [manager: any, containers: list<string>, packages: list<string>, use_windows_exe = false] {
  let manager = get-manager $manager
  let add_container_args = $manager.add_container_cmd | split-whitespace
  let install_multiple = $manager.install_multiple
  let install_cmd = $manager.install_cmd
  let name = $manager.name
  let use_sudo = $manager.sudo
  let ok_exit_codes = $manager.ok_exit_codes
  let manager = if $use_windows_exe {
    $manager.windows_exe
  } else {
    $manager.name
  }

  # manager has no windows version
  if $manager == null {
    print $"skipping ($name), no windows exe: ($packages | str join ' ')"
    return
  }

  for container in $containers {
    run-manager $manager [...$add_container_args $container]
  }

  if ($packages | is-not-empty) {
    print $"installing from ($manager)"
    print $"packages ($packages | str join ' ')"
    if $install_multiple {
      let install_cmd = parse-install-cmd $install_cmd $packages
      run-manager $manager $install_cmd $use_sudo $ok_exit_codes
    } else {
      for package in $packages {
        let install_cmd = parse-install-cmd $install_cmd [$package]
        run-manager $manager $install_cmd $use_sudo $ok_exit_codes
      }
    }
  } else {
    print $"no packages found for ($manager)"
  }
}

def create-pkg-row [manager: string, package: string, container?: string] {
  {
    manager: $manager
    package: $package
    container: $container
  }
}

# expected input: manager | manager=altname | manager=container;altname | manager=container;altname@version
# quirk: have to define altname if include container
def parse-pkg-row [package: string, input?: string] {
  if ($input | is-empty) { return }
  let input = $input | split row "="
  let manager = $input | first

  if ($input | is-single) {
    let result = create-pkg-row $manager $package
    return $result
  }

  let source = $input | get 1 | split row ';'

  if ($source | is-single) {
    let altname = $source | first
    let result = create-pkg-row $manager $altname
    return $result
  }

  let container = $source | first
  let altname = $source | get 1

  create-pkg-row $manager $altname $container
}

def get-package-column [] {
  match $nu.os-info {
    { name: macos } => "srcMac"
    { family: unix } => "srcUnix"
    _ => "srcWindows"
  }
}

def group_packages [src_col: string] {
  (packages
    | each {|pkg|
        let src = $pkg | get $src_col
        parse-pkg-row $pkg.name $src | if $in != null { insert name $pkg.name }
      }
    | group-by manager --prune --to-table
  )
}

def is-deb-installed [name: string]: nothing -> bool {
  let result = ^dpkg-query -W -f '${Status}' $name | complete
  $result.exit_code == 0 and ($result.stdout | str contains "install ok installed")
}

# apt only installs a .deb from a local path, so download urls first.
# skip ones already installed, apt upgrade handles those
def resolve-deb-url [item: record]: nothing -> any {
  if not ($item.package | str starts-with "https://") { return $item.package }
  if (is-deb-installed $item.name) { return null }

  let path = mktemp --tmpdir --suffix .deb
  print $"downloading ($item.package)"
  http get --raw $item.package | save --force $path
  # let apt's sandbox user read it
  chmod 644 $path
  $path
}

def install_grouped_packages [$grouped_packages: any, use_windows_exe: bool = false] {
  for group in $grouped_packages {
    let manager = $group.manager
    let containers = $group.items | get container | where $it != null | uniq
    let packages = if $manager == "apt" {
      $group.items | each {|item| resolve-deb-url $item } | compact | uniq
    } else {
      $group.items | get package | uniq
    }

    install-packages $manager $containers $packages $use_windows_exe
  }
}

export def "install packages" [
  --windows # under wsl, also install the windows packages
] {
  let src_col = get-package-column
  let grouped_packages = group_packages $src_col

  # before the packages, so dotnet global tools have an sdk new enough to install
  install dotnet-sdk

  install_grouped_packages $grouped_packages

  if $windows and not (is_wsl) {
    print "--windows only applies under wsl. skipping"
  } else if $windows {
    print ("installing wsl")
    let grouped_packages = group_packages srcWindows
    install_grouped_packages $grouped_packages true
  }
}

def upgrade-all [manager: any, bin_col = "name"] {
  let bin = $manager | get $bin_col
  # manager has no windows version
  if $bin == null { return }
  # manager is upgraded elsewhere (apt)
  if $manager.upgrade_all_cmd == null { return }

  let found = which $bin
  if ($found | is-empty) { return }

  # wsl can see the windows PATH, so leave programs on windows drives to the windows_exe pass
  if $bin_col == "name" and (is_wsl) and ($found.path.0 =~ '^/mnt/[a-z]/') { return }

  let cmd = $manager.upgrade_all_cmd | split-whitespace
  print $"upgrading packages from ($bin)"

  run-manager $bin $cmd
}

# updates vim.pack plugins without the confirmation buffer. writes neovim/nvim-pack-lock.json
def upgrade-nvim-plugins [] {
  if (which nvim | is-empty) { return }
  print "upgrading neovim plugins"
  run-manager nvim [--headless -c "lua vim.pack.update(nil, { force = true })" -c qa]
}

# one elevated powershell runs every windows upgrade, so uac prompts once instead of once per app.
# called through gsudo.exe, not windows' built-in sudo: built-in sudo here opens a new window that hides the output.
# without gsudo, fall back to upgrading each manager unelevated
def upgrade-windows [] {
  if (which gsudo.exe | is-empty) {
    print "gsudo not found. upgrading windows packages unelevated, expect a uac prompt per app"
    for manager in $managers {
      upgrade-all $manager "windows_exe"
    }
    return
  }

  let cmds = (
    $managers
    | where windows_exe != null and upgrade_all_cmd != null
    | each {|manager| $"($manager.name) ($manager.upgrade_all_cmd)" }
  )

  print $"upgrading windows packages in one elevated shell: ($cmds | str join '; ')"
  run-manager gsudo.exe [powershell.exe -NoProfile -Command ($cmds | str join '; ')]
}

# TODO handle pnpm / pnpm.exe, dotnet / dotnet.exe
export def "install upgrades" [
  --windows # under wsl, also upgrade the windows packages (scoop, winget)
] {
  if ($nu.os-info.name == 'linux') {
    print "upgrading system packges. need sudo priveledges"
    sudo apt update; sudo apt upgrade -y
  }

  # before the managers, so "dotnet tool update" has the latest sdk
  install dotnet-sdk

  for manager in $managers {
    upgrade-all $manager
  }

  # after the managers, so it runs on an nvim they may have just upgraded
  upgrade-nvim-plugins

  if $windows and not (is_wsl) {
    print "--windows only applies under wsl. skipping"
  } else if $windows {
    upgrade-windows
  }
}
