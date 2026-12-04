{
  config,
  pkgs,
  lib,
  ...
}:

{
  sops = lib.mkIf (config.services.syncthing.enable) {
    secrets."syncthing/key" = {
      mode = "0644";
    };
    secrets."syncthing/cert" = {
      mode = "0644";
    };
  };

  home.packages =
    with pkgs.gnomeExtensions;
    lib.mkIf (config.services.syncthing.enable) [ syncthing-toggle ];

  # Overridden to hide
  xdg.desktopEntries.syncthing-ui = {
    name = "Syncthing UI";
    noDisplay = true;
    type = "Application";
  };

  dconf.settings = lib.mkIf (config.services.syncthing.enable) {
    "org/gnome/shell" = {
      enabled-extensions = [ "syncthing-toggle@rehhouari.github.com" ];
    };
  };

  services.syncthing = {
    enable = true;
    key = config.sops.secrets."syncthing/key".path;
    cert = config.sops.secrets."syncthing/cert".path;

    settings = {
      gui = {
        theme = "dark";
      };

      devices = {
        nas = {
          id = "AI5QU3E-3LRXFC3-523PGMF-SX6P6ZU-56HDJFJ-BQFZDI2-DMQAW4P-QFNDQAT";
          name = "nas-server";
        };
      };

      folders = import ../../../shared/syncthing/directories.nix {
        role = "laptop";
        home = config.home.homeDirectory;
      };
    };
  };

  # syncthing-init is ordered after syncthing.service, but the web UI/API can
  # still be a moment away; without this wait the config PATCH fails at boot.
  systemd.user.services.syncthing-init = lib.mkIf (config.services.syncthing.enable) {
    serviceConfig.ExecStartPre = "${pkgs.bash}/bin/bash -c 'until ${pkgs.curl}/bin/curl -sf http://${config.services.syncthing.guiAddress}/rest/noauth/health >/dev/null; do sleep 1; done'";
  };
}
