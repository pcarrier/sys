{
  appimageTools,
  fetchurl,
  lib,
  stdenv,
  makeWrapper,
  util-linux,
}:
let
  pname = "helium";
  version = "0.22.5.1";
  assets = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256:975bc65474a5bf1d410c36b9d0e914123cbe66093043c1e8db5dc868d3623955";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256:4695a6f85ed9522fe11a9bed98a91df039f4bb32d113c615c992cce33f88e44a";
    };
  };
  asset = assets.${stdenv.hostPlatform.system};
  src = fetchurl {
    url = "https://github.com/imputnet/helium-linux/releases/download/${version}/helium-${version}-${asset.arch}.AppImage";
    inherit (asset) hash;
  };
in
appimageTools.wrapType2 (finalAttrs: {
  inherit pname version src;
  extraInstallCommands = ''
    source ${makeWrapper}/nix-support/setup-hook
    # YAS can give apps ambient capabilities, which bubblewrap rejects.
    mv "$out/bin/helium" "$out/bin/.helium-unwrapped"
    makeWrapper ${lib.getExe' util-linux "setpriv"} "$out/bin/helium" \
      --add-flags "--ambient-caps=-all --inh-caps=-all $out/bin/.helium-unwrapped" \
      --add-flags "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoEncoder,WaylandWindowDecorations,WebRtcPipeWireCamera" \
      --set CHROME_DESKTOP helium.desktop
    install -Dm644 ${finalAttrs.contents}/helium.desktop "$out/share/applications/helium.desktop"
    substituteInPlace "$out/share/applications/helium.desktop" \
      --replace-fail 'Exec=helium' "Exec=$out/bin/helium"
    cp -r ${finalAttrs.contents}/usr/share/icons "$out/share/"
  '';
  meta = {
    description = "Helium web browser";
    homepage = "https://github.com/imputnet/helium-linux";
    mainProgram = "helium";
    platforms = lib.attrNames assets;
  };
})
