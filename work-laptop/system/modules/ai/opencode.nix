# OpenCode (V2) provider config, MCP servers, agents, the web service and the
# sops-rendered service password. Runs under home-manager.
{ pkgs, lib, ... }:
let
  ctx = import ./context.nix { inherit pkgs lib; };
  metadata = ctx.metadata;

  # Nixpkgs builds OpenCode with --skip-web-ui, so build the browser bundle
  # from the same pinned source the CLI package uses. Development mode skips
  # split chunks and Brotli files, while the patch still runs the Binaryen -Oz
  # pass and strips function names so the served bundle stays small.
  opencodeWeb = pkgs.unstable.stdenv.mkDerivation {
    pname = "opencode-web-ui";
    version = pkgs.unstable.opencode.version;
    src = pkgs.unstable.opencode.src + "/packages/desktop";

    nativeBuildInputs = with pkgs.unstable; [
      rustc
      cargo
      nodejs
      powershell
      git
      cacert
      pkg-config
      lld
      curl
      xz
      binaryen
      bun
      wasm-bindgen-cli_0_2_129
      zig_0_17
    ];

    dontConfigure = true;
    dontFixup = true;

    postPatch = ''
      patchShebangs apps/desktop/scripts scripts
      substituteInPlace scripts/web.ps1 \
        --replace-fail 'if (-not $Dev -and -not $fastRelease) {' 'if ($true) {' \
        --replace-fail "if (\$Dev -or \$Names) { \$warm += '--keep-names' }" "if (\$Names) { \$warm += '--keep-names' }"
    '';

    env = {
      OPENCODE_VERSION = pkgs.unstable.opencode.version;
      OPENCODE_CHANNEL = "latest";
      OPENCODE_RUNE_VERSION = pkgs.unstable.opencode.version;
      OPENCODE_RUNE_BUILD_CHANNEL = "stable";
      CARGO_BUILD_JOBS = "8";
      CARGO_PROFILE_DEV_DEBUG = "0";
      SSL_CERT_FILE = "${pkgs.unstable.cacert}/etc/ssl/certs/ca-bundle.crt";
      GIT_SSL_CAINFO = "${pkgs.unstable.cacert}/etc/ssl/certs/ca-bundle.crt";
      WASM_OPT = "${pkgs.unstable.binaryen}/bin/wasm-opt";
      ZIG = "${pkgs.unstable.zig_0_17}/bin/zig";
    };

    buildPhase = ''
      runHook preBuild
      export HOME="$TMPDIR"
      export CARGO_HOME="$TMPDIR/cargo"
      export GHOSTTY_VT_CACHE_DIR="$TMPDIR/ghostty-vt-cache"
      mkdir -p "$HOME" "$CARGO_HOME" "$GHOSTTY_VT_CACHE_DIR"
      pwsh -NoProfile -File scripts/web.ps1 -Dev -NoServe -Out "$TMPDIR/web"
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      cp -a "$TMPDIR/web/." "$out/"
      runHook postInstall
    '';

    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = "sha256-jnitSFKjME2060nA69X2B5Lek6j42ImAGfqDMu+jsVY=";
  };

  # Native OpenCode V2 provider config. Only local models are configured:
  # OpenCode discovers the Ollama models on its own.
  providers = {
    llama-swap = {
      name = "llama-swap (local)";
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = "http://127.0.0.1:8080/v1";
        # Models are unloaded after an hour, so a cold start can take a
        # while. The default header timeout is five minutes.
        headerTimeout = 600000;
      };
      models = {
        "Qwen3.8-Flash-Next" = {
          modelID = "qwen3.8-flash-next-iq2_xs";
          name = "Qwen3.8 Flash Next ${metadata.qwen38.parameters} / ${metadata.qwen38.active_parameters}";
          capabilities = {
            tools = true;
            input = [ "text" ];
            output = [ "text" ];
          };
          limit = {
            context = metadata.qwen38.context;
            output = metadata.qwen38.output;
          };
          settings.reasoningEffort = "medium";
          variants = [
            {
              id = "low";
              settings.reasoningEffort = "low";
            }
            {
              id = "medium";
              settings.reasoningEffort = "medium";
            }
            {
              id = "high";
              settings.reasoningEffort = "high";
            }
            {
              id = "xhigh";
              settings.reasoningEffort = "xhigh";
            }
          ];
        };
        "Qwen3.6-MTP" = {
          modelID = "qwen3.6-35b-a3b-ud-q2-k-xl-mtp";
          name = "Qwen3.6 MTP ${metadata.qwen36.parameters} / ${metadata.qwen36.active_parameters}";
          capabilities = {
            tools = true;
            input = [ "text" ];
            output = [ "text" ];
          };
          limit = {
            context = metadata.qwen36.context;
            output = metadata.qwen36.output;
          };
          settings.reasoningEffort = "medium";
          variants = [
            {
              id = "low";
              settings.reasoningEffort = "low";
            }
            {
              id = "medium";
              settings.reasoningEffort = "medium";
            }
            {
              id = "high";
              settings.reasoningEffort = "high";
            }
            {
              id = "xhigh";
              settings.reasoningEffort = "xhigh";
            }
          ];
        };
        "Qwen4-35B-A3B" = {
          modelID = "qwen4-35b-a3b-ud-q4-k-xl";
          name = "Qwen4-35B-A3B Q4_K_XL ${metadata.qwen4.parameters} / ${metadata.qwen4.active_parameters}";
          capabilities = {
            tools = true;
            # The server loads mmproj-BF16.gguf, so the model takes images.
            input = [
              "text"
              "image"
            ];
            output = [ "text" ];
          };
          limit = {
            context = metadata.qwen4.context;
            output = metadata.qwen4.output;
          };
          # Qwen4 supports xhigh/high/low/off; there is no medium level.
          settings.reasoningEffort = "high";
          variants = [
            {
              id = "low";
              settings.reasoningEffort = "low";
            }
            {
              id = "high";
              settings.reasoningEffort = "high";
            }
            {
              id = "xhigh";
              settings.reasoningEffort = "xhigh";
            }
          ];
        };
        "Bonsai-2-9B" = {
          modelID = "ternary-bonsai-2-9b-pq2-0-mtp-q8-0";
          name = "Bonsai 2 9B PQ2_0 MTP ${metadata.bonsai.parameters}";
          capabilities = {
            # The jinja template renders tool calls. Thinking stays off: the
            # model is served without a thinking mode, so no reasoning
            # effort variants here.
            tools = true;
            input = [ "text" ];
            output = [ "text" ];
          };
          limit = {
            context = metadata.bonsai.context;
            output = metadata.bonsai.output;
          };
        };
      };
    };
  };

  settings = {
    # V2 keeps the provider and model but not a variant in the root default.
    model = "llama-swap/Qwen3.8-Flash-Next";

    # V2 allows access outside the project by default; keep that behaviour.
    permissions = [
      {
        action = "external_directory";
        resource = "*";
        effect = "allow";
      }
    ];

    providers = providers;
  };

  # Render a programs.mcp server in the native V2 shape instead of the flat
  # V1 shape that Home Manager's OpenCode integration produces.
  toV2Server =
    _: server:
    let
      isRemote = server ? url && server.url != null;
      environment = lib.mapAttrs (
        _: value: if builtins.isAttrs value && value ? file then "{file:${value.file}}" else value
      ) (server.env or { });
    in
    {
      type = if isRemote then "remote" else "local";
    }
    // (
      if isRemote then
        {
          inherit (server) url;
        }
        // lib.optionalAttrs ((server.headers or { }) != { }) { inherit (server) headers; }
        // lib.optionalAttrs ((server.oauth or null) != null) { inherit (server) oauth; }
      else
        {
          command = [ server.command ] ++ (server.args or [ ]);
        }
        // lib.optionalAttrs (environment != { }) { inherit environment; }
    )
    // lib.optionalAttrs ((server.timeout or null) != null) { inherit (server) timeout; }
    // lib.optionalAttrs (!(server.enabled or true)) { disabled = true; };
