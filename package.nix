# One Logseq package: a project ("logseq" or "og"), a version recorded in sources.json, and the
# current system. Picks the builder that matches the asset kind for that system.
#
# Pin a version with .override: (pkgs.callPackage ./package.nix {...}).override { version = "1.0.0"; }
{
  lib,
  stdenv,
  fetchurl,
  unzip,
  appimageTools,
  buildFHSEnv,
  project,
  version,
}:
let
  system = stdenv.hostPlatform.system;
  sources = lib.importJSON ./sources.json;

  projects = {
    logseq = {
      pname = "logseq";
      appName = "Logseq";
      desktopName = "Logseq";
      repo = "logseq/logseq";
      homepage = "https://github.com/logseq/logseq";
    };
    og = {
      pname = "logseq-og";
      appName = "Logseq-OG";
      desktopName = "Logseq OG";
      repo = "logseq/og";
      homepage = "https://github.com/logseq/og";
    };
  };
  p = projects.${project} or (throw "package.nix: unknown project '${project}'");

  # Only releases that publish something for this system can be built here.
  supported = lib.filterAttrs (_: r: r.assets ? ${system}) sources.${project}.releases;
  release =
    supported.${version} or (throw ''
      ${p.pname}: no recorded release '${version}' for ${system}.
      Available: ${lib.concatStringsSep ", " (lib.attrNames supported)}
    '');
  asset = release.assets.${system};

  src = fetchurl {
    url = "https://github.com/${p.repo}/releases/download/${release.tag}/${asset.file}";
    inherit (asset) hash;
  };
  meta = {
    description = "${p.desktopName}, packaged from the official ${p.repo} release";
    homepage = p.homepage;
    license = lib.licenses.agpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = p.pname;
    platforms = [ system ];
  };

  args = {
    inherit
      lib
      p
      version
      src
      meta
      ;
  };
in
if asset.kind == "appimage" then
  import ./build/appimage.nix (args // { inherit appimageTools; })
else if asset.kind == "linux-zip" then
  import ./build/linux-zip.nix (
    args
    // {
      inherit
        stdenv
        unzip
        buildFHSEnv
        appimageTools
        ;
    }
  )
else if asset.kind == "darwin-zip" then
  import ./build/darwin-zip.nix (args // { inherit stdenv unzip; })
else
  throw "package.nix: unknown asset kind '${asset.kind}'"
