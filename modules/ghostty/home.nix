{ config, mod, pkgs, ... }: {
  xdg.configFile."ghostty/config".source =
    config.lib.file.mkOutOfStoreSymlink "${mod}/ghostty/config";

  xdg.configFile."ghostty/cursor_warp.glsl".source =
    config.lib.file.mkOutOfStoreSymlink "${mod}/ghostty/cursor_warp.glsl";
  xdg.configFile."ghostty/cursor_glide.glsl".text =
    builtins.replaceStrings
      [ "const bool Y_UP = false;" ]
      [ "const bool Y_UP = ${if pkgs.stdenv.isLinux then "true" else "false"};" ]
      (builtins.readFile ./cursor_glide.glsl);
}
