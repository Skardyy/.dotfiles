{ user, ... }: {
  homebrew = {
    taps = [
      { name = "hashicorp/tap"; trusted = true; }
      { name = "hudochenkov/sshpass"; trusted = true; }
    ];
    brews = [
      "gstreamer"
      "mediamtx"
      "awscli"
      "pulumi"
      "hashicorp/tap/terraform"
      "hudochenkov/sshpass/sshpass"
    ];
    casks = [
      "azure-cli"
      "claude-code"
      "orbstack"
      "wireshark-app"
    ];
  };

  launchd.user.agents.orbstack = {
    serviceConfig = {
      ProgramArguments = [ "/Applications/OrbStack.app/Contents/MacOS/xbin/orb" "start" ];
      RunAtLoad = true;
      KeepAlive = false;
    };
  };

  home-manager.users.${user}.imports = [ ./home.nix ];
}
