{
  config,
  lib,
  pkgs,
  ...
}:

{
  # The memory server does not create the parent directory of its file, so the
  # directory has to exist before the first write.
  home.file.".local/share/mcp-memory/.keep".text = "";

  sops.secrets."mcp/tack-token" = { };

  programs.mcp = {
    enable = true;
    servers = {
      github = {
        command = lib.getExe pkgs.unstable.github-mcp-server;
        env = lib.optionalAttrs (config.sops.secrets ? "mcp/github-token") {
          GITHUB_PERSONAL_ACCESS_TOKEN.file = config.sops.secrets."mcp/github-token".path;
        };
        enabled = true;
      };

      gitea = {
        command = lib.getExe pkgs.unstable.gitea-mcp-server;
        args = [
          "-t"
          "stdio"
          "-H"
          "https://gitea.nas.firefly.red"
        ];
        env = lib.optionalAttrs (config.sops.secrets ? "mcp/gitea-token") {
          GITEA_ACCESS_TOKEN.file = config.sops.secrets."mcp/gitea-token".path;
        };
        enabled = true;
      };

      memory = {
        command = lib.getExe pkgs.unstable.mcp-server-memory;
        env.MEMORY_FILE_PATH = "${config.xdg.dataHome}/mcp-memory/memory.jsonl";
        enabled = true;
      };

      grafana = {
        command = lib.getExe pkgs.unstable.mcp-grafana;
        # Keep the tool surface small: write tools are not needed for reading
        # dashboards, metrics and logs.
        args = [ "--disable-write" ];
        env = {
          GRAFANA_URL = "https://grafana.nas.firefly.red";
        }
        // lib.optionalAttrs (config.sops.secrets ? "mcp/grafana-token") {
          GRAFANA_SERVICE_ACCOUNT_TOKEN.file = config.sops.secrets."mcp/grafana-token".path;
        };
        enabled = true;
      };

      # Tack kanban board over Streamable HTTP. The bearer token is a sops
      # secret; OpenCode resolves the {file:...} placeholder at load time.
      tack = lib.mkIf (config.sops.secrets ? "mcp/tack-token") {
        url = "https://tack.nas.firefly.red/mcp";
        headers.Authorization = "Bearer {file:${config.sops.secrets."mcp/tack-token".path}}";
        # Tack authenticates with a bearer token, not OAuth.
        oauth = false;
        enabled = true;
      };
    };
  };
}
