{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  version = "20.3155.1";

  src = fetchurl {
    url = "https://downloads.claude.ai/releases/darwin/universal/${finalAttrs.version}/Claude-36341367c8cb1f07dc05a61b28902830e86018f4.zip";
    hash = "sha256-C5ts0FxQDVbFuyrEii/b0+EyBtfoV36z1JzvLacXvqQ=";
  };

  nativeBuildInputs = [ unzip ];
  dontUnpack = true;
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    unzip -q "$src" 'Claude.app/*' -d "$out/Applications"
    runHook postInstall
  '';

  meta = {
    license = lib.licenses.unfree;
    platforms = lib.platforms.darwin;
    mainDarwinApp = "Claude.app";
  };
})
