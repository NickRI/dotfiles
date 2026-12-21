# Shared context for the AI modules: model run options, directories, the
# llama.cpp engines, and the helpers used by several submodules.
#
# Imported as a plain function (not a NixOS module) so every submodule can pull
# the same values without ordering concerns:
#
#   let ctx = import ./context.nix { inherit pkgs lib; }; in ...
#
# Nix deduplicates identical derivations, so importing this from several files
# does not rebuild the engines more than once.
{ pkgs, ... }:
let
  # qwen3.8 run options. Change here, then `nixos-rebuild switch`.
  #   kv      fp16 = faster sampled decode (A/B: 33.4 vs 28.4 tok/s), int8 = ~3 GB more headroom
  #   vision  false frees ~1 GB and turns the picture reader off
  #   context 262144 is the full window; 131072 halves the KV (fp16: ~3.2 GB instead of 6.4)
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

  # qwen4 run options. The architecture supports 1M context; 262K is what the
  # VRAM carveout comfortably holds.
  qwen4 = {
    context = 262144;
    parameters = "35B";
    active_parameters = "3B";
    output = 65536;
  };

  # Bonsai 2 9B run options. Dense 9B ternary model; 16K context leaves
  # plenty of headroom to run alongside other models on the iGPU.
  bonsai = {
    context = 16384;
    parameters = "9B";
    active_parameters = "9B";
    output = 16384;
  };

  # Base directories under /var/lib/llama-swap (service state dir).
  llamaSwapDir = "/var/lib/llama-swap";
  modelsDir = "${llamaSwapDir}/models";
  strataDir = "${llamaSwapDir}/strata";
  strataDataDir = "${llamaSwapDir}/strata-data";

  # Values llama-swap exposes in /v1/models (kv/vision stay out of the API).
  extractMetadata =
    cfg:
    removeAttrs cfg [
      "kv"
      "vision"
    ];
  metadata = {
    qwen38 = extractMetadata qwen38;
    qwen36 = extractMetadata qwen36;
    qwen4 = extractMetadata qwen4;
    bonsai = extractMetadata bonsai;
  };

  # Flags shared by every llama-server model (Vulkan offload, FA, MTP
  # speculative decoding, batch tuning). Keeps the per-model cmd strings short.
  commonFlags = "-ngl all --load-mode mmap -fa on --jinja --offline --fit off --spec-type draft-mtp --spec-draft-n-max 2 -ngld all --batch-size 2048 --ubatch-size 2048";

  # Common llama-swap model config (health check, proxy, TTL).
  llamaSwapBase = {
    checkEndpoint = "/health";
    proxy = "http://127.0.0.1:\${PORT}";
    ttl = 3600;
  };

  # Engines. qwen3.6 uses the b12994 upstream Vulkan binary; qwen4 has two
  # variants: the latest plain upstream build and the patched RDNA3
  # (880M/890M) build with its opt-in env knobs.
  llamaVulkan = import ./engines/llama-cpp-upstream.nix {
    inherit pkgs;
    version = "b12994";
    hash = "sha256-FHsOpCg711obzioJ+6DYZoUndlgSQmvv3wrKgO/MQsI=";
  };
  llamaVulkanLatest = import ./engines/llama-cpp-upstream.nix {
    inherit pkgs;
    version = "b13385";
    hash = "sha256-JPhGOY2BVprBeLaGDUOVdsLVYuKWXS7efsXfmPX6EqM=";
  };
  qwen4Vulkan880m = import ./engines/llama-qwen4-880m/engine.nix { inherit pkgs; };
  qwen4EngineEnv = import ./engines/llama-qwen4-880m/env.nix;
  llamaBonsai = import ./engines/llama-cpp-bonsai.nix { inherit pkgs; };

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
        exe = "${strataDir}/engine/strata-vision-hip";
        cpu_exe = "${strataDir}/engine/strata-vision";
        mmproj = "${strataDataDir}/models/IQ2_XS/mmproj-Qwen3.8-Flash-Next-BF16.gguf";
        model = "${strataDataDir}/models/IQ2_XS/Qwen3.8-Flash-Next-GSQ-RCO-IQ2_XS-00001-of-00002.gguf";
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

  # The shell command llama-swap runs for the strata (qwen3.8) engine.
  serve =
    config:
    "cd ${strataDir} && exec ./result/bin/strata-serve --engine strata --config ${config} --port \${PORT}";
in
{
  inherit
    qwen38
    qwen36
    qwen4
    bonsai
    metadata
    commonFlags
    llamaSwapBase
    llamaSwapDir
    modelsDir
    strataDir
    strataDataDir
    llamaVulkan
    llamaVulkanLatest
    qwen4Vulkan880m
    qwen4EngineEnv
    llamaBonsai
    runConfig
    serve
    ;
}
