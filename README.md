# logseq-flake

A Nix flake for the official [Logseq](https://github.com/logseq/logseq) desktop app, with stable, pre-release and nightly channels for x86_64 and arm64 Linux.

It uses Logseq's official, unmodified AppImage. Each file's hash is checked against the `SHA256SUMS.txt` that Logseq publishes with the release, so Nix rejects any other file.

A GitHub Action checks Logseq's releases every 6 hours, test-builds every package on both architectures, and commits the new versions. You get them on your next `nix flake update`.

## Quick try

No install needed:

```sh
nix run github:gravesxe/logseq-flake                    # stable
nix run github:gravesxe/logseq-flake#logseq-prerelease  # pre-release
nix run github:gravesxe/logseq-flake#logseq-nightly     # nightly
```

## Packages

| Package | Channel | What it tracks |
| --- | --- | --- |
| `default` / `logseq` | stable | GitHub's "latest" release. **Most people want this one.** |
| `logseq-prerelease` | pre-release | The newest release of any kind, stable or pre-release (same as stable when nothing newer exists). Excludes nightly. |
| `logseq-nightly` | nightly | Logseq's rolling `nightly` release, versioned like `2.0.2-unstable-2026-11-22`. |

Each package is built for `x86_64-linux` and `aarch64-linux` (Nix's name for arm64), as long as the release includes an AppImage for that architecture. All three install the same `logseq` command and desktop entry, so install only one at a time.

## Requirements

- Linux on x86_64 or arm64.
- Nix 2.19 or newer, with flakes enabled. Check with `nix --version`.
  - **NixOS:** add `nix.settings.experimental-features = [ "nix-command" "flakes" ];` to your configuration.
  - **Other distros:** add `experimental-features = nix-command flakes` to `~/.config/nix/nix.conf`.

## Install on NixOS

### 1. Add the input

In your `flake.nix`, add `logseq` alongside your other inputs, and pass `inputs` to your modules with `specialArgs`. Without `specialArgs`, the module snippets below fail with `undefined variable 'inputs'`.

```nix
# flake.nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    logseq = {
      url = "github:gravesxe/logseq-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, ... }@inputs: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {  # "myhost" = your host name
      specialArgs = { inherit inputs; };
      modules = [ ./configuration.nix ];
    };
  };
}
```

If you use Home Manager as a NixOS module, also set `home-manager.extraSpecialArgs = { inherit inputs; };`.

### 2. Add the package

Pick **one** of these:

```nix
# configuration.nix: system-wide, for all users
{ pkgs, inputs, ... }:
{
  environment.systemPackages = [
    inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
```

```nix
# home.nix: Home Manager, for your user only
{ pkgs, inputs, ... }:
{
  home.packages = [
    inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
```

For another channel, replace `.default` with `.logseq-prerelease` or `.logseq-nightly`.

### 3. Rebuild

Run this from the directory with your `flake.nix`. `<your-host>` is the name under `nixosConfigurations`, which is usually your hostname.

```sh
sudo nixos-rebuild switch --flake .#<your-host>
```

If you use standalone Home Manager, run `home-manager switch --flake .#<your-user>` instead.

## Install on other Linux distros

1. Install Nix with the [official installer](https://nixos.org/download/) or the [Determinate Systems installer](https://determinate.systems/nix-installer/). Both work on Ubuntu, Fedora, Arch, Debian and most other distros.
2. Enable flakes (see [Requirements](#requirements)).
3. Install Logseq:

   ```sh
   nix profile install github:gravesxe/logseq-flake
   ```

   Add `#logseq-prerelease` or `#logseq-nightly` to the end for another channel.

The package includes the libraries Logseq needs, so it doesn't depend on your distro's libraries. It installs a desktop entry, so Logseq appears in your app launcher. If it doesn't appear, log out and back in. The desktop entry also registers `logseq://` links.

## Updating and uninstalling

**NixOS / Home Manager:**

```sh
nix flake update logseq                          # fetch the newest version
sudo nixos-rebuild switch --flake .#<your-host>  # or: home-manager switch ...
```

To uninstall, remove the package line, rebuild, and optionally remove the input.

**Other distros:**

```sh
nix profile list               # find the entry name
nix profile upgrade --all      # update
nix profile remove <name>      # uninstall
```

To switch channels, remove the current entry, then install the other one.

Nothing updates on its own. Run the update commands when you want the new version, or schedule them with a timer.

## Limitations

- **Nightly can break briefly.** Logseq replaces the nightly files without changing the tag. For up to about 6 hours after a new nightly, until the Action catches up, fresh installs fail with a hash mismatch. Wait for the next update and run `nix flake update logseq` again, or use stable. Stable and pre-release files never change, so they're not affected.
- **Linux only.** macOS and Windows aren't packaged.
- **Logseq's built-in updater is off.** It only works when Logseq runs as a bare AppImage. Update with Nix instead.
- **Wayland warning.** Logseq prints a harmless message that Wayland "is not compatible with Vulkan". Ignore it.

## For maintainers and forks

### How it works

| File | Purpose |
| --- | --- |
| `flake.nix` | Exposes the packages for each architecture. |
| `package.nix` | Extracts the AppImage and wraps it with `appimageTools`, adding the desktop entry and icon. |
| `sources.json` | For each channel: the version, release tag, and each architecture's file name and hash. Written only by `update.sh`. |
| `update.sh` | Reads the three releases and their `SHA256SUMS.txt`, then rewrites `sources.json`. |
| `.github/workflows/update.yml` | Runs `update.sh` every 6 hours (and on demand). Builds all packages on x86_64 and arm64 runners, and pushes only if both pass. |

### Running the workflow in a fork

Set **Settings → Actions → General → Workflow permissions** to **Read and write permissions**, so the workflow can push its commit.

The arm64 build uses GitHub's `ubuntu-24.04-arm` runner, which is free for public repositories. For a private fork, change it or remove that matrix entry.

Run it by hand with `gh workflow run update-logseq`, or wait for the schedule.

### Updating locally

```sh
./update.sh          # set GITHUB_TOKEN to avoid GitHub API rate limits
nix build .#logseq   # confirm it builds
```

## Licence

- This flake (the Nix files, update script and workflow) is licensed under the [MIT License](LICENSE).
- Logseq itself is developed by the [Logseq team](https://github.com/logseq/logseq) and licensed under [AGPL-3.0](https://github.com/logseq/logseq/blob/master/LICENSE.md).
