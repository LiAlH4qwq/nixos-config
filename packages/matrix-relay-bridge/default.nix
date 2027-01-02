{
  lib,
  nodejs,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  pname = "matrix-relay-bridge";
  version = "0.1.0";

  src = ./.;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm644 bridge.mjs $out/lib/matrix-relay-bridge/bridge.mjs
    mkdir -p $out/bin
    cat > $out/bin/matrix-relay-bridge <<EOF
    #!/bin/sh
    exec ${lib.getExe nodejs} $out/lib/matrix-relay-bridge/bridge.mjs "\$@"
    EOF
    chmod 755 $out/bin/matrix-relay-bridge

    runHook postInstall
  '';

  meta = {
    description = "Local Matrix/Telegram/Discourse Chat relay bot";
    license = lib.licenses.mit;
    mainProgram = "matrix-relay-bridge";
    platforms = lib.platforms.linux;
  };
}
