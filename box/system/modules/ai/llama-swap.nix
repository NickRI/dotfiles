# llama-swap for the box: the openset-llm engine, the model catalog and the
# systemd unit.
#
# The engine is built from openset-llm's pinned PrismML llama.cpp fork plus
# its patches (see engines/openset-llm.nix). Models live under
# /var/lib/llama-swap/models so the llama-swap service user can read them.
{ pkgs, lib, ... }:
let
  engine = import ./engines/openset-llm.nix { inherit pkgs; };
  llamaSwapDir = "/var/lib/llama-swap";
  modelsDir = "${llamaSwapDir}/models";

  # i7-1370P: 6 P-cores (CPU 0-5, up to 5.2 GHz) and 8 E-cores (CPU 6-13,
  # 3.9 GHz). Pin the service to the 6 P-cores plus 2 E-cores; the remaining
  # E-cores only add barrier lag.
  cpuAffinity = "0 1 2 3 4 5 6 7";
  threads = 8;

  # llama-swap substitutes ${PORT} in cmd and proxy; the wrapper scripts take
  # the port as $1.
  proxy = "http://127.0.0.1:\${PORT}";

  # Bonsai 9B: prefer a grafted model.gguf (PTQ1_0 + MTP head), then the
  # PQ2_0-MTP sidecar (a complete model with its own MTP head), then the plain
  # PTQ1_0 base. The first two run with speculative decoding and openset-llm's
  # X1 draft-head fast path.
  bonsai = pkgs.writeShellScript "llama-swap-bonsai-9b" ''
    set -eu
    port=$1
    dir=${modelsDir}/9b
    if [ -f "$dir/model.gguf" ]; then
      model=$dir/model.gguf
      spec=(--spec-type draft-mtp --spec-draft-n-max 2)
    elif [ -f "$dir/mtp-sidecar.gguf" ]; then
      model=$dir/mtp-sidecar.gguf
      spec=(--spec-type draft-mtp --spec-draft-n-max 2)
    else
      model=$dir/base.gguf
      spec=()
    fi
    if [ ''${#spec[@]} -gt 0 ]; then
      export GGML_X1=109 LLAMA_ARG_REPACK=0 X1_MTP_ANCHOR_ONLY=1 \
        X1_DRAFT_VOCAB=65536 \
        X1_DRAFT_IDS=${engine}/share/openset-llm/x1-draft-ids.txt \
        X1_Q6_AS_Q4=1 X1_DRAFT_FALLBACK=0.2
    fi
    exec ${engine}/bin/llama-server \
      -m "$model" \
      --alias bonsai-9b \
      -c 32768 \
      -t ${toString threads} \
      --parallel 1 \
      --host 127.0.0.1 \
      --port "$port" \
      --jinja \
      --offline \
      "''${spec[@]}"
  '';

  qwen2vl = pkgs.writeShellScript "llama-swap-qwen2-vl-2b" ''
    set -eu
    port=$1
    dir=${modelsDir}/qwen2-vl-2b
    exec ${engine}/bin/llama-server \
      -m "$dir/qwen2-vl-2b-q4_k_m.gguf" \
      --mmproj "$dir/mmproj-f16.gguf" \
      --image-min-tokens 1024 \
      --alias qwen2-vl-2b \
      -c 16384 \
      -t ${toString threads} \
      --parallel 1 \
      --host 127.0.0.1 \
      --port "$port" \
      --jinja \
      --offline
  '';
in
{
  systemd.services.llama-swap = {
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "llama-swap";
      Group = "llama-swap";
      CPUAffinity = cpuAffinity;
      ReadWritePaths = [ llamaSwapDir ];
      SupplementaryGroups = [
        "video"
        "render"
      ];
    };

    environment = {
      HOME = llamaSwapDir;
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

  systemd.tmpfiles.rules = [
    "d ${llamaSwapDir} 0755 llama-swap llama-swap -"
    "d ${modelsDir} 0755 llama-swap llama-swap -"
    "d /var/cache/llama-swap 0755 llama-swap llama-swap -"
  ];

  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 9292;
    openFirewall = true;

    settings = {
      healthCheckTimeout = 300;
      # Both models fit in RAM side by side (weights ~2.7 GB + ~2 GB plus
      # KV), so let them run at the same time instead of swapping each
      # other out. Subsets are allowed, so each still runs alone too.
      matrix = {
        vars = {
          bonsai = "bonsai-9b";
          qwen = "qwen2-vl-2b";
        };
        sets = {
          all = "bonsai & qwen";
        };
      };
      models = {
        "bonsai-9b" = {
          cmd = "${bonsai} \${PORT}";
          proxy = proxy;
          checkEndpoint = "/health";
          ttl = 3600;
          name = "Ternary-Bonsai-2-9B (PQ2_0 MTP)";
          description = "9B dense ternary, MTP speculative decoding, 32K context, CPU (openset-llm engine)";
          metadata = {
            parameters = "9B";
            active_parameters = "9B";
            context = 32768;
            output = 16384;
          };
        };
        "qwen2-vl-2b" = {
          cmd = "${qwen2vl} \${PORT}";
          proxy = proxy;
          checkEndpoint = "/health";
          ttl = 3600;
          name = "Qwen2-VL-2B (Q4_K_M)";
          description = "2B vision-language model, 16K context, CPU (openset-llm engine)";
          metadata = {
            parameters = "2B";
            active_parameters = "2B";
            context = 16384;
            output = 4096;
          };
        };
      };
    };
  };
}
