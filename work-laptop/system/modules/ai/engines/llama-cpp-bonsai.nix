# PrismML llama.cpp fork (prism branch) with Vulkan, for ternary Bonsai 2
# models (PQ2_0/PTQ1_0). Upstream llama.cpp rejects PQ2_0 and lacks the
# matching ternary kernels. Pinned to the fork commit we tested locally.
{ pkgs }:
let
  # PrismML fork, commit 751851b (2026-12-14).
  llamaSrc = pkgs.fetchurl {
    url = "https://github.com/PrismML-Eng/llama.cpp/archive/751851bfd6e0cb217eadcb5d086b5affc391db66.tar.gz";
    sha256 = "sha256-0fVLkEV1PSRmEJNoK0b33J9k0fa5id4bpTn2m6Ub7tc=";
  };

  # Vulkan build, same layout as the Qwen4 patched engine.
  llamaVulkan = pkgs.stdenv.mkDerivation {
    pname = "llama-cpp-bonsai";
    version = "1.1.1-751851b";

    src = llamaSrc;

    nativeBuildInputs = [
      pkgs.cmake
      pkgs.shaderc # provides glslc
      pkgs.vulkan-loader
      pkgs.vulkan-headers
      pkgs.pkg-config
      pkgs.patchelf
    ];

    buildInputs = [
      pkgs.stdenv.cc.cc.lib
      pkgs.openssl
      pkgs.zlib
    ];

    cmakeFlags = [
      "-DGGML_VULKAN=ON"
      "-DCMAKE_BUILD_TYPE=Release"
      "-DBUILD_SHARED_LIBS=ON"
      "-DGGML_NATIVE=ON"
      "-DLLAMA_CURL=OFF"
    ];

    # The cmake RPATH points at /build; disable the automatic fixup and set a
    # clean RPATH ourselves in installPhase.
    dontFixup = true;

    installPhase = ''
      mkdir -p $out/bin $out/lib
      cp -a bin/* $out/bin/
      cp -a bin/*.so* $out/lib/ 2>/dev/null || true

      RPATH="${
        pkgs.lib.makeLibraryPath [
          pkgs.vulkan-loader
          pkgs.stdenv.cc.cc.lib
          pkgs.openssl
          pkgs.zlib
        ]
      }"

      for f in $out/bin/* $out/lib/*.so*; do
        if [ -f "$f" ] && file "$f" | grep -q "ELF"; then
          patchelf --set-rpath "$RPATH" "$f" 2>/dev/null || true
        fi
      done
    '';
  };

  # Wrapper that prepends the llama libs and the system libs to LD_LIBRARY_PATH
  # so llama-swap (running as the llama-swap user) can exec it directly.
  llamaServer = pkgs.symlinkJoin {
    name = "llama-server-bonsai";
    paths = [ llamaVulkan ];
    buildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/llama-server \
        --prefix LD_LIBRARY_PATH : "${llamaVulkan}/lib:${
          pkgs.lib.makeLibraryPath [
            pkgs.vulkan-loader
            pkgs.stdenv.cc.cc.lib
            pkgs.openssl
            pkgs.zlib
          ]
        }"
    '';
  };
in
llamaServer
