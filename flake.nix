{
  description = "Logseq and Logseq OG desktop apps, auto-updated from GitHub releases";
  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };
    # Intel macOS was dropped from nixpkgs unstable. 26.05 is the last release that supports it,
    # with security fixes until the end of 2026. Used for x86_64-darwin only.
    nixpkgs-darwin = {
      url = "github:nixos/nixpkgs/nixpkgs-26.05-darwin";
    };
  };
  outputs =
    { nixpkgs, nixpkgs-darwin, ... }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      # Package name prefix per project
      prefixes = {
        logseq = "logseq";
        og = "logseq-og";
      };
      # Channel -> package name suffix
      channelSuffixes = {
        stable = "";
        prerelease = "-prerelease";
        nightly = "-nightly";
      };
      # "2.0.1" -> "2_0_1", "1.0.1-unstable-2026-11-23" -> "1_0_1_unstable_2026_11_23"
      attrVersion = lib.replaceStrings [ "." "-" ] [ "_" "_" ];

      forSystem =
        system:
        let
          # Each system has its own sources file, so systems update independently.
          sources = lib.importJSON ./sources/${system}.json;
          pkgsSet = if system == "x86_64-darwin" then nixpkgs-darwin else nixpkgs;
          pkgs = pkgsSet.legacyPackages.${system};
          build = project: version: pkgs.callPackage ./package.nix { inherit project version; };

          packagesFor =
            project:
            let
              prefix = prefixes.${project};
              channels = sources.${project}.channels;
              byChannel = lib.mapAttrs' (
                channel: suffix: lib.nameValuePair "${prefix}${suffix}" channels.${channel}
              ) channelSuffixes;
              byVersion = lib.mapAttrs' (
                version: _: lib.nameValuePair "${prefix}-${attrVersion version}" version
              ) sources.${project}.releases;
            in
            lib.mapAttrs (_: version: build project version) (byVersion // byChannel);

          all = packagesFor "logseq" // packagesFor "og";
        in
        all // { default = all.logseq; };
    in
    {
      packages = lib.genAttrs systems forSystem;
    };
}
