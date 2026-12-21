# llama-swap service: the model catalog, the model-swap matrix, the systemd
# unit, the service user and the state directories.
{ pkgs, lib, ... }:
let
  ctx = import ./context.nix { inherit pkgs lib; };
  metadata = ctx.metadata;
  # qwen4 runs the patched build with its opt-in env knobs. Use an absolute
  # coreutils `env` because the service has a minimal PATH.
  # Q4 code-optimized decode stack: CodeMTP + d2t with deeper adaptive drafts.
  q4DeepEnv = lib.concatStringsSep " " (
    ctx.qwen4EngineEnv
    ++ [
      "LLAMA_SPEC_P_MIN_POS=0,0.35,0.35,0.7,0.85"
      "LLAMA_SPEC_P_CONT_POS=0,0,0.6,0.7"
      "LLAMA_SPEC_DEEP_FROM=3"
      "LLAMA_SPEC_DEEP_ACC=2"
    ]
  );
  qwen4EnvBin = "${pkgs.coreutils}/bin/env";
  bonsaiModel = "${ctx.modelsDir}/Ternary-Bonsai-2-9B-PQ2_0-MTP-Q8_0.gguf";
in
{
  systemd.services.llama-swap = {
    path = [
      pkgs.rocmPackages.rocm-smi
    ];

    serviceConfig = {
      StateDirectory = null;
      DynamicUser = lib.mkForce false;
      # Models live under /var/lib/llama-swap (ReadWritePaths), so the default
      # PrivateTmp sandbox stays on.
      User = "llama-swap";
      Group = "llama-swap";
      ReadWritePaths = [ ctx.llamaSwapDir ];
      SupplementaryGroups = [
        "render"
        "video"
      ];
    };

    environment = {
      HOME = ctx.llamaSwapDir;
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
    "d ${ctx.llamaSwapDir} 0755 llama-swap llama-swap -"
    "d ${ctx.modelsDir} 0755 llama-swap llama-swap -"
    "d /var/cache/llama-swap 0755 llama-swap llama-swap -"
    "d /var/cache/llama-cpp 0755 llama-swap llama-swap -"
  ];

  services.llama-swap = {
    enable = true;
    settings = {
      healthCheckTimeout = 300;
      # Flash-Next wants the whole GPU and runs alone. q36 and q4 may run
      # together when VRAM allows (at full context they may not both fit).
      matrix = {
        vars = {
          q38 = "qwen3.8-flash-next-iq2_xs";
          q36 = "qwen3.6-35b-a3b-ud-q2-k-xl-mtp";
          q4 = "qwen4-35b-a3b-ud-q4-k-xl";
          q4up = "qwen4-35b-a3b-ud-q4-k-xl-upstream";
          bonsai = "ternary-bonsai-2-9b-pq2-0-mtp-q8-0";
        };
        sets = {
          qwen = "q38 | (q36 & q4)";
          # Bonsai is small and may share the GPU with any other model. The
          # upstream Qwen4 A/B variant stays standalone with other Qwens.
          with_bonsai = "bonsai | ((q38 | (q36 & q4) | q4up) & bonsai)";
        };
      };
      models = {
        "qwen3.8-flash-next-iq2_xs" = {
          cmd = "${pkgs.bash}/bin/sh -c '${ctx.serve "strata-iq2_xs.json"}'";
          checkEndpoint = "/health";
          ttl = 3600;
          name = "Qwen3.8-Flash-Next IQ2_XS (${metadata.qwen38.parameters}, ${metadata.qwen38.active_parameters} active)";
          description = "125B total parameters, ~6B active per token, plus a 51B n-gram embedding table; ${
            toString (metadata.qwen38.context / 1024)
          }K context, full expert cache (33 GiB)";
          metadata = metadata.qwen38;
        };
        "qwen3.6-35b-a3b-ud-q2-k-xl-mtp" = ctx.llamaSwapBase // {
          # The file lives in /var/lib/llama-swap/models: llama-swap cannot
          # read /home/nikolai (0700). Put new models there.
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${ctx.llamaVulkan}/bin/llama-server -m ${ctx.modelsDir}/Qwen3.6-35B-A3B-UD-Q2_K_XL-MTP.gguf --host 127.0.0.1 --port \${PORT} -c ${toString metadata.qwen36.context} --reasoning-budget 512 --parallel 1 ${ctx.commonFlags}'";
          name = "Qwen3.6-35B-A3B UD-Q2_K_XL MTP";
          description = "${metadata.qwen36.parameters} total, ~${metadata.qwen36.active_parameters} active, UD-Q2_K_XL, MTP speculative decoding (draft 2), 1 slot, Vulkan";
          metadata = metadata.qwen36;
        };
        # Qwen4 UD-Q4_K_XL with the fork's code-optimized decode stack:
        # CodeMTP (Q8_0) + d2t-64K (Q4_K) shards, deeper adaptive drafts.
        # Files live under /var/lib/llama-swap/models/qwen4 (engram on CPU).
        # --image-min-tokens 1024: the build's own recommendation for Qwen-VL;
        # without it small images get ~160 vision tokens and OCR hallucinates.
        "qwen4-35b-a3b-ud-q4-k-xl" = ctx.llamaSwapBase // {
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${qwen4EnvBin} ${q4DeepEnv} ${ctx.qwen4Vulkan880m}/bin/llama-server -m ${ctx.modelsDir}/qwen4/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --mmproj ${ctx.modelsDir}/qwen4/mmproj-BF16.gguf --image-min-tokens 1024 --shard ${ctx.modelsDir}/qwen4/shards/qwen4-d2t-64k-q4_K.gguf,${ctx.modelsDir}/qwen4/shards/qwen4-codemtp-blk40-q8_0.gguf --host 127.0.0.1 --port \${PORT} -c ${toString metadata.qwen4.context} --parallel 1 --lazy-mode on -ot per_layer_token_embd=CPU --cache-type-k q8_0 --cache-type-v q8_0 -ngl all --load-mode mmap -fa on --jinja --offline --fit off --batch-size 2048 --ubatch-size 2048 --spec-type draft-mtp --spec-draft-n-max 5 --spec-draft-p-min 0.35'";
          name = "Qwen4-35B-A3B UD-Q4_K_XL (CodeMTP)";
          description = "${metadata.qwen4.parameters} total, ~${metadata.qwen4.active_parameters} active, UD-Q4_K_XL + CodeMTP/d2t decode stack, ${
            toString (metadata.qwen4.context / 1024)
          }K context, q8_0 KV, vision (mmproj), patched Vulkan build";
          metadata = metadata.qwen4;
        };
        # Qwen4 UD-Q4_K_XL on the plain upstream Vulkan build (latest tag).
        # No CodeMTP/d2t shards: upstream --shard only adds tensors (the fork's
        # patch replaces blk.40), so this uses the native MTP head from the main
        # GGUF. Kept as an A/B variant against the patched fork above; same
        # context, KV type, vision and decode knobs.
        "qwen4-35b-a3b-ud-q4-k-xl-upstream" = ctx.llamaSwapBase // {
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${ctx.llamaVulkanLatest}/bin/llama-server -m ${ctx.modelsDir}/qwen4/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --mmproj ${ctx.modelsDir}/qwen4/mmproj-BF16.gguf --image-min-tokens 1024 --host 127.0.0.1 --port \${PORT} -c ${toString metadata.qwen4.context} --parallel 1 --lazy-mode on -ot per_layer_token_embd=CPU --cache-type-k q8_0 --cache-type-v q8_0 -ngl all --load-mode mmap -fa on --jinja --offline --fit off --batch-size 2048 --ubatch-size 2048 --spec-type draft-mtp --spec-draft-n-max 2'";
          name = "Qwen4-35B-A3B UD-Q4_K_XL (upstream)";
          description = "${metadata.qwen4.parameters} total, ~${metadata.qwen4.active_parameters} active, UD-Q4_K_XL, native MTP (draft 2), ${
            toString (metadata.qwen4.context / 1024)
          }K context, q8_0 KV, vision (mmproj), upstream Vulkan";
          metadata = metadata.qwen4;
        };
        # Bonsai 2 9B ternary (PQ2_0) with its built-in MTP draft head. Needs
        # the PrismML fork; file staged under /var/lib/llama-swap/models.
        # Pin to Vulkan0 so there is no silent CPU fallback, and move the token
        # embedding to GPU too (otherwise mmap leaves it CPU_Mapped).
        "ternary-bonsai-2-9b-pq2-0-mtp-q8-0" = ctx.llamaSwapBase // {
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${ctx.llamaBonsai}/bin/llama-server -m ${bonsaiModel} --host 127.0.0.1 --port \${PORT} -c ${toString metadata.bonsai.context} --parallel 1 --cache-type-k q8_0 --cache-type-v q8_0 --kv-offload --device Vulkan0 --spec-draft-device Vulkan0 -ot token_embd.weight=Vulkan0 ${ctx.commonFlags}'";
          name = "Ternary-Bonsai-2-9B PQ2_0 MTP";
          description = "${metadata.bonsai.parameters} dense ternary (PQ2_0), MTP speculative decoding (draft 2), ${
            toString (metadata.bonsai.context / 1024)
          }K context, q8_0 KV, fully on Vulkan0 (PrismML fork)";
          metadata = metadata.bonsai;
        };
      };
    };
  };
}
