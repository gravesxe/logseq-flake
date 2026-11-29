# logseq-flake

A Nix flake that packages the official [Logseq](https://github.com/logseq/logseq) desktop app from its GitHub release AppImage, and keeps itself up to date.

It offers three release channels (stable, pre-release and nightly) for both x86_64 and arm64 Linux.

A GitHub Action checks Logseq's releases every 6 hours. When anything changes, it updates `sources.json`, builds every package on both architectures to confirm they work, and commits the change to `main`. Anyone using this flake gets the new versions on their next `nix flake update`. Nobody has to maintain the package by hand.

## Packages

| Package | Channel | What it tracks |
| --- | --- | --- |
| `default` / `logseq` | stable | GitHub's "latest" release. Never a pre-release. |
| `logseq-prerelease` | pre-release | The newest release of any kind, stable or pre-release. Matches stable when no pre-release is newer. The rolling nightly is excluded. |
| `logseq-nightly` | nightly | Logseq's rolling `nightly` release. Versioned as `<base>-unstable-<date>`, e.g. `2.0.2-unstable-2026-11-22`. |

Each package exists for `x86_64-linux` and `aarch64-linux`, as long as that release publishes an AppImage for the architecture. The packages all install a `logseq` binary and desktop entry, so install only one of them at a time.

<<<<<<< HEAD
=======
## What's in the flake

| File | Purpose |
| --- | --- |
| `flake.nix` | Exposes the packages above for each architecture. |
| `package.nix` | Extracts the AppImage and wraps it with `appimageTools`. Adds a `.desktop` entry and icon. |
| `sources.json` | Per channel: the version, release tag, and each architecture's AppImage file name and SRI hash. Updated only by `update.sh`. |
| `update.sh` | Reads the three releases and their `SHA256SUMS.txt`, then rewrites `sources.json`. |
| `.github/workflows/update.yml` | Runs `update.sh` every 6 hours (and on demand), builds all packages on x86_64 and arm64 runners, and pushes the change only if both pass. |

Only Logseq's official, unmodified AppImage is used. The hash is checked against the release's published `SHA256SUMS.txt`, so Nix rejects any other file.

## Requirements

- Linux on **x86_64** or **arm64** (aarch64).
- Nix with flakes enabled. If you're not sure, check that `nix flake --help` works. To enable flakes on a non-NixOS system, add this to `~/.config/nix/nix.conf`:

  ```ini
  experimental-features = nix-command flakes
  ```

## Usage on NixOS

### Option 1: Add it as a flake input (recommended)

This is the setup that keeps Logseq updated with your system. In your system flake, add the input:

```nix
# flake.nix
{
  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };
    logseq = {
      url = "github:gravesxe/logseq-flake";
      inputs = {
        nixpkgs = {
          follows = "nixpkgs";
        };
      };
    };
  };
  # ...
}
```

Then add the package to your system or Home Manager configuration. For Home Manager:

```nix
home = {
  packages = [
    inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
};
```

For another channel, use `.logseq-prerelease` or `.logseq-nightly` in place of `.default`.

To pull in the newest Logseq release, update the input and rebuild:

```fish
nix flake update logseq
sudo nixos-rebuild switch --flake .#<your-host>
```

### Option 2: Install system-wide (all users)

This installs Logseq into `environment.systemPackages`, so every user on the machine gets it. It needs the `logseq` input from Option 1, and `inputs` must be available to your modules. Your system flake passes it in with `specialArgs` (as `flake.nix` does above) and your module takes it as an argument:

```nix
# system/logseq.nix (or any module you import)
{ pkgs, inputs, ... }:
{
  environment = {
    systemPackages = [
      inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
```

Make sure the file is imported by your configuration, then rebuild:

```fish
sudo nixos-rebuild switch --flake .#<your-host>
```

Use `.logseq-nightly` or `.logseq-prerelease` in place of `.default` for another channel. The same update rule applies: `nix flake update logseq`, then rebuild.

### Option 3: Run it without installing

```fish
nix run github:gravesxe/logseq-flake                    # stable
nix run github:gravesxe/logseq-flake#logseq-prerelease  # pre-release
nix run github:gravesxe/logseq-flake#logseq-nightly     # nightly
```

### Option 4: Install it into your user profile

```fish
nix profile install github:gravesxe/logseq-flake
```

Add `#logseq-prerelease` or `#logseq-nightly` to the URL for another channel. Upgrade later with `nix profile upgrade --all`, or name the entry shown by `nix profile list`.

## Usage on other Linux distributions

You need Nix installed. The [Determinate Systems installer](https://determinate.systems/nix-installer/) or the [official installer](https://nixos.org/download/) both work on Ubuntu, Fedora, Arch, Debian, and most other distributions.

Then use any of the commands above, for example:

```bash
nix profile install github:gravesxe/logseq-flake
```

The package is a wrapped AppImage. It brings its own sandbox (`bubblewrap`) and runtime libraries, so it doesn't depend on the host's libraries. It's also installed as a desktop entry, so it appears in your application launcher.

The app registers the `logseq://` URL scheme in its `.desktop` file. Make sure that file is visible to your desktop (for example, it's in `~/.nix-profile/share/applications`, which most desktops read).

## Auto-updates

- **On NixOS / Home Manager:** Logseq only updates when you run `nix flake update logseq`. The flake itself is up to date within about 6 hours of a Logseq release.
- **Automatic installs** aren't done by this flake. Use your own schedule, for example a weekly `nix flake update` in a timer.

## Running the update workflow yourself

If you fork this repo, the workflow needs two settings in GitHub:

1. Go to **Settings → Actions → General → Workflow permissions** and choose **Read and write permissions**, so the workflow can push its commit.
2. The arm64 build uses GitHub's `ubuntu-24.04-arm` runner. That runner is free for public repositories. For a private fork, change it or remove that matrix entry.
3. Trigger it by hand with `gh workflow run update-logseq`, or wait for the 6-hourly schedule.

To update locally without the workflow:

```bash
./update.sh          # set GITHUB_TOKEN for higher GitHub API rate limits
nix build .#logseq   # confirm it builds
```

## Limitations

- **Nightly can break briefly.** Logseq replaces the nightly files in place under the same tag. Between a new nightly appearing and the next update run (at most about 6 hours), a machine that doesn't already have that build fails with a hash mismatch. Stable and pre-release aren't affected, because their files never change.
- **Linux only.** macOS and Windows aren't packaged.
- **The app's own updater is turned off.** Logseq's built-in updater only works for AppImages it runs directly, so this package disables it. Use Nix to update.
- **Wayland note.** On Wayland, Logseq prints a harmless warning that `--ozone-platform=wayland` isn't compatible with Vulkan. You can ignore it.

## Credits and licence

- Logseq is developed by the [Logseq team](https://github.com/logseq/logseq) and is licensed under AGPL-3.0.
- This flake is licensed under the same terms as the packaged software, AGPL-3.0.
