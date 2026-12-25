{
  pkgs,
  lib,
  system,
  systemType,
  baze,
  yas,
  plenty,
  zen-browser,
}:
lib.mkMerge [
  {
    programs.man.generateCaches = false;
    home = {
      enableNixpkgsReleaseCheck = false;
      stateVersion = "26.11";
      username = "pcarrier";
      homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/pcarrier" else "/home/pcarrier";
      packages =
        with pkgs;
        [
          asciinema
          asciinema-agg
          bat
          btop
          baze.packages.${system}.default
          yas.packages.${system}.yas
          code-cursor
          dive
          fd
          fastfetch
          ffmpeg
          file
          flutter
          htop
          hyperfine
          gnuplot
          jo
          jq
          k9s
          ldns
          libarchive
          lnav
          lsof
          moreutils
          mosh
          ncdu
          nil
          nixd
          nixfmt
          nmap
          plenty.packages.${system}.plenty
          procs
          pssh
          rclone
          ripgrep
          ookla-speedtest
          slipshow
          tk
          tokei
          tree
          zoxide
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
          bubblewrap
          dconf
          fio
          nixos-shell
          perf
          sshfs
          sysstat
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
          chatgpt
          (pkgs.callPackage ./claude-desktop.nix { })
          mactrix
          mas
          omniwm
          orbstack
        ]
        ++ lib.optionals (system == "aarch64-darwin") [
          discord
          element-desktop
          slack
        ];
      sessionVariables.ZED_WINDOW_DECORATIONS = "server";
    };
    manual.manpages.enable = false;
    programs.mpv.enable = true;
  }
  (
    {
      wsl = {
        home = {
          sessionVariables = {
            EDITOR = "${pkgs.neovim}/bin/nvim";
            VISUAL = "${pkgs.neovim}/bin/nvim";
          };
        };
      };
      bare = {
        home = {
          packages = with pkgs; [
            blueman
            helium
            brightnessctl
            noto-fonts-color-emoji
            coppwr
            drm_info
            zen-browser.packages.${system}.beta
            obs-studio
            lxqt.pavucontrol-qt
          ];
          sessionVariables = {
            BROWSER = "helium";
            EDITOR = "${pkgs.neovim}/bin/nvim";
            VISUAL = "${pkgs.neovim}/bin/nvim";
          };
        };
      };
      mac = {
        home.sessionVariables = {
          EDITOR = "${pkgs.neovim}/bin/nvim";
          VISUAL = "${pkgs.neovim}/bin/nvim";
        };
      };
    }
    .${systemType} or { }
  )
  (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    home.packages = with pkgs; [
      betterdisplay
      iterm2
      noto-fonts-color-emoji
      steam-unwrapped
      spotify
      whatsapp-for-mac
      zoom-us
    ];
  })
  (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
    # PragmataPro has no CJK coverage, so Chromium-based browsers render
    # tofu without an explicit fallback in the default font families.
    home.packages = with pkgs; [
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
    ];
    fonts.fontconfig = {
      enable = true;
      antialiasing = true;
      subpixelRendering = "none";
      hinting = "full";
      defaultFonts = {
        monospace = [
          "PragmataPro Mono Liga"
          "Noto Sans Mono CJK JP"
        ];
        sansSerif = [
          "PragmataPro Liga"
          "Noto Sans CJK JP"
        ];
        serif = [ "Noto Serif CJK JP" ];
      };
    };
    gtk = rec {
      enable = true;
      colorScheme = "dark";
      font = {
        name = "PragmataPro Liga";
        size = 8;
      };
      theme = {
        name = "Colloid-Red-Dark";
        package = pkgs.colloid-gtk-theme.override {
          themeVariants = [ "red" ];
          colorVariants = [ "dark" ];
          tweaks = [ "black" ];
        };
      };
      gtk4.theme = theme;
      iconTheme = {
        name = "Colloid-Red-Dark";
        package = pkgs.colloid-icon-theme.override {
          colorVariants = [ "red" ];
        };
      };
    };
    qt = {
      enable = true;
      platformTheme.name = "gtk3";
    };
    services.ssh-agent.enable = true;
  })
]
