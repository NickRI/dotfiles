{
  config,
  pkgs,
  lib,
  ...
}:

{
  home.packages =
    with pkgs;
    [
      gnome-tweaks
      dconf-editor
      gnome-extension-manager
      gnome-sound-recorder
    ]
    ++ (with pkgs.gnomeExtensions; [
      appindicator
      blur-my-shell
      caffeine
      vitals
      user-themes
      auto-move-windows
      hide-minimized
    ]);

  dconf.settings = with lib.hm.gvariant; {
    "org/gnome/shell" = {
      disable-user-extensions = false;

      # `gnome-extensions list` for a list
      enabled-extensions = [
        "appindicatorsupport@rgcjonas.gmail.com"
        "blur-my-shell@aunetx"
        "caffeine@patapon.info"
        "Vitals@CoreCoding.com"
        "user-theme@gnome-shell-extensions.gcampax.github.com"
        "gsconnect@andyholmes.github.io"
        "auto-move-windows@gnome-shell-extensions.gcampax.github.com"
        "hide-minimized@danigm.net"
      ];

      favorite-apps = [
        "chromium-browser.desktop"
        "org.telegram.desktop.desktop"
        "slack.desktop"
        "thunderbird.desktop"
        "codium.desktop"
        "goland.desktop"
        "datagrip.desktop"
        "com.getpostman.Postman.desktop"
        "org.gnome.Calendar.desktop"
        "dev.vencord.Vesktop.desktop"
        "org.gnome.Nautilus.desktop"
      ];
    };

    # Logitech Pebble Keys 2 K380s sends Super+Shift+S from its
    # Screen Capture key (Fn+F9), not Print. Include the Cyrillic
    # keysym so it also works in the Russian layout.
    "org/gnome/shell/keybindings" = {
      show-screenshot-ui = [
        "<Print>"
        "<Super><Shift>s"
        "<Super><Shift>Cyrillic_yeru"
      ];
    };

    "org/gnome/desktop/peripherals/mouse" = {
      natural-scroll = true;
    };

    "org/gnome/desktop/peripherals/touchpad" = {
      natural-scroll = true;
      two-finger-scrolling-enabled = true;
    };

    "org/gnome/mutter" = {
      edge-tiling = true;
      overlay-key = "Super";
      experimental-features = [ "scale-monitor-framebuffer" ];
    };

    "org/gnome/desktop/input-sources" = {
      per-window = true;
      sources = [
        (mkTuple [
          "xkb"
          "us"
        ])
        (mkTuple [
          "xkb"
          "ru"
        ])
      ];
    };

    "org/gnome/system/location" = {
      enabled = true;
    };

    "org/gnome/shell/weather" = {
      automatic-location = true;
    };

    "org/gnome/desktop/datetime" = {
      automatic-timezone = false;
    };

    "org/gnome/settings-daemon/plugins/color" = {
      night-light-enabled = true;
      night-light-schedule-automatic = true;
      night-light-temperature = mkUint32 3260;
    };

    "org/gnome/settings-daemon/plugins/power" = {
      idle-brightness = mkInt32 30;
      sleep-inactive-battery-timeout = mkInt32 900;
      sleep-inactive-ac-timeout = mkInt32 2700;
      power-button-action = "suspend";
      sleep-inactive-ac-type = "suspend";
      sleep-inactive-battery-type = "suspend";
      ambient-enabled = false;
    };

    "org/gnome/desktop/session" = {
      idle-delay = mkUint32 900; # The number of seconds of inactivity before the session is considered idle.
    };

    "org/gnome/desktop/screensaver" = {
      lock-enabled = true; # Set this to TRUE to lock the screen when the screensaver goes active.
      lock-delay = mkUint32 1800; # The number of seconds after screensaver activation before locking the screen.
    };

    "org/gnome/settings-daemon/plugins/media-keys" = {
      play = [ "<AudioPlay>" ];
      next = [ "<AudioNext>" ];
      previous = [ "<AudioPrev>" ];

      custom-keybindings = [
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom2/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom3/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom4/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom5/"
      ];
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
      name = "terminal";
      command = "gnome-terminal";
      binding = "<Shift><Control>x";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1" = {
      name = "monitor";
      command = "missioncenter";
      binding = "<Shift><Control>m";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom2" = {
      name = "1password";
      command = "1password";
      binding = "<Shift><Control>p";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom3" = {
      name = "1password search";
      command = "1password --quick-access";
      binding = "<Shift><Control>slash";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom4" = {
      name = "calculator";
      command = "gnome-calculator";
      binding = "<Shift><Control>period";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom5" = {
      name = "todoist";
      command = "todoist-electron";
      binding = "<Shift><Control>q";
    };

    "org/gnome/gnome-system-monitor" = {
      graph-update-interval = mkInt32 1000;
      update-interval = mkInt32 1500;
    };

    "org/gnome/shell/extensions/caffeine" = {
      enable-fullscreen = true;
      nightlight-control = "for-apps";
      screen-blank = "always";
    };

    "org/gnome/shell/extensions/auto-move-windows" = {
      application-list = [
        "tradingview.desktop:2"
        "ledger-live-desktop.desktop:2"
        "steam.desktop:3"
      ];
    };

    "org/gnome/shell/extensions/vitals" = {
      alphabetize = true;
      fixed-widths = true;
      update-time = mkInt32 5;
      battery-slot = mkInt32 1;
      position-in-panel = mkInt32 0;
      network-speed-format = mkInt32 1;
      show-battery = true;
      # GPU data comes from sysfs DRM (/sys/class/drm/card1/device/*), no nvidia-smi needed
      show-gpu = true;
      include-static-gpu-info = true;
      hot-sensors = [
        "_processor_usage_"
        "_memory_usage_"
        "__temperature_avg__"
        "__network-rx_max__"
        "__fan_avg__"
        "_gpu#1_memory_used_"
        "_gpu#1_usage_"
      ];
    };

    "org/gnome/desktop/privacy" = {
      remember-recent-files = true;
      recent-files-max-age = mkInt32 30;

      old-files-age = mkUint32 30;
      remove-old-temp-files = true;
      remove-old-trash-files = true;
    };

    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      font-antialiasing = "rgba";
      font-hinting = "slight";
      font-name = "${config.gtk.font.name} ${toString config.gtk.font.size}";
      monospace-font-name = "Adwaita Mono 12";
      document-font-name = config.gtk.font.name + " " + toString (config.gtk.font.size);
    };

    "org/gnome/desktop/wm/preferences" = {
      button-layout = "appmenu:minimize,close";
      action-middle-click-titlebar = "lower";
    };

    # Little help:
    # Alt + F2 → lg → Enter [Windows]
    # or
    # find /etc/profiles/per-user/$USER/share/applications -iname "*APP*"
    "org/gnome/desktop/app-folders" = {
      "folder-children" = [
        "Internet"
        "Security"
        "System"
        "AudioVideo"
        "Editors"
        "Configs"
        "Readers"
        "Utilities"
        "Office"
        "Misc"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Internet" = {
      "name" = "Интернет";
      "apps" = [
        "io.github.tobagin.karere.desktop"
        "Zoom.desktop"
        "AnyDesk.desktop"
        "com.dropbox.Client.desktop"
        "todoist.desktop"
        "org.gnome.Connections.desktop"
        "com.gitlab.bitseater.meteo.desktop"
        "syncthingtray.desktop"
        "com.ktechpit.colorwall.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Security" = {
      "name" = "Безопасность";
      "apps" = [
        "org.gnome.seahorse.Application.desktop"
        "com.surfshark.Surfshark.desktop"
        "bitwarden.desktop"
        "com.yubico.yubioath.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/System" = {
      "name" = "Система";
      "apps" = [
        "org.gnome.Terminal.desktop"
        "org.gnome.Console.desktop"
        "io.missioncenter.MissionCenter.desktop"
        "org.gnome.SystemMonitor.desktop"
        "htop.desktop"
        "btop.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/AudioVideo" = {
      "name" = "Аудио и видео";
      "apps" = [
        "org.gnome.SoundRecorder.desktop"
        "me.kavishdevar.librepods.desktop"
        "tenacity.desktop"
        "org.gnome.Music.desktop"
        "vlc.desktop"
        "org.gnome.Snapshot.desktop"
        "org.gnome.Decibels.desktop"
        "org.gnome.Showtime.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Editors" = {
      "name" = "Редакторы";
      "apps" = [
        "org.gnome.TextEditor.desktop"
        "md.obsidian.Obsidian.desktop"
        "com.boxy_svg.BoxySVG.desktop"
        "com.github.PintaProject.Pinta.desktop"
        "org.inkscape.Inkscape.desktop"
        "gimp.desktop"
        "com.github.xournalpp.xournalpp.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Configs" = {
      "name" = "Настройки";
      "apps" = [
        "org.gnome.Extensions.desktop"
        "com.mattjakeman.ExtensionManager.desktop"
        "ca.desrt.dconf-editor.desktop"
        "org.gnome.Settings.desktop"
        "org.gnome.tweaks.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Utilities" = {
      "name" = "Утилиты";
      "apps" = [
        "org.gnome.baobab.desktop"
        "org.gnome.DiskUtility.desktop"
        "org.gnome.Logs.desktop"
        "org.gnome.Characters.desktop"
        "org.gnome.font-viewer.desktop"
        "io.gitlab.adhami3310.Impression.desktop"
        "org.gnome.FileRoller.desktop"
        "com.raspberrypi.rpi-imager.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Office" = {
      "name" = "Офис";
      "apps" = [
        "calc.desktop"
        "impress.desktop"
        "writer.desktop"
        "math.desktop"
        "draw.desktop"
        "base.desktop"
        "startcenter.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Misc" = {
      "name" = "Разное";
      "apps" = [
        "cups.desktop"
        "org.gnome.Yelp.desktop"
        "org.gnome.SimpleScan.desktop"
        "nixos-manual.desktop"
      ];
    };

    "org/gnome/desktop/app-folders/folders/Readers" = {
      "name" = "Чтение";
      "apps" = [
        "org.gnome.Evince.desktop"
        "org.gnome.Loupe.desktop"
        "org.gnome.Papers.desktop"
        "com.github.johnfactotum.Foliate.desktop"
        "me.sanchezrodriguez.passes.desktop"
      ];
    };

    # use //github.com/nix-commmunity/dconf2nix which built in final version
    "org/gnome/clocks" = {
      world-clocks = [
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Saint Petersburg"
                "ULLI"
                true
                [
                  (mkTuple [
                    (mkDouble "1.0466157805970304")
                    (mkDouble "0.5288347633542818")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "1.0453552514513627")
                    (mkDouble "0.5282093595234147")
                  ])
                ]
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Madrid"
                "LEVS"
                true
                [
                  (mkTuple [
                    (mkDouble "0.7045991230607519")
                    (mkDouble "-6.606071218798538e-2")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "0.7051130178057091")
                    (mkDouble "-6.42862882973603e-2")
                  ])
                ]
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Bishkek"
                ""
                true
                [
                  (mkTuple [
                    (mkDouble "0.74827598759191")
                    (mkDouble "1.3020204740030903")
                  ])
                ]
                (mkArray "(dd)" [ ])
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "New York"
                "KNYC"
                true
                [
                  (mkTuple [
                    (mkDouble "0.7118034407872564")
                    (mkDouble "-1.2909618758762367")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "0.7105980465926592")
                    (mkDouble "-1.2916478949920254")
                  ])
                ]
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Los Angeles"
                "KCQT"
                true
                [
                  (mkTuple [
                    (mkDouble "0.5937028397045019")
                    (mkDouble "-2.064433611082862")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "0.5943236009595587")
                    (mkDouble "-2.063741622941031")
                  ])
                ]
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Denpasar"
                "WADD"
                true
                [
                  (mkTuple [
                    (mkDouble "-0.15268437002419233")
                    (mkDouble "2.0100433396443096")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "-0.1509709802975095")
                    (mkDouble "2.0109101923238977")
                  ])
                ]
              ]))
            ]))
          ])
        ]
        [
          (mkDictionaryEntry [
            "location"
            (mkVariant (mkTuple [
              (mkUint32 2)
              (mkVariant (mkTuple [
                "Istanbul"
                "LTBA"
                true
                [
                  (mkTuple [
                    (mkDouble "0.7150032227181078")
                    (mkDouble "0.5029457186007968")
                  ])
                ]
                [
                  (mkTuple [
                    (mkDouble "0.7159098165447637")
                    (mkDouble "0.505529765824837")
                  ])
                ]
              ]))
            ]))
          ])
        ]
      ];
    };
  };

  gtk = {
    enable = true;

    font = {
      # 26.11's inter-nerdfont ships the patched font as "Inter Nerd Font"
      # (the old "Inter Variable" family is gone), so keep the family in sync.
      name = "Inter Nerd Font";
      size = 10;
      package = pkgs.inter-nerdfont;
    };

    iconTheme = {
      name = "Qogir-Dark";
      package = pkgs.qogir-icon-theme;
    };

    #      theme = {
    #        name = "palenight";
    #        package = pkgs.palenight-theme;
    #      };
    #
    cursorTheme = {
      name = "Qogir-Dark";
      package = pkgs.qogir-icon-theme;
    };
  };

  xdg = {
    mimeApps = lib.mkIf (config.xdg.mimeApps.enable) {
      defaultApplications = {
        "text/calendar" = "org.gnome.Calendar.desktop";
        "image/jpeg" = "org.gnome.Loupe.desktop";
        "image/gif" = "org.gnome.Loupe.desktop";
        "image/png" = "org.gnome.Loupe.desktop";
        "image/tiff" = "org.gnome.Loupe.desktop";
        "image/webp" = "org.gnome.Loupe.desktop";
        "application/pdf" = [ "org.gnome.Evince.desktop" ];
        "text/plain" = "org.gnome.TextEditor.desktop";
      };
    };

    portal = lib.mkIf (config.xdg.portal.enable) {
      config = {
        preferred = {
          default = [ "gnome" ];
        };
      };
      extraPortals = with pkgs.unstable; [
        xdg-desktop-portal-gnome
      ];
    };
  };

  programs = {
    gnome-terminal = {
      enable = true;
      themeVariant = "dark";
      profile = {
        "38b76d40-f796-434f-89e5-2f57f6b28a70" = {
          default = true;
          font = "Meslo LGS NF 13.5";
          cursorShape = "block";
          visibleName = "personal";
          customCommand = "zsh";
          transparencyPercent = 30;
        };
      };
    };
  };
}
