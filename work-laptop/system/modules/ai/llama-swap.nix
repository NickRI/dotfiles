# llama-swap service: the model catalog, the model-swap matrix, the systemd
# unit, the service user and the state directories.
{ pkgs, lib, ... }:
let
  ctx = import ./context.nix { inherit pkgs lib; };
  metadata = ctx.metadata;
  # qwen4 runs the patched build with its opt-in env knobs. Use an absolute
  # coreutils `env` because the service has a minimal PATH.
  qwen4Env = lib.concatStringsSep " " ctx.qwen4EngineEnv;
  qwen4EnvBin = "${pkgs.coreutils}/bin/env";
in
{
  systemd.services.llama-swap = {
    path = [
      pkgs.rocmPackages.rocm-smi
    ];

    serviceConfig = {
      StateDirectory = null;
      DynamicUser = lib.mkForce false;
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
          cmd = "${pkgs.bash}/bin/sh -c '${ctx.serve "strata-iq2_xs.json"}'";
          checkEndpoint = "/health";
          ttl = 600;
          name = "Qwen3.8-Flash-Next IQ2_XS (${metadata.qwen38.parameters}, ${metadata.qwen38.active_parameters} active)";
          description = "125B total parameters, ~6B active per token, plus a 51B n-gram embedding table; ${
            toString (metadata.qwen38.context / 1024)
          }K context, full expert cache (33 GiB)";
          metadata = metadata.qwen38;
        };
        "qwen3.6-35b-a3b-ud-q2-k-xl-mtp" = ctx.llamaSwapBase // {
          # The file lives in /var/lib/llama-swap/models: llama-swap cannot
          # read /home/nikolai (0700). Put new models there.
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${ctx.llamaVulkan}/bin/llama-server -m ${ctx.modelsDir}/Qwen3.6-35B-A3B-UD-Q2_K_XL-MTP.gguf --host 127.0.0.1 --port \${PORT} -c ${toString metadata.qwen36.context} --reasoning-budget 512 --parallel 2 ${ctx.commonFlags}'";
          name = "Qwen3.6-35B-A3B UD-Q2_K_XL MTP";
          description = "${metadata.qwen36.parameters} total, ~${metadata.qwen36.active_parameters} active, UD-Q2_K_XL, MTP speculative decoding (draft 2), 2 slots, Vulkan";
          metadata = metadata.qwen36;
        };
        "qwen4-35b-a3b-ud-q2-k-xl" = ctx.llamaSwapBase // {
          # Keep the 20B engram table on the host (`-ot per_layer_token_embd=CPU`);
          # with lazy mmap it can stay in RAM or on disk and leaves VRAM headroom.
          cmd = "${pkgs.bash}/bin/sh -c 'exec ${qwen4EnvBin} ${qwen4Env} ${ctx.qwen4Vulkan880m}/bin/llama-server -m ${ctx.modelsDir}/qwen4/UD-Q2_K_XL/Qwen4-35B-A3B-UD-Q2_K_XL-00001-of-00002.gguf --mmproj ${ctx.modelsDir}/qwen4/mmproj-BF16.gguf -md ${ctx.strataDataDir}/qwen4-mtp/mtp-Qwen4-35B-A3B-Q4_K.gguf --host 127.0.0.1 --port \${PORT} -c ${toString metadata.qwen4.context} --parallel 1 --lazy-mode on -ot per_layer_token_embd=CPU ${ctx.commonFlags}'";
          name = "Qwen4-35B-A3B UD-Q2_K_XL MTP";
          description = "${metadata.qwen4.parameters} total, ~${metadata.qwen4.active_parameters} active, UD-Q2_K_XL, ${
            toString (metadata.qwen4.context / 1024)
          }K context, patched Vulkan build (880M/890M), speculative decoding (draft 2)";
          metadata = metadata.qwen4;
        };
      };
    };
  };
}
