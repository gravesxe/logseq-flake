# logseq-flake

A Nix flake that packages the official [Logseq](https://github.com/logseq/logseq) desktop app from its GitHub release AppImage, and keeps itself up to date.

A GitHub Action checks for a new Logseq release every day. When one appears, it updates `version.json`, builds the package to confirm it works, and commits the change to `main`. Anyone using this flake gets the new version on their next `nix flake update`. Nobody has to maintain the package by hand.

## Description

For the GitHub repo "About" box:

> Nix flake for the official Logseq desktop app, auto-updated daily from GitHub releases.

## What's in the flake

| File | Purpose |
| --- | --- |
| `flake.nix` | Exposes `packages.x86_64-linux.default` (also `.logseq`). |
| `package.nix` | Extracts the AppImage and wraps it with `appimageTools`. Adds a `.desktop` entry and icon. |
| `version.json` | The pinned `version` and SRI `hash`. Updated only by `update.sh`. |
| `update.sh` | Reads the latest non-prerelease release and its `SHA256SUMS.txt`, then rewrites `version.json`. |
| `.github/workflows/update.yml` | Runs `update.sh` daily (and on demand), builds, and pushes the change. |

Only Logseq's official, unmodified AppImage is used. The hash is checked against the release's published `SHA256SUMS.txt`, so Nix rejects any other file.

## Requirements

- Linux on **x86_64**. The flake doesn't build for arm64 yet (see [Limitations](#limitations)).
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

To pull in the newest Logseq release, update the input and rebuild:

```fish
nix flake update logseq
sudo nixos-rebuild switch --flake .#<your-host>
```

### Option 2: Run it without installing

```fish
nix run github:gravesxe/logseq-flake
```

### Option 3: Install it into your user profile

```fish
nix profile install github:gravesxe/logseq-flake
```

Upgrade later with `nix profile upgrade logseq`.

## Usage on other Linux distributions

You need Nix installed. The [Determinate Systems installer](https://determinate.systems/nix-installer/) or the [official installer](https://nixos.org/download/) both work on Ubuntu, Fedora, Arch, Debian, and most other distributions.

Then use any of the commands above, for example:

```bash
nix profile install github:gravesxe/logseq-flake
```

The package is a wrapped AppImage. It brings its own sandbox (`bubblewrap`) and runtime libraries, so it doesn't depend on the host's libraries. It's also installed as a desktop entry, so it appears in your application launcher.

The app registers the `logseq://` URL scheme in its `.desktop` file. Make sure that file is visible to your desktop (for example, it's in `~/.nix-profile/share/applications`, which most desktops read).

## Auto-updates

- **On NixOS / Home Manager:** Logseq only updates when you run `nix flake update logseq`. The flake itself is always up to date within a day of a Logseq release.
- **Automatic installs** aren't done by this flake. Use your own schedule, for example a weekly `nix flake update` in a timer.

## Running the update workflow yourself

If you fork this repo, the workflow needs two settings in GitHub:

1. Go to **Settings → Actions → General → Workflow permissions** and choose **Read and write permissions**, so the workflow can push its commit.
2. Trigger it by hand with `gh workflow run update-logseq`, or wait for the daily schedule.

To update locally without the workflow:

```bash
./update.sh          # set GITHUB_TOKEN for higher GitHub API rate limits
nix build .#logseq   # confirm it builds
```

## Limitations

- **x86_64 Linux only.** Logseq also publishes an arm64 AppImage. Supporting it needs a second hash in `version.json` and a second entry in `flake.nix`.
- **Stable releases only.** `update.sh` uses GitHub's "latest release", which skips nightly and pre-release builds.
- **The app's own updater is turned off.** Logseq's built-in updater only works for AppImages it runs directly, so this package disables it. Use Nix to update.
- **Wayland note.** On Wayland, Logseq prints a harmless warning that `--ozone-platform=wayland` isn't compatible with Vulkan. You can ignore it.

## Credits and licence

- Logseq is developed by the [Logseq team](https://github.com/logseq/logseq) and is licensed under AGPL-3.0.
- This flake is licensed under the same terms as the packaged software, AGPL-3.0.
