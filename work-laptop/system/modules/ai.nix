{ pkgs, lib, ... }:

let
  # qwen3.8 run options. Change here, then `nixos-rebuild switch`.
  #   kv      fp16 = faster sampled decode (A/B: 33.4 vs 28.4 tok/s), int8 = ~3 GB more headroom
  #   vision  false frees ~1 GB and turns the picture reader off
  #   context 131072 halves the KV (fp16: ~3.2 GB instead of 6.4)
  qwen38 = {
    context = 262144;
    kv = "int8";
    vision = true;
    parameters = "125B";
    active_parameters = "6B";
    output = 65536;
  };

  # qwen3.6 MTP run options. Native 262K context per HF docs, 128K is the
  # recommended minimum for thinking. llama.cpp reads max_seq_len from GGUF
  # so this matches the runtime flag.
  qwen36 = {
    context = 131072;
    parameters = "35B";
    active_parameters = "3B";
    output = 65536;
  };

  # qwen4 run options. The architecture supports 1M context; 64K keeps the
  # KV small and matches the short agent sessions we run here.
  qwen4 = {
    context = 131072;
    parameters = "35B";
    active_parameters = "3B";
    output = 65536;
  };

  # Vulkan build for the llama.cpp models served by llama-swap. Temporary:
  # nixpkgs ships 1.1.0 (`pkgs.unstable.llama-cpp-vulkan`), which predates
  # Qwen4 support; v1.1.1 is the first release with it. Use upstream's
  # published Vulkan binary until nixpkgs catches up.
  # TODO: once a nixpkgs llama.cpp supports Qwen4, delete this derivation
  # and use pkgs.llama-cpp again instead of this custom build.
  llamaVulkan = pkgs.stdenv.mkDerivation {
    pname = "llama-cpp";
    version = "1.1.1-b12994";
    src = pkgs.fetchurl {
      url = "https://github.com/ggml-org/llama.cpp/releases/download/b12994/llama-b12994-bin-ubuntu-vulkan-x64.tar.gz";
      hash = "sha256-FHsOpCg711obzioJ+6DYZoUndlgSQmvv3wrKgO/MQsI=";
    };
    sourceRoot = "llama-b12994";
    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];
    buildInputs = [
      pkgs.stdenv.cc.cc.lib
      pkgs.openssl
      pkgs.vulkan-loader
      pkgs.zlib
    ];
    installPhase = ''
      mkdir -p $out/lib/llama-cpp $out/bin
      cp -a . $out/lib/llama-cpp/
      makeWrapper $out/lib/llama-cpp/llama-server $out/bin/llama-server \
        --prefix LD_LIBRARY_PATH : "$out/lib/llama-cpp:${
          pkgs.lib.makeLibraryPath [
            pkgs.stdenv.cc.cc.lib
            pkgs.openssl
            pkgs.vulkan-loader
            pkgs.zlib
          ]
        }"
    '';
  };

  # Values llama-swap exposes in /v1/models (kv/vision stay out of the API).
  metadata = {
    qwen38 = {
      inherit (qwen38)
        context
        parameters
        active_parameters
        output
        ;
    };
    qwen36 = {
      inherit (qwen36)
        context
        parameters
        active_parameters
        output
        ;
    };
    qwen4 = {
      inherit (qwen4)
        context
        parameters
        active_parameters
        output
        ;
    };
  };

  dropArg =
    flag: args:
    let
      go =
        acc: rest:
        if rest == [ ] then
          acc
        else if builtins.head rest == flag then
          go acc (if builtins.length rest >= 2 then builtins.tail (builtins.tail rest) else [ ])
        else
          go (acc ++ [ (builtins.head rest) ]) (builtins.tail rest);
    in
    go [ ] args;

  # The run config from shared/files/strata with the context, KV type and
  # picture reader chosen above.
  runConfig =
    {
      context,
      kv,
      vision,
      file,
    }:
    let
      cfg = builtins.fromJSON (builtins.readFile file);
      args =
        (dropArg "--kv" cfg.args)
        ++ [
          "--kv"
          kv
        ]
        ++ (if vision then [ "--vision" ] else [ ]);
      visionSection = {
        exe = "/var/lib/llama-swap/strata/engine/strata-vision-hip";
        cpu_exe = "/var/lib/llama-swap/strata/engine/strata-vision";
        mmproj = "/var/lib/llama-swap/strata-data/models/IQ2_XS/mmproj-Qwen3.8-Flash-Next-BF16.gguf";
        model = "/var/lib/llama-swap/strata-data/models/IQ2_XS/Qwen3.8-Flash-Next-GSQ-RCO-IQ2_XS-00001-of-00002.gguf";
        gpu = true;
        max_tokens = 1024;
      };
    in
    cfg
    // {
      inherit args;
      user_args = [
        "--max-context"
        (toString context)
      ];
    }
    // (if vision then { vision = visionSection; } else { });

  # The shell command llama-swap runs for every model.
  serve =
    config:
    "cd /var/lib/llama-swap/strata && exec ./result/bin/strata-serve --engine strata --config ${config} --port \${PORT}";

  # Native OpenCode V2 provider config. Only local models are configured:
  # OpenCode discovers the Ollama models on its own.
  providers = {
    llama-swap = {
      name = "llama-swap (local)";
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = "http://127.0.0.1:8080/v1";
        # Models are unloaded after ten minutes, so a cold start can take a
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
          modelID = "qwen4-35b-a3b-ud-q2-k-xl";
          name = "Qwen4-35B-A3B ${metadata.qwen4.parameters} / ${metadata.qwen4.active_parameters}";
          capabilities = {
            tools = true;
            input = [ "text" ];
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
      imports = [ ../../../shared/home/ai.nix ];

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
          architect = ../../../shared/files/agents/architect.md;
          developer = ../../../shared/files/agents/developer.md;
          reviewer = ../../../shared/files/agents/reviewer.md;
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

  systemd.services.llama-swap = {
    path = [
      pkgs.rocmPackages.rocm-smi
    ];

    serviceConfig = {
      StateDirectory = null;
      DynamicUser = lib.mkForce false;
      User = "llama-swap";
      Group = "llama-swap";
      ReadWritePaths = [ "/var/lib/llama-swap" ];
      SupplementaryGroups = [
        "render"
        "video"
      ];
    };

    environment = {
      HOME = "/var/lib/llama-swap";
      XDG_CACHE_HOME = "/var/cache/llama-swap";
      HF_HOME = "/var/cache/llama-swap/huggingface";
      HF_HUB_CACHE = "/var/cache/llama-swap/huggingface/hub";
      LLAMA_CACHE = "/var/cache/llama-swap/huggingface/hub";
      MESA_SHADER_CACHE_DIR = "/var/cache/llama-swap/mesa";
    };
  };

  users.users.llama-swap = {
    isSystemUser = true;
    group = "llama-swap";
    extraGroups = [
      "render"
      "video"
      "users"
    ];
  };

  users.groups.llama-swap = { };

  # Run configs live in the dotfiles repo; /etc/strata is the deployed copy
  # and the paths the strata dir and llama-swap use are symlinks to it.
  environment.etc = {
    "strata/strata-iq2_xs.json".source = pkgs.writeText "strata-iq2_xs.json" (
      builtins.toJSON (runConfig {
        inherit (qwen38) context kv vision;
        file = ../../../shared/files/strata/strata-iq2_xs.json;
      })
    );
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/llama-swap 0755 llama-swap llama-swap -"
    "d /var/lib/llama-swap/models 0755 llama-swap llama-swap -"
    "d /var/cache/llama-swap 0755 llama-swap llama-swap -"
    "d /var/cache/llama-cpp 0755 llama-swap llama-swap -"
    # Manual test runs (as nikolai) must not leave logs the service cannot append to.
    "f /var/lib/llama-swap/strata/strata-iq2_xs.log 0664 llama-swap users -"
    "L+ /var/lib/llama-swap/strata/strata-iq2_xs.json - - - - /etc/strata/strata-iq2_xs.json"
  ];

  services = {
    llama-swap = {
      enable = true;
      settings = {
        healthCheckTimeout = 300;
        # Flash-Next wants the whole GPU and runs alone. The two 35B models
        # fit together, so q36 and q4 can serve concurrently.
        matrix = {
          vars = {
            q38 = "qwen3.8-flash-next-iq2_xs";
            q36 = "qwen3.6-35b-a3b-ud-q2-k-xl-mtp";
            q4 = "qwen4-35b-a3b-ud-q2-k-xl";
          };
          sets.qwen = "q38 | (q36 & q4)";
        };
        models = {
          "qwen3.8-flash-next-iq2_xs" = {
            cmd = "${pkgs.bash}/bin/sh -c '${serve "strata-iq2_xs.json"}'";
            checkEndpoint = "/health";
            ttl = 600;
            name = "Qwen3.8-Flash-Next IQ2_XS (${metadata.qwen38.parameters}, ${metadata.qwen38.active_parameters} active)";
            description = "125B total parameters, ~6B active per token, plus a 51B n-gram embedding table; ${
              toString (metadata.qwen38.context / 1024)
            }K context, full expert cache (33 GiB)";
            metadata = metadata.qwen38;
          };
          "qwen3.6-35b-a3b-ud-q2-k-xl-mtp" = {
            # The file lives in /var/lib/llama-swap/models: llama-swap cannot
            # read /home/nikolai (0700). Put new models there.
            # mmap avoids a full host-RAM copy and `-ngl all` keeps every
            # layer plus the KV cache in VRAM (llama.cpp 1.x replaced the old
            # `--no-mmap` with `--load-mode`).
            cmd = "${pkgs.bash}/bin/sh -c 'exec ${llamaVulkan}/bin/llama-server -m /var/lib/llama-swap/models/Qwen3.6-35B-A3B-UD-Q2_K_XL-MTP.gguf --host 127.0.0.1 --port \${PORT} -ngl all --load-mode mmap -c ${toString metadata.qwen36.context} -fa on --jinja --reasoning-budget 512 --parallel 2 --offline --fit off --spec-type draft-mtp --spec-draft-n-max 2 -ngld all'";
            checkEndpoint = "/health";
            proxy = "http://127.0.0.1:\${PORT}";
            ttl = 600;
            name = "Qwen3.6-35B-A3B UD-Q2_K_XL MTP";
            description = "${metadata.qwen36.parameters} total, ~${metadata.qwen36.active_parameters} active, UD-Q2_K_XL, MTP speculative decoding (draft 2), 2 slots, Vulkan";
            metadata = metadata.qwen36;
          };
          "qwen4-35b-a3b-ud-q2-k-xl" = {
            # Download into /var/lib/llama-swap/models/qwen4: llama-swap
            # cannot read /home/nikolai (0700). Keep the 20B engram table on
            # the host (`-ot per_layer_token_embd=CPU`); with lazy mmap it can
            # stay in RAM or on disk and leaves VRAM headroom.
            cmd = "${pkgs.bash}/bin/sh -c 'exec ${llamaVulkan}/bin/llama-server -m /var/lib/llama-swap/models/qwen4/UD-Q2_K_XL/Qwen4-35B-A3B-UD-Q2_K_XL-00001-of-00002.gguf --mmproj /var/lib/llama-swap/models/qwen4/mmproj-BF16.gguf -md /var/lib/llama-swap/strata-data/qwen4-mtp/mtp-Qwen4-35B-A3B-Q4_K.gguf --host 127.0.0.1 --port \${PORT} -ngl all -c ${toString metadata.qwen4.context} -fa on --jinja --parallel 1 --offline --fit off --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --spec-type draft-mtp --spec-draft-n-max 2 -ngld all'";
            checkEndpoint = "/health";
            proxy = "http://127.0.0.1:\${PORT}";
            ttl = 600;
            name = "Qwen4-35B-A3B UD-Q2_K_XL MTP";
            description = "${metadata.qwen4.parameters} total, ~${metadata.qwen4.active_parameters} active, UD-Q2_K_XL, ${
              toString (metadata.qwen4.context / 1024)
            }K context, updated MTP head, speculative decoding (draft 2), Vulkan";
            metadata = metadata.qwen4;
          };
        };
      };
    };
    ollama = {
      enable = true;
      package = pkgs.unstable.ollama-rocm;
      environmentVariables = {
        OLLAMA_IGPU_ENABLE = "1";
        HSA_ENABLE_SDMA = "0";
        OLLAMA_DEBUG = "1";
      };

      group = [
        "video"
        "render"
      ];
    };
  };
}
