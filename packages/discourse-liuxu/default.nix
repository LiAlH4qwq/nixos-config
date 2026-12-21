{
  lib,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  pname = "discourse-liuxu";
  version = "0.1.0";

  src = ./.;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/tasks $out/assets
    cp plugin.rb $out/plugin.rb
    cp lib/tasks/liuxu.rake $out/lib/tasks/liuxu.rake
    cp -r assets/. $out/assets/

    runHook postInstall
  '';

  pluginName = "discourse-liuxu";

  meta = {
    description = "Discourse policy plugin for the Liuxu forum";
    license = lib.licenses.mit;
  };
}
