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

    mkdir -p $out/lib/tasks
    cp plugin.rb $out/plugin.rb
    cp lib/tasks/liuxu.rake $out/lib/tasks/liuxu.rake
    mkdir -p $out/assets/stylesheets
    cp assets/stylesheets/common.scss $out/assets/stylesheets/common.scss

    runHook postInstall
  '';

  pluginName = "discourse-liuxu";

  meta = {
    description = "Discourse policy plugin for the Liuxu forum";
    license = lib.licenses.mit;
  };
}
