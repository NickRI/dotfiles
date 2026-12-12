# Ollama service (ROCm build, iGPU). Separate from llama-swap.
{ pkgs, ... }:
{
  services.ollama = {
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
}
