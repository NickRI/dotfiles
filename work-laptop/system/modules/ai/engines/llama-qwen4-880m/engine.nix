# Patched llama.cpp for Qwen4 on RDNA3 iGPUs (Radeon 880M/890M).
#
# Applies the 30 patches from enruben/qwen4-vulkan-880m on top of llama.cpp
# a274a39, builds the Vulkan backend, and returns a wrapped llama-server with a
# working LD_LIBRARY_PATH.
#
# The patch set is pulled from the upstream repo at the commit we benchmarked
# (f246b3f), so nothing is vendored in the dotfiles tree.
{ pkgs }:
let
  # Upstream fork, pinned to the tested commit. Only `patches/` is used.
  qwen4Repo = pkgs.fetchzip {
    url = "https://github.com/enruben/qwen4-vulkan-880m/archive/f246b3f0e88186326fc512a0fd5b46f8528d5cd2.tar.gz";
    sha256 = "sha256-KUJLhvjy3uD2iWwRm8QD763UNWNIeD+3USYzjlxuhwE=";
  };

  # llama.cpp base commit (2026-12-04, adds "model: qwen4 (#33626)").
  llamaSrc = pkgs.fetchurl {
    url = "https://github.com/ggml-org/llama.cpp/archive/a274a39.tar.gz";
    sha256 = "sha256-0zHCelBJreo3rSk0IEd128FmUB+LvOlJ0pY4gnqYW2o=";
  };

  # Apply the patch series on a throwaway git repo (the series is a git-am set).
  patchedSrc = pkgs.stdenv.mkDerivation {
    pname = "llama-cpp-patched";
    version = "1.1.1-qwen4-vulkan";

    src = llamaSrc;

    nativeBuildInputs = [
      pkgs.git
      pkgs.patch
      pkgs.cacert
    ];

    # Source-only derivation: no default configure/build.
    dontBuild = true;
    dontConfigure = true;

    patchPhase = ''
      echo "Initializing git repo for patch application..."
      git init
      git config user.name "Nix"
      git config user.email "nix@localhost"
      git add -A
      git commit -m "Initial commit" --allow-empty

      echo "Applying $(ls ${qwen4Repo}/patches/*.patch | wc -l) patches..."
      for patch in ${qwen4Repo}/patches/*.patch; do
        echo "  Applying $(basename "$patch")..."
        git am "$patch" || {
          echo "Failed to apply $patch"
          git am --abort
          exit 1
        }
      done
      echo "All patches applied successfully"

      # Local patch 0031: qwen3-coder parser fixes from upstream d9fdc03
      # (#33701 named tool_choice, #33772 empty-string parameter). The fork's
      # a274a39 base predates both; the delta touches only this file.
      echo "  Applying local patch 0031 (qwen3-coder parser fixes)..."
      patch -p1 --batch --forward < ${
        ./patches/0031-qwen3-coder-named-tool-choice-and-empty-param.patch
      }
    '';

    installPhase = ''
      mkdir -p $out
      cp -a . $out/
    '';
  };

  # Vulkan build.
  llamaVulkan = pkgs.stdenv.mkDerivation {
    pname = "llama-cpp-vulkan-qwen4";
    version = "1.1.1-qwen4";

    src = patchedSrc;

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

      BUILD_DIR="."
      if [ -d "build/bin" ]; then
        BUILD_DIR="build"
      elif [ -d "bin" ]; then
        BUILD_DIR="."
      fi

      echo "Installing from $BUILD_DIR"

      if [ -d "$BUILD_DIR/bin" ]; then
        cp -a $BUILD_DIR/bin/* $out/bin/
        cp -a $BUILD_DIR/bin/*.so* $out/lib/ 2>/dev/null || true
      else
        echo "Error: no bin directory found in $BUILD_DIR"
        ls -la
        exit 1
      fi

      echo "Fixing RPATH in binaries..."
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
    name = "llama-server-qwen4";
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
