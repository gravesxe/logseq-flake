# logseq-flake

A Nix flake for two desktop apps from the [Logseq](https://github.com/logseq/logseq) family:

- **Logseq**: the current app, with a graph database (2.x).
- **Logseq OG**: the previous file-based app, where notes are plain Markdown files on disk. Use this if you want file-based graphs. It's from [logseq/og](https://github.com/logseq/og).

Both are built from the apps' official, unmodified release files. Each file's Nix hash is the sha256 digest GitHub records when the file is uploaded, so Nix rejects any other file. Where the Logseq team also publishes a checksum, the digest must match it: `SHA256SUMS.txt` for Linux, and `latest-*-mac.yml` for Logseq's stable and pre-release macOS files. Files with no upstream checksum are marked `"verified": false` in `sources/<system>.json` (see [Limitations](#limitations)).

A GitHub Action checks both projects every 6 hours. Each system updates, test-builds and commits on its own, so a failure on one system never blocks the others. You get new versions on your next `nix flake update`.

## Quick try

No install needed:

```sh
nix run github:gravesxe/logseq-flake                     # Logseq, stable
nix run github:gravesxe/logseq-flake#logseq-og           # Logseq OG, stable
```

## Packages

Supported systems: `x86_64-linux`, `aarch64-linux`, `x86_64-darwin` (Intel Mac), `aarch64-darwin` (Apple Silicon).

**Channels** (these move as new releases appear):

| Package | Tracks |
| --- | --- |
| `logseq` (also `default`) | Logseq's latest stable release |
| `logseq-prerelease` | Newest Logseq release of any kind, stable or pre-release |
| `logseq-nightly` | Logseq's rolling nightly build |
| `logseq-og` | Logseq OG's latest stable release |
| `logseq-og-prerelease` | Newest Logseq OG release of any kind |
| `logseq-og-nightly` | Logseq OG's rolling nightly build |

**Pinned versions**: every recorded release is also available by version, with dots replaced by underscores:

- `logseq-2_0_1`, `logseq-2_0_2`
- `logseq-og-1_0_0`

Logseq has release history from 2.0.1, and Logseq OG from 1.0.0. Older Logseq 0.x releases use different file names and aren't recorded.

Each package installs one command: `logseq` or `logseq-og`. The two apps can be installed together. Both register the `logseq://` link handler, so only one can be your default.

Not every system gets every package. A package only exists on a system if its release includes a build for that system.

## Requirements

- Linux (x86_64 or arm64), or macOS (Intel or Apple Silicon).
- Nix with flakes enabled. Check with `nix --version` (2.19 or newer).
  - **NixOS:** add `nix.settings.experimental-features = [ "nix-command" "flakes" ];` to your configuration.
  - **Other systems:** add `experimental-features = nix-command flakes` to `~/.config/nix/nix.conf`.

## Install on NixOS

### 1. Add the input

In your `flake.nix`, add `logseq` alongside your other inputs, and pass `inputs` to your modules with `specialArgs`. Without `specialArgs`, the module examples below fail with `undefined variable 'inputs'`.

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

Pick one. Replace last `logseq` with `logseq-og` for Logseq OG, and use a channel or pinned name from the list above.

```nix
# configuration.nix: system-wide, for all users
{ pkgs, inputs, ... }:
{
  environment.systemPackages = [
    inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.logseq
  ];
}
```

```nix
# home.nix: Home Manager, for your user only
{ pkgs, inputs, ... }:
{
  home.packages = [
    inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.logseq
  ];
}
```

### 3. Rebuild

From the directory with your `flake.nix`:

```sh
sudo nixos-rebuild switch --flake .#myhost     # replace myhost with your host name
```

For standalone Home Manager, run `home-manager switch --flake .#<your-user>` instead.

## Install on macOS

Install Nix with the [Determinate Systems installer](https://determinate.systems/nix-installer/), which enables flakes by default. Then install the package:

```sh
nix profile install github:gravesxe/logseq-flake#logseq
```

Logseq is then available as the `logseq` command. Add `-og` to the name for Logseq OG. The app bundle is in `~/.nix-profile/Applications/`.

## Install on other Linux distros

1. Install Nix with the [official installer](https://nixos.org/download/) or the [Determinate Systems installer](https://determinate.systems/nix-installer/). Both work on Ubuntu, Fedora, Arch, Debian and most other distros.
2. Enable flakes (see [Requirements](#requirements)).
3. Install:

   ```sh
   nix profile install github:gravesxe/logseq-flake#logseq
   ```

The package includes the libraries Logseq needs, so it doesn't depend on your distro's libraries. It installs a desktop entry, so the app appears in your launcher. If it doesn't appear, log out and back in.

## Pinning a version

Pick any version from the [Pinned versions](#packages) list.

From the command line:

```sh
nix run github:gravesxe/logseq-flake#logseq-og-1_0_0
```

In a NixOS or Home Manager configuration, use `.override` to choose the version:

```nix
inputs.logseq.packages.${pkgs.stdenv.hostPlatform.system}.logseq-og.override {
  version = "1.0.0";
}
```

An unknown version fails at build time and lists the versions available on your system.

## Updating and uninstalling

**NixOS / Home Manager:** run `nix flake update logseq`, then rebuild. Nothing updates on its own.

**Other systems:**

```sh
nix profile list                  # find the entry name
nix profile upgrade --all         # update
nix profile remove <name>         # uninstall
```

To switch from Logseq to Logseq OG, remove one and install the other.

## Limitations

- **Nightly builds can break briefly.** Logseq replaces its nightly files without changing the tag. For up to about 6 hours after a new nightly, fresh installs of the previous build fail with a hash mismatch. Wait for the next update and run `nix flake update logseq` again, or use the stable channel. Old nightlies can't be pinned, because upstream removes them. Stable and pre-release files never change, so they're not affected.
- **Some macOS files have no upstream checksum.** Logseq OG publishes no macOS checksums, and nightly macOS files are named differently from upstream's checksum file. These rely on GitHub's digest alone and are recorded with `"verified": false`. GitHub's digest proves the file is the one uploaded to the release. It can't tell a bad upload from a good one.
- **All checksums come from the same GitHub release as the files.** They protect against corrupted or swapped downloads, not against a compromised release. The update workflow commits new versions automatically, without a person reviewing them.
- **macOS and aarch64 Linux are built in CI but haven't been launched on real hardware.** In CI, every macOS bundle's Apple code signature verifies after unpacking. The Logseq OG aarch64 Linux package is built from a zip rather than an AppImage. It's tested on x86_64 only.
- **The Intel Mac build uses nixpkgs 26.05.** Current nixpkgs has dropped Intel Macs. 26.05 is the last release that supports them, and it gets security fixes until the end of 2026. Every other system uses current nixpkgs.
- **Wayland warning.** Logseq prints a harmless message that Wayland "is not compatible with Vulkan". Ignore it.
- **Logseq's built-in updater is turned off.** It only works when Logseq runs as a bare AppImage. Update with Nix instead.

## For maintainers and forks

### How it works

| File | Purpose |
| --- | --- |
| `flake.nix` | Exposes the packages for each system, with channel names and version names. |
| `package.nix` | Picks the release for the requested project and version, then uses the matching builder. |
| `build/appimage.nix` | Linux AppImage builds (x86_64 for both apps). |
| `build/linux-zip.nix` | Linux zip builds (Logseq OG aarch64). Runs the app in the same FHS environment appimageTools uses. |
| `build/darwin-zip.nix` | macOS builds. Unpacks the `.app` bundle and adds a `bin/` command. |
| `sources/<system>.json` | One file per system. Every recorded release for both projects that has a build for that system, with file names and hashes. Written only by `update.sh`. Old releases are kept. |
| `update.sh <system>` | Reads the GitHub releases, takes each file's hash from GitHub's digest, cross-checks it against upstream's checksums, and updates that system's file. Recorded releases are re-checked on every run, so a file replaced upstream stops the update. |
| `.github/workflows/update.yml` | Every 6 hours, one job per system runs `update.sh`. If the file changed, the job builds the channel packages and then commits its own file. A job that fails commits nothing and doesn't affect the others. A keepalive job adds an empty commit when the last commit is over 45 days old, because GitHub turns off scheduled workflows in a public repo after 60 days without activity. |

### Running the workflow in a fork

Set **Settings → Actions → General → Workflow permissions** to **Read and write permissions**, so the workflow can push its commit.

The workflow uses four runners: `ubuntu-latest`, `ubuntu-24.04-arm`, `macos-latest`, and `macos-15-intel`. Public repositories get them free. For a private fork, check that these runners are available to you, or remove the ones you don't need.

Run it by hand with `gh workflow run update-logseq`, or wait for the schedule. To build every package on every runner, including pinned versions, run `gh workflow run update-logseq -f build_all=true`.

### Updating locally

```sh
./update.sh x86_64-linux   # set GITHUB_TOKEN to avoid GitHub API rate limits
nix build .#logseq         # confirm it builds
```

## Licence

- This flake (the Nix files, update script and workflow) is licensed under the [MIT License](LICENSE).
- Logseq is developed by the [Logseq team](https://github.com/logseq/logseq) and licensed under [AGPL-3.0](https://github.com/logseq/logseq/blob/master/LICENSE.md).
- Logseq OG is developed in [logseq/og](https://github.com/logseq/og), and is also AGPL-3.0.
