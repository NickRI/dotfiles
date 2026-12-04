# Единое описание папок Syncthing для ноутбука и NAS.
#
# Использование:
#   import ../../../shared/syncthing/directories.nix { role = "laptop"; home = config.home.homeDirectory; }
#   import ../../../shared/syncthing/directories.nix { role = "nas"; }
#
# Folder id (`name`) одинаковый на обеих сторонах — этого требует Syncthing.
# Всё, что отличается между устройствами (путь, имена peer-устройств,
# versioning), задаётся per-role полями.
{
  role,
  home ? null,
}:
let
  # Игноры намеренно общие для обеих сторон: паттерны применяются на каждом
  # устройстве отдельно, и расхождение может привести к удалению файлов на
  # стороне, где паттерна нет.
  junk = [
    "(?d)*.part"
    "(?d)*.crdownload"
    "(?d)*.tmp"
    ".DS_Store"
    "Thumbs.db"
    "desktop.ini"
    "~$*"
    "*.swp"
    "*.swo"
    "*~"
  ];

  code = [
    # JS/TS
    "node_modules"
    "bower_components"
    ".bower-cache"
    ".next"
    ".nuxt"
    ".svelte-kit"
    ".angular"
    ".turbo"
    ".parcel-cache"
    ".vite"
    "dist"
    "coverage"
    ".nyc_output"
    "*.tsbuildinfo"
    # Python
    "__pycache__"
    "*.py[cod]"
    ".venv"
    "venv"
    ".mypy_cache"
    ".pytest_cache"
    ".ruff_cache"
    ".tox"
    ".nox"
    "*.egg-info"
    ".eggs"
    # Rust
    "target"
    # Go build-выходы: точечно, чтобы не задеть src/bin
    "/NickRI/*/bin"
    "/wert-io/*/bin"
    "/NickRI/*/tmp"
    # Nix
    ".direnv"
    "result"
    "result-*"
    # Java/Kotlin
    ".gradle"
  ];

  diskImages = [
    "(?i)*.iso"
    "(?i)*.img"
    "(?i)*.qcow2"
    "(?i)*.vmdk"
    "(?i)*.vdi"
    "(?i)*.dmg"
  ];

  downloads = diskImages ++ [
    "(?i)*.pkg"
    "(?i)*.msi"
    # Старый ручной игнор из ~/Загрузки/.stignore — сохраняем.
    "Telegram-Desktop"
  ];

  big = diskImages ++ [
    # Сейчас это symlink на /var/lib/llama-swap/models. Паттерн оставляем:
    # Syncthing синкает symlink как ссылку, а не её содержимое, и нам не нужен
    # висячий абсолютный линк на NAS.
    "/NickRI/voice/models"
    "/NickRI/strat/data"
  ];

  versioning = days: {
    type = "simple";
    params = { keep = "10"; } // (if days == null then { } else { cleanoutDays = days; });
  };

  folders = [
    {
      name = "nikolai-downloads";
      path = {
        laptop = "${home}/Загрузки";
        nas = "/storage/syncthing/nikolai/downloads";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      ignorePatterns = junk ++ downloads;
    }
    {
      name = "nikolai-music";
      path = {
        laptop = "${home}/Музыка";
        nas = "/storage/syncthing/nikolai/music";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      ignorePatterns = junk;
    }
    {
      name = "nikolai-images";
      path = {
        laptop = "${home}/Изображения";
        nas = "/storage/syncthing/nikolai/images";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      ignorePatterns = junk;
    }
    {
      name = "nikolai-videos";
      path = {
        laptop = "${home}/Видео";
        nas = "/storage/syncthing/nikolai/videos";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      ignorePatterns = junk;
    }
    {
      name = "nikolai-documents";
      path = {
        laptop = "${home}/Документы";
        nas = "/storage/syncthing/nikolai/documents";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning null;
        nas = versioning null;
      };
      ignorePatterns = junk ++ big;
    }
    {
      name = "nikolai-desktop";
      path = {
        laptop = "${home}/Рабочий стол";
        nas = "/storage/syncthing/nikolai/desktop";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      ignorePatterns = junk;
    }
    {
      name = "nikolai-dropbox";
      path = {
        laptop = "${home}/Dropbox";
        nas = "/storage/syncthing/nikolai/dropbox";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      pullerMaxPendingKiB = 65536;
      ignorePatterns = junk ++ code;
    }
    {
      name = "nikolai-go-code";
      path = {
        laptop = "${home}/go/src";
        nas = "/storage/syncthing/nikolai/code/go";
      };
      devices = {
        laptop = [ "nas" ];
        nas = [ "work-laptop" ];
      };
      versioning = {
        laptop = versioning "30";
        nas = versioning "180";
      };
      pullerMaxPendingKiB = 65536;
      ignorePatterns = junk ++ code ++ big;
    }
  ];

  toFolder =
    folder:
    {
      name = folder.name;
      value =
        {
          path = folder.path.${role};
          devices = folder.devices.${role};
          versioning = folder.versioning.${role};
        }
        // (if folder ? pullerMaxPendingKiB then { inherit (folder) pullerMaxPendingKiB; } else { })
        // (if folder ? ignorePatterns then { inherit (folder) ignorePatterns; } else { });
    };
in
builtins.listToAttrs (map toFolder folders)
