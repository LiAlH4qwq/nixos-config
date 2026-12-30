{
  lib,
  stdenv,
  pkg-config,
  gtk3,
  gtk-layer-shell,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "activate-linux-watermark";
  version = "0.1.0";
  src = ./.;

  strictDeps = true;
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    gtk3
    gtk-layer-shell
  ];

  buildPhase = ''
    runHook preBuild
    cc -O2 -Wall -Wextra -o activate-linux-watermark main.c \
      $(pkg-config --cflags --libs gtk+-3.0 gtk-layer-shell-0)
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 activate-linux-watermark $out/bin/activate-linux-watermark
    runHook postInstall
  '';

  meta = {
    description = "Windows 7 style activation watermark as a Wayland layer surface";
    license = lib.licenses.mit;
    mainProgram = "activate-linux-watermark";
    platforms = lib.platforms.linux;
  };
})
