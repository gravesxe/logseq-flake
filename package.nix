{
  lib,
  stdenv,
  appimageTools,
  fetchurl,
  channel,
}:
let
  release = (lib.importJSON ./sources.json).${channel};
  asset = release.assets.${stdenv.hostPlatform.system};
  pname = "logseq";
  inherit (release) version;
  src = fetchurl {
    url = "https://github.com/logseq/logseq/releases/download/${release.tag}/${asset.file}";
    inherit (asset) hash;
  };
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;
  extraInstallCommands = ''
    install -Dm444 ${contents}/logseq.desktop $out/share/applications/logseq.desktop
    substituteInPlace $out/share/applications/logseq.desktop \
      --replace-fail 'Exec=AppRun %U' 'Exec=logseq %U'
    cp -r ${contents}/usr/share/icons $out/share/
  '';
  meta = {
    description = "Privacy-first, open-source platform for knowledge management and collaboration (${channel} channel)";
    homepage = "https://github.com/logseq/logseq";
    license = lib.licenses.agpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "logseq";
    platforms = builtins.attrNames release.assets;
  };
}
