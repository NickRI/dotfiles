{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.tack;

  # Tack source — fetchzip with explicit hash
  src = pkgs.fetchzip {
    url = "https://github.com/gig3m/tack/archive/08573f39a8a7e1ebe7fc911da220991cee271276.tar.gz";
    hash = "sha256-CP6rsnNmZwFhc5cTZWlbUy9dsiozcHQc6xyNZJWNSEE=";
  };

  # Build step: npm install + vite build. Dependencies come from the lockfile
  # via importNpmLock because the build sandbox has no network access.
  build = pkgs.buildNpmPackage {
    pname = "tack";
    version = "0.2.0";
    inherit src;
    nodejs = pkgs.nodejs_24;

    npmDeps = pkgs.importNpmLock { npmRoot = src; };
    npmConfigHook = pkgs.importNpmLock.npmConfigHook;

    installPhase = ''
      runHook preInstall

      # Production layout (the web UI is built by buildNpmPackage's buildPhase)
      npm prune --omit=dev --no-save
      mkdir -p $out
      cp -r server package.json package-lock.json tsconfig.json vite.config.ts dist $out/
      cp -r node_modules $out/

      runHook postInstall
    '';
  };

in
{
  options = {
    services.tack = {
      enable = lib.mkEnableOption "Tack kanban board with MCP support.";

      port = lib.mkOption {
        type = lib.types.port;
        default = 3101;
        description = "Tack listen port.";
      };

      dataDir = lib.mkOption {
        type = lib.types.path;
        default = "/storage/tack";
        description = "Tack data directory (SQLite + uploads).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ build ];

    systemd.services.tack = {
      description = "Tack kanban board";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];

      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.nodejs_24}/bin/node ${build}/server/index.ts";
        Restart = "on-failure";
        RestartSec = 5;
      };

      environment = {
        NODE_ENV = "production";
        NODE_NO_WARNINGS = "1";
        PORT = toString cfg.port;
        TACK_DATA_DIR = "${cfg.dataDir}/data";
        TACK_STATIC_DIR = "${build}/dist";
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
