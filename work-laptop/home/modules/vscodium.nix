{
  config,
  pkgs,
  ...
}:
let
  upkgs = pkgs.unstable;

  vscodeExtensions = upkgs.vscode-extensions;

  # VSCodium writes to these files at runtime, so they are out-of-store
  # symlinks to JSON files in this repository. Edits made in the UI land in
  # the repo and survive rebuilds; commit them to keep them.
  userDir = "${config.home.homeDirectory}/.dotfiles/shared/files/vscodium";

  userConfigDir = "${config.xdg.configHome}/VSCodium/User";

  writableConfig = name: {
    source = config.lib.file.mkOutOfStoreSymlink "${userDir}/${name}";
    force = true;
  };
in
{
  config = {
    programs.vscodium = {
      enable = true;
      package = upkgs.vscodium;

      # Keep the extension directory fully managed by Home Manager.
      mutableExtensionsDir = false;

      profiles.default = {
        extensions = [
          # Rust
          vscodeExtensions.rust-lang.rust-analyzer
          vscodeExtensions.vadimcn.vscode-lldb
          vscodeExtensions.tamasfe.even-better-toml
          vscodeExtensions.fill-labs.dependi

          # Go
          vscodeExtensions.golang.go

          # Databases
          vscodeExtensions.cweijan.vscode-database-client2
          vscodeExtensions.cweijan.dbclient-jdbc

          # Nix
          vscodeExtensions.jnoortheen.nix-ide
          vscodeExtensions.mkhl.direnv
          vscodeExtensions.arrterian.nix-env-selector

          # Colored brackets
          vscodeExtensions."2gua".rainbow-brackets

          # General tooling
          vscodeExtensions.formulahendry.code-runner
          vscodeExtensions.editorconfig.editorconfig
          vscodeExtensions.usernamehw.errorlens
          vscodeExtensions.pkief.material-icon-theme
          vscodeExtensions.ms-azuretools.vscode-docker
          vscodeExtensions.redhat.vscode-yaml
          vscodeExtensions.timonwong.shellcheck
        ];

        # Insert with "rust-debug" / "go-debug" in .vscode/launch.json.
        languageSnippets.jsonc = {
          "Rust debug (CodeLLDB)" = {
            prefix = "rust-debug";
            body = ''
              {
                "type": "lldb",
                "request": "launch",
                "name": "Debug Rust",
                "cargo": {
                  "args": [
                    "build",
                    "--bin=''${input:rustBinary}"
                  ]
                },
                "program": "''${cargo:program}",
                "args": [],
                "cwd": "''${workspaceFolder}"
              }
            '';
            description = "CodeLLDB launch configuration for a Cargo binary";
          };
          "Go debug (Delve)" = {
            prefix = "go-debug";
            body = ''
              {
                "type": "go",
                "request": "launch",
                "name": "Debug Go",
                "mode": "auto",
                "program": "''${workspaceFolder}",
                "args": []
              }
            '';
            description = "Delve launch configuration for a Go package";
          };
        };
      };
    };

    home.file = {
      "${userConfigDir}/settings.json" = writableConfig "settings.json";
      "${userConfigDir}/tasks.json" = writableConfig "tasks.json";
      "${userConfigDir}/keybindings.json" = writableConfig "keybindings.json";
    };
  };
}
