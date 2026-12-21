# openset-llm engine: PrismML's llama.cpp fork (pinned at the commit
# openset-llm's installer checks out) plus openset-llm's patches and CPU
# kernels. Built as a portable x86-64 CPU build (one libggml-cpu-*.so per
# feature level; the loader picks the best one on the host at start).
{ pkgs }:
let
  # openset-llm 0.3.8 (main at 2026-12-09). Only patches/, kernels/ and
  # data/x1-draft-ids.txt are used.
  opensetRepo = pkgs.fetchFromGitHub {
    owner = "opensetlabs";
    repo = "openset-llm";
    rev = "e817f14b0a6cf2f8678f19e978cc237fc1e25474";
    hash = "sha256-er//Ft9WBACvZFtFV3ODBp1jIBk8OE0u0KM/yL1EFh8=";
  };

  # PrismML fork commit pinned by openset-llm's FORK_SHA.
  llamaSrc = pkgs.fetchurl {
    url = "https://github.com/PrismML-Eng/llama.cpp/archive/e3de715222b2667c54a267441159a5729f11155e.tar.gz";
    hash = "sha256-4Nvl/ekWoVqTzxH+ZGezIL8jtrYPynctPBNv34gP2nA=";
  };

  runtimeLibs = [
    pkgs.stdenv.cc.cc.lib
    pkgs.openssl
    pkgs.zlib
  ];
in
pkgs.stdenv.mkDerivation {
  pname = "llama-cpp-openset";
  version = "0.3.8-e3de715";

  src = llamaSrc;

  nativeBuildInputs = [
    pkgs.cmake
    pkgs.ninja
    pkgs.git
    pkgs.patchelf
  ];

  buildInputs = runtimeLibs;

  # The patch series is a git script: it resets files with git checkout and
  # applies the patches with git apply, so the tree must be a committed repo.
  postPatch = ''
    git init -q
    git config user.name Nix
    git config user.email nix@localhost
    git add -A
    git commit -qm upstream
    sh ${opensetRepo}/patches/apply.sh .
  '';

  # Same flags as openset-llm's portable/Docker build: runtime CPU dispatch
  # instead of -march=native so the binary is safe to build on any machine.
  cmakeFlags = [
    "-G Ninja"
    "-DCMAKE_BUILD_TYPE=Release"
    "-DLLAMA_CURL=OFF"
    "-DLLAMA_BUILD_TESTS=OFF"
    "-DLLAMA_BUILD_EXAMPLES=OFF"
    "-DGGML_NATIVE=OFF"
    "-DBUILD_SHARED_LIBS=ON"
    "-DGGML_BACKEND_DL=ON"
    "-DGGML_CPU_ALL_VARIANTS=ON"
    "-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON"
    "-DCMAKE_INSTALL_RPATH=\$ORIGIN"
  ];

  # CMake's RPATH points at the build dir; set a clean $ORIGIN + Nix libs
  # RPATH ourselves and skip fixup (as the other engine derivations do).
  dontFixup = true;

  installPhase = ''
    mkdir -p $out/bin $out/share/openset-llm
    cp -a bin/llama-server $out/bin/
    cp -a bin/*.so* $out/bin/
    cp ${opensetRepo}/data/x1-draft-ids.txt $out/share/openset-llm/

    RPATH="\$ORIGIN:${pkgs.lib.makeLibraryPath runtimeLibs}"
    for f in $out/bin/llama-server $out/bin/*.so*; do
      if [ -f "$f" ] && [ ! -L "$f" ] && file "$f" | grep -q ELF; then
        patchelf --set-rpath "$RPATH" "$f"
      fi
    done
  '';
}
