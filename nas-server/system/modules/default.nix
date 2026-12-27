{ config, ... }:

{
  imports = [
    ../../../shared/system/acme.nix
    ./database.nix
    ./monitoring.nix
    ./nextcloud.nix
    ./download.nix
    ./development.nix
    ./share.nix
    ./sync.nix
    ./homepage.nix
    ./misc.nix
    ./security.nix
    ./maps.nix
  ];

  sops.secrets."cloudflare-env" = { };

  hosts.enable = true;
  hosts.cloudflareEnvironmentFile = config.sops.secrets."cloudflare-env".path;

  services = {
    postgresql.enable = true;
    grafana.enable = true;
    prometheus.enable = true;
    loki.enable = true;
    gatus.enable = true;
    scrutiny.enable = true;
    nextcloud.enable = true;
    gitea.enable = true;
    transmission.enable = true;
    hfdownloader.enable = true;
    samba.enable = true;
    bitmagnet.enable = false;
    homepage-dashboard.enable = true;
    athens.enable = true;
    ncps.enable = true;
    microbin.enable = true;
    dockerRegistry.enable = true;
    kavita.enable = true;
    immich.enable = true;
    zimi.enable = true;
    tack.enable = true;
    tailscale.enable = true;
    vaultwarden.enable = true;
    mantica.enable = true;
  };
}
