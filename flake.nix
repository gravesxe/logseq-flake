{
  description = "Logseq desktop app, auto-updated from GitHub releases";
  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };
  };
  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      sources = lib.importJSON ./sources.json;
      # Package attribute name -> release channel in sources.json
      channels = {
        logseq = "stable";
        logseq-prerelease = "prerelease";
        logseq-nightly = "nightly";
      };
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      # Only expose a channel on a system it ships an AppImage for.
      forSystem =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          available = lib.filterAttrs (_: channel: sources.${channel}.assets ? ${system}) channels;
          built = lib.mapAttrs (_: channel: pkgs.callPackage ./package.nix { inherit channel; }) available;
        in
        built // lib.optionalAttrs (built ? logseq) { default = built.logseq; };
    in
    {
      packages = lib.genAttrs systems forSystem;
    };
}
