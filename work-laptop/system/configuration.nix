# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running `nixos-help`).

{
  lib,
  config,
  pkgs,
  ...
}@args:

{
  imports = [
    # Include the results of the hardware scan.
    ./networking.nix
    ./disk-config.nix
    ./modules/ai.nix
    ./modules/yubikey.nix
    ./modules/gnome.nix
    ./modules/bitwarden.nix
    ./modules/tailscale.nix
    ../../shared/system
    (import ../../shared/system/sops.nix (
      args
      // {
        sops-file = "work-laptop.yaml";
      }
    ))
    ../../shared/system/install.nix
  ];

  # Bootloader.
  boot.loader = {
    timeout = 3;
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  # Enable CUPS to print documents.
  services.printing.enable = false;

  hardware.ledger.enable = true;
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        ControllerMode = "bredr";
        Experimental = true;
        Enable = "Source,Sink,Media,Socket";
      };
    };
  };

  security.rtkit.enable = true;

  sops.secrets = {
    "laptop/user-password".neededForUsers = true;
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    wireplumber = {
      enable = true;

      extraConfig = {
        "60-airpods-fixes" = {
          # Keep the headset microphone visible while output stays on A2DP;
          # PipeWire switches to HFP only while the mic is actually in use.
          "wireplumber.settings" = {
            "bluetooth.autoswitch-to-headset-profile" = true;
            "bluetooth.dummy-avrcp-player" = true;
          };
          # Prefer mSBC for the HFP profile. LC3-A127 is unstable on the
          # AirPods and CVSD is the worst quality, so mSBC (16 kHz) is the
          # best working codec for the hands-free mode.
          "monitor.bluez.properties" = {
            "bluez5.enable-msbc" = true;
            "bluez5.enable-lc3-a127" = false;
          };
        };
      };
    };
  };

  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="usb", ATTR{power/wakeup}="disabled"
    ACTION=="add|change", SUBSYSTEM=="usbc", ATTR{power/wakeup}="disabled"
    ACTION=="add|change", SUBSYSTEM=="pci", DRIVER=="xhci_hcd", ATTR{power/wakeup}="disabled"
    ACTION=="add|change", SUBSYSTEM=="pci", DRIVER=="thunderbolt", ATTR{power/wakeup}="disabled"
  '';
  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  services.flatpak.enable = true;
  services.fwupd.enable = true;
  services.fstrim.enable = true;
  services.ancaeus = {
    enable = true;
    provider = "apple";
  };
  # The service is ordered after network-online.target but does not depend
  # on it; add the dependency so the timezone update runs once the network is
  # actually up (upstream ancaeus flake fix pending).
  systemd.services.ancaeus-timezone-update = {
    after = [ "network-online.target" ];
    requires = [ "network-online.target" ];
  };
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend"; # основное действие при закрытии крышки
    HandleLidSwitchDocked = "suspend"; # когда подключены внешние мониторы (docked)
    HandleLidSwitchExternalPower = "suspend"; # на зарядке/внешнем питании
    LidSwitchIgnoreInhibited = "yes";
  };
  services.journald.extraConfig = "
    SystemMaxUse=1G
  ";

  # Don't let USB devices wake the computer from sleep.
  # nix-shell -p usbutils --run lsusb
  hardware.usb.wakeupDisabled = [
    {
      # Genius usb keyboard
      vendor = "c0f4";
      product = "05c0";
    }
  ];

  nix = {
    optimise.automatic = true;
    gc = {
      options = "--delete-older-than 14d";
      automatic = true;
    };
    settings = {
      extra-platforms = config.boot.binfmt.emulatedSystems;
      substituters = lib.mkForce [
        "https://cache.nixos.org?priority=30"
        "https://ncps.nas.firefly.red?priority=50"
      ];
      trusted-public-keys = [
        "nas-server:CHFTyOLXZW0CjAs+4DnXPG3xYne4xhNCIxPRPZ8geG4="
      ];
      experimental-features = [
        "nix-command"
        "flakes"
      ];
    };
  };

  users.mutableUsers = false;

  # Define a user account. Don't forget to set a password with 'passwd'.
  users.users.nikolai = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "wheel"
      "docker"
    ]; # Enable 'sudo' docker and other for the user.
    hashedPasswordFile = config.sops.secrets."laptop/user-password".path;
    shell = pkgs.zsh;
    #   packages = with pkgs; [
    #     firefox
    #     tree
    #   ];
  };

  users.users.guest = {
    isNormalUser = true;
    shell = pkgs.zsh;
    password = "";
    packages = with pkgs; [
      gnome-terminal
    ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    #   vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    inetutils
    wget
    unzip
    zip
    htop
    file
    gcc
    tree
    openssl
    gnumake
    unixtools.xxd
    xclip
    sops
    d2

    nvd
    nix-tree
    nix-du
    nix-index
    nixfmt
    nixd
    nix-output-monitor
  ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  programs.zsh.enable = true;
  programs.nix-ld.enable = true;
  programs.kdeconnect.enable = true;
  programs.steam.enable = true;
  programs.steam.protontricks.enable = true;

  environment.pathsToLink = [
    "/share/xdg-desktop-portal"
    "/share/applications"
  ];

  virtualisation.docker.enable = true;

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It's perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "23.05"; # Did you read the comment?
}
