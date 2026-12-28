{
  fetchurl,
  lib,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "fcitx5-pinyin-zhwiki";
  version = "0.3.1";
  date = "20261018";

  srcs = [
    (fetchurl {
      url = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/download/${finalAttrs.version}/web-slang-${finalAttrs.date}.dict";
      hash = "sha256-0re4oBsUbkdFxj4xykPdyY5CR3VZ2ImCqwraXqhNGxQ=";
    })
    (fetchurl {
      url = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/download/${finalAttrs.version}/zhwiki-${finalAttrs.date}.dict";
      hash = "sha256-ghPKF6yv/jo1Bs39HyYYEQSSAEen+A73BFsalh01KVk=";
    })
    (fetchurl {
      url = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/download/${finalAttrs.version}/zhwikisource-${finalAttrs.date}.dict";
      hash = "sha256-t3Ous0ng/cL743cYiGzY8m2zLtzfb1Dc+i5T/lJiiZ4=";
    })
    (fetchurl {
      url = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/download/${finalAttrs.version}/zhwiktionary-${finalAttrs.date}.dict";
      hash = "sha256-tKG4AX7u6Wh9Bsy7HiBasWYeVETd0kyH+YCKU1zg4xs=";
    })
  ];

  dontUnpack = true;

  installPhase = ''
    runHook preInstall

    for dict in $srcs; do
      install -D $dict $out/share/fcitx5/pinyin/dictionaries/$(basename $(stripHash $dict) | sed 's/-[0-9]\{8\}//')
    done

    runHook postInstall
  '';

  meta = {
    description = "Fcitx 5 pinyin dictionary from zh.wikipedia.org";
    homepage = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki";
    license = with lib.licenses; [
      unlicense
      cc-by-sa-40
    ];
    platforms = lib.platforms.all;
  };
})
