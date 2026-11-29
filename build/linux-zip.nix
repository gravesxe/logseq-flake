# Linux builds shipped only as a zip (Logseq OG aarch64). The Electron app is unpacked and run
# inside the same FHS environment appimageTools uses for AppImages, so it finds the libraries it expects.
{
  lib,
  stdenv,
  unzip,
  buildFHSEnv,
  appimageTools,
  p,
  version,
  src,
  meta,
}:
let
  unpacked = stdenv.mkDerivation {
    pname = "${p.pname}-unpacked";
    inherit version src;
    dontUnpack = true;
    nativeBuildInputs = [ unzip ];
    # Keep the Electron binaries and chrome-sandbox exactly as shipped.
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      unzip -q $src -d unpacked
      mkdir -p $out/share/${p.pname}
      cp -r unpacked/*/. $out/share/${p.pname}/
      runHook postInstall
    '';
  };
  fhs = buildFHSEnv {
    name = p.pname;
    targetPkgs = pkgs: appimageTools.defaultFhsEnvArgs.targetPkgs pkgs;
    multiPkgs = pkgs: appimageTools.defaultFhsEnvArgs.multiPkgs pkgs;
    runScript = "${unpacked}/share/${p.pname}/${p.appName}";
  };
in
stdenv.mkDerivation {
  pname = p.pname;
  inherit version meta;
  dontUnpack = true;
  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/share/applications $out/share/pixmaps
    ln -s ${fhs}/bin/${p.pname} $out/bin/${p.pname}
    cp ${unpacked}/share/${p.pname}/resources/app/icons/logseq.png $out/share/pixmaps/${p.pname}.png
    cat > $out/share/applications/${p.pname}.desktop <<DESKTOP
    [Desktop Entry]
    Name=${p.desktopName}
    Exec=${p.pname} %U
    Icon=${p.pname}
    Type=Application
    Categories=Office;
    MimeType=x-scheme-handler/logseq;
    Terminal=false
    DESKTOP
    runHook postInstall
  '';
}
