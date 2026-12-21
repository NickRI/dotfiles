# Upstream llama.cpp Vulkan binary, pinned per caller.
#
# Temporary: nixpkgs ships an older llama.cpp; keep the upstream published
# Vulkan binary until nixpkgs catches up. Qwen3.6 uses b12994; Qwen4 has two
# variants: the plain upstream build (latest tag) and the patched 880M/890M
# build in engines/llama-qwen4-880m.
# TODO: once a nixpkgs llama.cpp supports Qwen4 + its MTP head, replace these
# with pkgs.llama-cpp-vulkan.
{
  pkgs,
  version,
  hash,
}:
pkgs.stdenv.mkDerivation {
  pname = "llama-cpp";
  version = "1.1.1-${version}";
  src = pkgs.fetchurl {
    url = "https://github.com/ggml-org/llama.cpp/releases/download/${version}/llama-${version}-bin-ubuntu-vulkan-x64.tar.gz";
    inherit hash;
  };
  sourceRoot = "llama-${version}";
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
