# Public HTTPS access for box services: ACME certificates (Cloudflare DNS)
# and nginx reverse proxy, using the shared hosts module from nas-server.
{ config, ... }:
{
  imports = [
    ../../../shared/system/acme.nix
  ];

  sops.secrets."cloudflare-env" = { };

  hosts = {
    enable = true;
    cloudflareEnvironmentFile = config.sops.secrets."cloudflare-env".path;

    entries.llama-swap = {
      domain = "llama-swap.box.firefly.red";
      local-port = 9292;
      # Inference streams for a long time, and vision requests can be large.
      location-extra-config = ''
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
        client_max_body_size 64m;
      '';
    };
  };
}
