# installs the dotnet sdk into ~/.dotnet with microsoft's install script (see dotnet/env.nu for PATH)
# windows gets the sdk from winget instead (see packages.nu)

# bump when a new major version ships. global tools like csharp-ls follow the latest major
const channel = "11.0"

# rerunning installs the newest patch for the channel. sdks already installed are skipped
export def "install dotnet-sdk" [
  --channel: string = $channel # major.minor, e.g. 10.0
] {
  if $nu.os-info.family == 'windows' {
    print "skipping dotnet sdk, windows installs it from winget"
    return
  }

  let script = mktemp --tmpdir --suffix .sh
  print $"installing dotnet sdk ($channel)"
  http get --raw https://dot.net/v1/dotnet-install.sh | save --force $script
  try {
    ^bash $script --channel $channel --install-dir ($nu.home-dir | path join .dotnet)
  } catch {|err|
    print $"dotnet sdk install failed: ($err.msg)"
  }
  rm $script
}
