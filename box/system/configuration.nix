# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running `nixos-help`).

{
  config,
  pkgs,
  lib,
  ...
}@args:

let
  custom-kodi = (
    with pkgs;
    (kodi-gbm.withPackages (
      p: with p; [
        pvr-iptvsimple
        youtube
        bluetooth-manager
        (p.callPackage ./modules/lang-ru.nix { })
        (p.callPackage ./modules/gismeteo.nix { })
      ]
    ))
  );

  # Kodi keeps its idle-suspend timer in guisettings.xml (not in
  # advancedsettings.xml), so clear it before each start.
  start-kodi = pkgs.writeShellScript "start-kodi" ''
    set -eu
    guisettings=/home/tv/.kodi/userdata/guisettings.xml
    if [ -f "$guisettings" ]; then
      ${pkgs.gnused}/bin/sed -i -E \
        -e 's|<setting id="powermanagement\.shutdowntime"[^>]*>[^<]*</setting>|<setting id="powermanagement.shutdowntime">0</setting>|' \
        "$guisettings"
    fi
    exec ${custom-kodi}/bin/kodi-standalone "$@"
  '';
in
{
  imports = [
    # Include the results of the hardware scan.
    ./networking.nix
    ./disk-config.nix
    ./modules/acme.nix
    ./modules/ai
    ../../shared/system/i18n.nix
    (import ../../shared/system/sops.nix (
      args
      // {
        sops-file = "tv.yaml";
      }
    ))
  ];

  # Bootloader.
  boot.loader = {
    timeout = 3;
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  # Set your time zone.
  time.timeZone = "Europe/Madrid";

  # Enable CUPS to print documents.
  services.printing.enable = false;

  hardware.bluetooth = {
    enable = true;
    settings = {
      General = {
        ControllerMode = "dual";
        Experimental = true;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };

  security.rtkit.enable = true;
  security.sudo.wheelNeedsPassword = false;

  # Enable sound with alsa, simpler for hdmi.
  services.pulseaudio.enable = false;
  services.pipewire.enable = false;
  services.fwupd.enable = true;
  hardware.alsa.enable = true;
  hardware.alsa.defaultDevice.playback = "hdmi:CARD=PCH,DEV=0";

  services.journald.settings.Journal.SystemMaxUse = "5G";

  nix = {
    optimise.automatic = true;
    gc = {
      options = "--delete-older-than 7d";
      automatic = true;
    };
    settings = {
      substituters = lib.mkForce [
        "https://ncps.nas.firefly.red"
      ];
      trusted-public-keys = [
        "nas-server:CHFTyOLXZW0CjAs+4DnXPG3xYne4xhNCIxPRPZ8geG4="
      ];
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [ "tv" ];
    };
  };

  sops.secrets."user-password".neededForUsers = true;
  users.mutableUsers = false;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.tv = {
    isNormalUser = true;
    extraGroups = [
      "audio"
      "video"
      "input"
      "render"
      "networkmanager"
      "wheel"
    ]; # Enable ‘sudo’ and other for the user.
    hashedPasswordFile = config.sops.secrets."user-password".path;
    shell = pkgs.zsh;

    openssh.authorizedKeys.keyFiles = [ ../../shared/files/authorized_keys ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    #   vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    inetutils
    exiftool
    ffmpeg
    wget
    htop
    file
    tree
    unixtools.xxd
    custom-kodi
  ];

  # auto-login and launch kodi
  services.getty.autologinUser = "tv";
  services.greetd = {
    enable = true;
    settings = {
      initial_session = {
        command = "${start-kodi}";
        user = "tv";
      };
      default_session = {
        command = "${pkgs.greetd}/bin/agreety --cmd sway";
      };
    };
  };

  programs.sway = {
    enable = true;
    xwayland.enable = false;
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  programs.zsh.enable = true;

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings.PasswordAuthentication = false;
  };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # The box is always on AC and acts as a TV box / model server: use the
  # high-performance CPU profile and EPP instead of the laptop defaults.
  services.tlp = {
    enable = true;
    settings = {
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      CPU_BOOST_ON_AC = 1;
      PLATFORM_PROFILE_ON_AC = "performance";

      CPU_SCALING_GOVERNOR_ON_BAT = "performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "performance";
      CPU_BOOST_ON_BAT = 1;
      PLATFORM_PROFILE_ON_BAT = "performance";
    };
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It's perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.05"; # Did you read the comment?
}
