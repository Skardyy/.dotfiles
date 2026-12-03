{ lib, pkgs, user, ... }:
let
  mkFont = pname: file: hash: pkgs.stdenvNoCC.mkDerivation {
    inherit pname;
    version = "0.1.0";
    src = pkgs.fetchzip {
      url = "https://github.com/Skardyy/fonts/releases/download/v0.1.0/${file}.tar.gz";
      inherit hash;
      stripRoot = false;
    };
    dontBuild = true;
    installPhase = ''
      mkdir -p $out/share/fonts/truetype
      find . -type f \( -name "*.ttf" -o -name "*.otf" \) \
        -exec cp {} $out/share/fonts/truetype/ \;
    '';
  };

  commitMono = mkFont "commit-mono-skardyy" "CommitMonoMn"
    "sha256-QYI5CFIZCEWCv95ytjJOvRnEa8Kghv10PfSbSSOmKUw=";

  caskaydiaCove = mkFont "caskaydia-cove-mn-skardyy" "CaskaydiaCoveMn"
    "sha256-S5q8IaE5BrwGwpI/8PIws72QqwHEzYGQYxjkmhycAPI=";

  zedMono = mkFont "zed-mono-skardyy" "ZedMonoMn"
    "sha256-oTx+qk3O3ioA6g9aLLaA/YypXkmp79j146VXRDcD3p0=";

  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;

  fontPkgs = [
    commitMono
    caskaydiaCove
    zedMono
  ] ++ lib.optionals (!isDarwin) (with pkgs; [
    noto-fonts
    noto-fonts-color-emoji
    dejavu_fonts
    liberation_ttf
  ]);
in
{
  fonts = lib.mkIf (!isDarwin) {
    packages = fontPkgs;
  };

  home-manager.users.${user} = lib.mkIf isDarwin {
    home.packages = fontPkgs;
  };
}
