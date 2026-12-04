{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
let
  version = "2.2.0";
in
stdenvNoCC.mkDerivation {
  pname = "rose-pine-gtk-theme";
  inherit version;

  src = fetchFromGitHub {
    owner = "rose-pine";
    repo = "gtk";
    tag = "v${version}";
    hash = "sha256-vCWs+TOVURl18EdbJr5QAHfB+JX9lYJ3TPO6IklKeFE=";
  };

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    shopt -s extglob

    variants=("rose-pine" "rose-pine-dawn" "rose-pine-moon")
    for n in "''${variants[@]}"; do
      install -d "$out/share/themes/$n/gtk-4.0"
      cp -r "$src/gtk3/$n-gtk/"!(gtk-2.0) "$out/share/themes/$n"
      cp -r "$src/gtk4/$n.css" "$out/share/themes/$n/gtk-4.0/gtk.css"
    done

    runHook postInstall
  '';

  meta = {
    description = "Rosé Pine theme for GTK";
    homepage = "https://github.com/rose-pine/gtk";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.all;
  };
}
