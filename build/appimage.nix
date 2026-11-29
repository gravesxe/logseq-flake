# Linux x86_64 (and aarch64 where upstream ships an AppImage): run the AppImage through appimageTools.
{
  lib,
  appimageTools,
  p,
  version,
  src,
  meta,
}:
let
  contents = appimageTools.extract {
    inherit version src;
    pname = p.pname;
  };
in
appimageTools.wrapType2 {
  pname = p.pname;
  inherit version src meta;
  extraInstallCommands = ''
    install -Dm444 ${contents}/*.desktop $out/share/applications/${p.pname}.desktop
    sed -i -e 's|^Exec=.*|Exec=${p.pname} %U|' -e 's|^Name=.*|Name=${p.desktopName}|' \
      $out/share/applications/${p.pname}.desktop
    cp -r ${contents}/usr/share/icons $out/share/
  '';
}
