# Upstream llama.cpp Vulkan binary (b12994), used by the Qwen3.6 model.
#
# Temporary: nixpkgs ships an older llama.cpp; keep the upstream published
# Vulkan binary until nixpkgs catches up. Qwen4 uses the patched 880M/890M
# build in engines/llama-qwen4-880m instead.
# TODO: once a nixpkgs llama.cpp supports Qwen4 + its MTP head, replace both
# this file and the patched engine with pkgs.llama-cpp-vulkan.
{ pkgs }:
pkgs.stdenv.mkDerivation {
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
}
