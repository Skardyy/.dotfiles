{ pkgs, ... }: {
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  home.packages = with pkgs; [
    # languages
    python3
    uv
    nodejs
    go
    rustup
    zig

    # compilers / build tools
    cmake
    ninja
    gnumake
    clang-tools

    # cli utils
    curl
    ripgrep
    fd
    eza
    fzf
    difftastic
    tree-sitter
    zip
    unzip
    less
    pandoc
    tectonic
    ncdu
    hyperfine
    btop

    # virt
    devpod

    # media
    ffmpeg
    mpv

    # bcuz i have iphone..
    iloader
  ] ++ pkgs.lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin) [
    gcc
  ];

  home.sessionVariables.CARGO_TARGET_DIR = "$HOME/.cargo/shared-build";
}
