# Entry point for the AI module tree. Each component lives in its own file.
{ ... }:
{
  imports = [
    ./llama-swap.nix
    ./strata.nix
    ./opencode.nix
    ./ollama.nix
  ];
}
