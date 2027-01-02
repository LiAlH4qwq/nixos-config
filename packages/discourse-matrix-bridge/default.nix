{
  lib,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  pname = "discourse-matrix-bridge";
  version = "0.1.0";

  src = ./.;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/app
    cp plugin.rb $out/plugin.rb
    cp -r lib/. $out/lib/
    cp -r app/. $out/app/

    runHook postInstall
  '';

  pluginName = "discourse-matrix-bridge";

  meta = {
    description = "Bridge a Discourse Chat channel with the Liuxu Matrix/Telegram relay";
    license = lib.licenses.mit;
  };
}
