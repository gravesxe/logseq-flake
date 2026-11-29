{
  description = "Logseq desktop app, auto-updated from GitHub releases";
  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };
  };
  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      packages = {
        ${system} = {
          default = pkgs.callPackage ./package.nix { };
          logseq = self.packages.${system}.default;
        };
      };
    };
}
