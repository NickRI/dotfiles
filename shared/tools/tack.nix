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
    hash = "sha256-DQKUsbBmTXJFSIao7d4HtZDu5BfzTUb9Z+K6VMni4VI=";
  };

  # Build step: npm install + vite build
  build = pkgs.stdenv.mkDerivation {
    name = "tack";

    src = src;

    nativeBuildInputs = [
      pkgs.nodejs_24
    ];

    installPhase = ''
      runHook preInstall

      # Build web UI
      npm ci --no-audit --no-fund
      npx vite build --outDir dist

      # Production layout
      mkdir -p $out
      cp -r server $out/
      cp package.json package-lock.json tsconfig.json vite.config.ts $out/
      cp -r dist $out/
      rm -rf node_modules
      npm ci --omit=dev --no-audit --no-fund
      mv node_modules $out/

      runHook postInstall
    '';

    doInstallCheck = false;
  };

in
{
  options = {
    services.tack = {
      enable = lib.mkEnableOption "Tack kanban board with MCP support.";

      port = lib.mkOption {
        type = lib.types.port;
        default = 3100;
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
