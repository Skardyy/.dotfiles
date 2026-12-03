{ ... }: {
  homebrew = {
    casks = [
      "raycast"
      "betterdisplay"
    ];
  };

  system.defaults = {
    dock = {
      autohide = true;
      mru-spaces = false;
    };
    finder = {
      CreateDesktop = false;
    };
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
      "com.apple.swipescrolldirection" = false;
      AppleSpacesSwitchOnActivate = false;
    };
    spaces.spans-displays = false;
    CustomUserPreferences = {
      "com.apple.desktopservices" = {
        DSDontWriteNetworkStores = true;
        DSDontWriteUSBStores = true;
      };

      # Free cmd+space for Raycast. Needs to be reverted manually.
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = {
        "64" = { enabled = false; }; # Spotlight (cmd+space)
        "65" = { enabled = false; }; # Finder search window (cmd+opt+space)
        "28" = { enabled = false; }; # Screenshot whole screen to file (cmd+shift+3)
        "30" = { enabled = false; }; # Screenshot selection to file (cmd+shift+4)

        # Screenshot/recording tool: cmd+shift+5 -> cmd+shift+s
        "184" = {
          enabled = true;
          value = {
            type = "standard";
            parameters = [ 115 1 1179648 ];
          };
        };
      };
    };
  };
}
