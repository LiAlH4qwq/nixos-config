{ fetchFromGitHub, stdenv }:
stdenv.mkDerivation {
  pname = "nushell-skill";
  version = "unreleased-2026-12-21";

  src = fetchFromGitHub {
    owner = "nushell";
    repo = "nu_scripts";
    rev = "0eb1f4b0c098beb2119eb4aa8cde8cf57d07e371";
    hash = "sha256-kQspNbb2dqGJxMUJ/Hy+BEg5+DqRyEjjupqrGTdOrRQ=";
  };

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    mkdir -p "$out/share/nushell-skill/skills/nushell"
    cp -rT "$src/skills/nushell" "$out/share/nushell-skill/skills/nushell"
  '';
}