in
{
  home-manager.users.nikolai =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ ../../../../shared/home/ai.nix ];

      home.packages = with pkgs.unstable; [
        nodejs
        code-cursor
        cursor-cli
      ];

      # Chrome DevTools MCP is not packaged in nixpkgs, so it runs from npm.
      # Pin the version: a floating `@latest` would change the tool surface
      # under a running agent. NixOS ships Chromium instead of Chrome, so the
      # binary has to be passed explicitly. The first start also downloads the
      # package, hence the longer startup timeout.
      programs.mcp.servers.chrome-devtools = {
        command = "${pkgs.unstable.nodejs}/bin/npx";
        args = [
          "-y"
          "chrome-devtools-mcp@1.13.0"
          "--executablePath=${pkgs.unstable.chromium}/bin/chromium"
          # Google collects tool usage statistics unless told otherwise.
          "--no-usage-statistics"
          "--headless"
        ];
        timeout.startup = 120000;
        enabled = true;
      };

      programs.opencode = {
        enable = true;

        settings = settings // {
          # Unload idle locations (and the MCP servers they own) after ten
          # minutes. Running sessions, pending questions and background jobs
          # keep their location alive. V2 has no per-server MCP TTL.
          experimental.location_idle_timeout = "10 minutes";

          mcp = {
            timeout.startup = 45000;
            servers = lib.mapAttrs toV2Server config.programs.mcp.servers;
          };
        };

        agents = {
          architect = ../../../../shared/files/agents/architect.md;
          developer = ../../../../shared/files/agents/developer.md;
          reviewer = ../../../../shared/files/agents/reviewer.md;
        };

        web = {
          enable = true;
          extraArgs = [
            "--service"
            "--hostname"
            "0.0.0.0"
            "--port"
            "1716"
            "--print-logs"
            "--log-level"
            "debug"
          ];
        };
      };

      # `--service` reads the password only from service-prod.json, so render
      # that file from sops instead of using an env file.
      sops.secrets."opencode-password" = { };

      sops.templates."opencode-service-prod.json" = {
        content = builtins.toJSON {
          password = config.sops.placeholder."opencode-password";
        };
        # sops-nix symlinks the rendered file here, replacing whatever is there.
        path = "${config.xdg.configHome}/opencode/service-prod.json";
      };

      # sops-nix renders the file during activation; do not race it on boot.
      systemd.user.services.opencode-web.Unit.After = [ "sops-nix.service" ];

      # Serve the web UI built from the pinned OpenCode source.
      systemd.user.services.opencode-web.Service.Environment = [
        "OPENCODE_WEB_DIR=${opencodeWeb}"
      ];

      # OpenCode V2 reads terminal settings from a single global cli.json
      # instead of tui.json, and Home Manager has no option for it.
      xdg.configFile."opencode/cli.json".source = (pkgs.formats.json { }).generate "cli.json" {
        "$schema" = "https://opencode.ai/v2/cli.json";
        theme = {
          name = "onedarkpro";
          mode = "system";
        };
      };
    };
}
