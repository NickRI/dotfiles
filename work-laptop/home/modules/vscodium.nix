{
  config,
  pkgs,
  ...
}:
let
  upkgs = pkgs.unstable;

  vscodeExtensions = upkgs.vscode-extensions;

  # Not packaged in nixpkgs yet.
  dbcode = upkgs.vscode-utils.buildVscodeMarketplaceExtension {
    mktplcRef = {
      publisher = "DBCode";
      name = "dbcode";
      version = "1.41.1";
      hash = "sha256-roiWr+kpPIn6Tz8ngayyRkkRkLRZcBCsug3O9z2IH8w=";
    };
    nativeBuildInputs = [
      upkgs.autoPatchelfHook
      upkgs.python3
    ];
    buildInputs = [ (upkgs.lib.getLib upkgs.stdenv.cc.cc) ];

    # DBCode downloads database drivers and writes query-record temp files into
    # its own extension directory by default, which is read-only in the Nix
    # store. Redirect both to VS Code's writable global storage.
    postInstall = ''
      ext="$out/share/vscode/extensions/DBCode.dbcode/out"
      substituteInPlace "$ext/extension/extension.js" \
        --replace-fail "function aD(a){const a0iQv={a:0x46ac,b:0x17a03},b0m=a0a36;return a['store']==='global'?y['context'][b0m(0x16cba)+b0m(0x22416)]:y[b0m(a0iQv.a)+b0m(0x165f1)]([b0m(a0iQv.b)]);}" \
        "function aD(a){return y['context']['globalStorageUri'];}" \
        --replace-fail "static async['cleanTemp'](){const atq=ati;let b=a[atq(0x46ac)+atq(0x165f1)]([atq(0x17a03),'temp']);try{await Vo['workspace']['fs'][atq(a0i7Y.a)](b,{'recursive':!0x0,'useTrash':!0x1}),await Vo[atq(0x14413)]['fs'][atq(0x19fd5)+'ctory'](b);}catch(c){a[atq(0x20016)][atq(a0i7Y.b)]('Failed\x20to\x20'+atq(0xaab2)+atq(a0i7Y.c)+'or:\x20'+c);}a[atq(0x45ca)+atq(0xb2d0)]=a[atq(a0i7Y.d)+atq(0x165f1)](['out',atq(a0i7Y.e),atq(0x45ca)]),await Vo[atq(a0i7Y.f)]['fs'][atq(0x19fd5)+atq(a0i7Y.g)](a[atq(a0i7Y.h)+atq(a0i7Y.j)]);}" \
        "static async['cleanTemp'](){let b=Vo['Uri']['joinPath'](a['context']['globalStorageUri'],'temp');try{await Vo['workspace']['fs']['delete'](b,{'recursive':!0x0,'useTrash':!0x1});}catch(c){}await Vo['workspace']['fs']['createDirectory'](b);a['recordsetsPath']=Vo['Uri']['joinPath'](a['context']['globalStorageUri'],'temp','recordsets'),await Vo['workspace']['fs']['createDirectory'](a['recordsetsPath']);}"

      # The webview fetches recordset files relative to its extension-path base
      # URL ("temp/recordsets/<id>"). Since recordsets now live outside the
      # extension directory, expose their global-storage URL via a meta tag and
      # allow webviews to load resources from global storage.
      python3 - "$ext/extension/extension.js" "$ext/webview/chunk-6JIWASY3.js" <<'PY'
      import sys
      from pathlib import Path

      ext_path = Path(sys.argv[1])
      s = ext_path.read_text()

      base_anchor = "q=y[eRO(a0nqs.a)+eRO(a0nqs.b)]([eRO(0x17a03)],b),v="
      assert s.count(base_anchor) == 1
      s = s.replace(
          base_anchor,
          "q=y[eRO(a0nqs.a)+eRO(a0nqs.b)]([eRO(0x17a03)],b),"
          "qrs=b['asWebviewUri'](Im['Uri']['joinPath']("
          "y['context']['globalStorageUri'],'temp','recordsets'))+'/',v=",
          1,
      )

      meta_anchor = "+q+eRO(0x182e1)+jZi("
      assert s.count(meta_anchor) == 1
      s = s.replace(
          meta_anchor,
          "+q+eRO(0x182e1)+'<meta name=\"dbc-recordsets\" content=\"'+qrs+'\"/>'+jZi(",
          1,
      )

      delete_anchor = (
          "let b=y[f6V(0x46ac)+f6V(0x165f1)]"
          "([f6V(a0nHD.a),f6V(0x18a1),f6V(0x45ca),a]);"
      )
      assert s.count(delete_anchor) == 1
      s = s.replace(
          delete_anchor,
          "let b=En['Uri']['joinPath'](y['context']['globalStorageUri'],"
          "'temp','recordsets',a);",
          1,
      )

      roots_key = "'localResourceRoots':["
      idx = 0
      count = 0
      out = []
      while True:
          i = s.find(roots_key, idx)
          if i < 0:
              out.append(s[idx:])
              break
          out.append(s[idx:i + len(roots_key)])
          pos = i + len(roots_key)
          depth = 1
          j = pos
          quote = None
          while j < len(s) and depth > 0:
              ch = s[j]
              if quote:
                  if ch == "\\":
                      j += 2
                      continue
                  if ch == quote:
                      quote = None
              elif ch in ("'", '"', "`"):
                  quote = ch
              elif ch == "[":
                  depth += 1
              elif ch == "]":
                  depth -= 1
                  if depth == 0:
                      break
              j += 1
          assert depth == 0
          out.append(s[pos:j] + ",y['context']['globalStorageUri']")
          idx = j
          count += 1
      assert count == 10
      s = "".join(out)

      # Some webview panels omit localResourceRoots, which defaults to only the
      # extension directory. Add global storage to the main DBCode panel and
      # the table-data panel so their recordset fetches are allowed too.
      main_panel_anchor = (
          "{'retainContextWhenHidden':!0x0,'enableScripts':!0x0}),rP==="
      )
      assert s.count(main_panel_anchor) == 1
      s = s.replace(
          main_panel_anchor,
          "{'retainContextWhenHidden':!0x0,'enableScripts':!0x0,"
          "'localResourceRoots':[y['context']['extensionUri'],"
          "y['context']['globalStorageUri']]}),rP===",
          1,
      )

      tab_panel_anchor = (
          "d[fj6(0x1b44d)][fj6(0xdfee)]="
          "{...d[fj6(a0nVu.a)][fj6(0xdfee)],'enableScripts':!0x0},d):"
      )
      assert s.count(tab_panel_anchor) == 1
      s = s.replace(
          tab_panel_anchor,
          "d[fj6(0x1b44d)][fj6(0xdfee)]="
          "{...d[fj6(a0nVu.a)][fj6(0xdfee)],'enableScripts':!0x0,"
          "'localResourceRoots':[y['context']['extensionUri'],"
          "y['context']['globalStorageUri']]},d):",
          1,
      )

      tab_new_panel_anchor = (
          "{'retainContextWhenHidden':!0x0,'enableScripts':!0x0});"
          "}static async[fj4(0x17be4)"
      )
      assert s.count(tab_new_panel_anchor) == 1
      s = s.replace(
          tab_new_panel_anchor,
          "{'retainContextWhenHidden':!0x0,'enableScripts':!0x0,"
          "'localResourceRoots':[y['context']['extensionUri'],"
          "y['context']['globalStorageUri']]});"
          "}static async[fj4(0x17be4)",
          1,
      )

      ext_path.write_text(s)

      webview_path = Path(sys.argv[2])
      w = webview_path.read_text()
      fetch_anchor = "fetch(cH(a0fm.a)+cH(a0fm.b)+a,"
      assert w.count(fetch_anchor) == 1
      w = w.replace(
          fetch_anchor,
          "fetch(((document.querySelector('meta[name=\"dbc-recordsets\"]')||{}).content"
          "||(cH(a0fm.a)+cH(a0fm.b)))+a,",
          1,
      )
      webview_path.write_text(w)
      PY
    '';
  };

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
          vscodeExtensions.cweijan.dbclient-jdbc
          dbcode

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
