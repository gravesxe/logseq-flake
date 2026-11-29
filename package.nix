{ lib, appimageTools, fetchurl }:
let
  info = lib.importJSON ./version.json;
  pname = "logseq";
  inherit (info) version;
  src = fetchurl {
    url = "https://github.com/logseq/logseq/releases/download/${version}/Logseq-linux-x86_64-${version}.AppImage";
    inherit (info) hash;
  };
  contents = appimageTools.extractType2 { inherit pname version src; };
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
    description = "Privacy-first, open-source platform for knowledge management and collaboration";
    homepage = "https://github.com/logseq/logseq";
    license = lib.licenses.agpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "logseq";
    platforms = [ "x86_64-linux" ];
  };
}
