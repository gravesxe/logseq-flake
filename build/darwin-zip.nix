# macOS: the zip holds a .app bundle. It is unpacked as-is and a bin/ wrapper runs its executable.
# Fixup is disabled so the bundle's symlinks and code signature are left untouched.
{
  lib,
  stdenv,
  unzip,
  p,
  version,
  src,
  meta,
}:
stdenv.mkDerivation {
  pname = p.pname;
  inherit version src meta;
  dontUnpack = true;
  dontFixup = true;
  nativeBuildInputs = [ unzip ];
  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications $out/bin
    unzip -q $src -d $out/Applications
    cat > $out/bin/${p.pname} <<WRAPPER
    #!/bin/sh
    exec "$out/Applications/${p.appName}.app/Contents/MacOS/${p.appName}" "\$@"
    WRAPPER
    chmod +x $out/bin/${p.pname}
    runHook postInstall
  '';
}
