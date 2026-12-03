{ pkgs, user, mod, ... }: {
  # session
  services.displayManager.ly = {
    enable = true;
  };
  services.accounts-daemon.enable = true;
  programs.dconf.enable = true;
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gnome ];
  };

  # keyring
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.login.enableGnomeKeyring = true;

  # storage and file access
  services.udisks2.enable = true;
  services.gvfs.enable = true;

  # nuvio mostly, I hate flatpak
  services.flatpak.enable = true;

  # pipeWire
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };
  security.rtkit.enable = true;

  # bluetooth
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
      };
    };
  };
  services.blueman.enable = true;

  home-manager.users.${user} = { config, ... }: {
    # random shit I use in other modules and take as granted
    home.packages = with pkgs; [
      nautilus
      hyprpicker
      satty
      grim
      slurp
      bibata-cursors
      adw-gtk3
      wl-clipboard
      nwg-displays
    ];

    # GTK, icons and cursor
    gtk = {
      enable = true;
      theme = {
        name = "adw-gtk3-dark";
        package = pkgs.adw-gtk3;
      };
      iconTheme = {
        name = "Papirus-Dark";
        package = pkgs.papirus-icon-theme;
      };
      cursorTheme = {
        name = "Bibata-Modern-Ice";
        package = pkgs.bibata-cursors;
        size = 24;
      };
    };
    home.sessionVariables.QS_ICON_THEME = "Papirus-Dark";
    dconf.settings = {
      "org/gnome/desktop/interface" = {
        color-scheme = "prefer-dark";
        gtk-theme = "adw-gtk3-dark";
      };
    };

    # screenshot script
    home.file.".local/bin/screenshot".source =
      config.lib.file.mkOutOfStoreSymlink "${mod}/desktop/screenshot.sh";
  };
}
