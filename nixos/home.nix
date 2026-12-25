{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  pkgs-master,
  # neovimrc,
  my-dotfiles,
  username,
  homeDirectory,
  dotfiles,
  ...
}:
# let
#   tpm = pkgs.fetchFromGitHub {
#     owner = "tmux-plugins";
#     repo = "tpm";
#     rev = "master";
#     sha256 = "01ribl326n6n0qcq68a8pllbrz6mgw55kxhf9mjdc5vw01zjcvw5";
#   };
#
# in let
#   my_dotfiles = builtins.fetchGit {
#     url = "https://github.com/sclash/dotfiles";
#     rev = "f095bce2e15e8652eb2b0be28d1417f59ebe19c2";
#     # sha256 = "01ribl326n6n0qcq68a8pllbrz6mgw55kxhf9mjdc5vw01zjcvw5";
#   };
# in
let
  link = config.lib.file.mkOutOfStoreSymlink;
  openResearch = import ./programs/open-research.nix { inherit pkgs; };
in
{

  imports = [
    # ./programs/swaync.nix
    # ./programs/sops.nix
    ./programs/zsh.nix
    ./programs/gh.nix
    ./programs/uv/uv.nix
    ./programs/lean.nix
    ./programs/starship.nix
    ./programs/atuin.nix
    ./programs/quickshell.nix
    ./programs/luciole.nix
    ./programs/nvim-lsp.nix
    # ./programs/devenv.nix
    ./programs/nushell.nix
    ./programs/ripwire.nix

    ./programs/obs.nix

    # Coding agents
    ./programs/browse.nix
    ./programs/opencode/opencode.nix
    ./programs/fx-sh.nix
    ./programs/deepseek-harness.nix
    ./programs/claude-code/claude-code.nix
    ./programs/mcpservers.nix

    # Terminal multiplexers
    ./programs/rex.nix
    ./programs/herdr.nix
    ./programs/tmux/tmux.nix

    # pdf and markdown
    ./programs/sioyek.nix
    ./programs/pandoc.nix
    ./programs/zathura.nix
    ./programs/mdr.nix

  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # home.sessionVariables = {
  #   PATH = "${my-dotfiles}/bin:${config.home.sessionVariables.PATH or ""}";
  # };
  home.sessionVariables = {
    GITHUB_PERSONAL_ACCESS_TOKEN = "$(cat /run/secrets/github_pat 2>/dev/null)";
    GH_TOKEN = "$(cat /run/secrets/github_pat 2>/dev/null)";
    OPENROUTER_API = "$(cat /run/secrets/openrouter 2>/dev/null)";
  };
  home.sessionPath = [
    "$HOME/.local/bin"
  ];
  home.enableNixpkgsReleaseCheck = false;

  # PyPI wheels ship RPATH-less .so files, and nixpkgs links with DT_RUNPATH,
  # which glibc does not apply to dlopen'd objects. LD_LIBRARY_PATH is therefore
  # required -- but it outranks DT_RUNPATH, so a stale libstdc++ here shadows the
  # one that pkgs-master binaries are linked against (ripwire needs GLIBCXX_3.4.36).
  # Prepending the master gcc lib makes the shadow newest-wins, so it can never be
  # older than the newest binary on PATH. The nix-ld dir stays second as the broad
  # fallback for libz, libzstd, libuuid, libgomp, etc.
  # home.sessionVariables.LD_LIBRARY_PATH = lib.concatStringsSep ":" [
  #   "${pkgs-master.stdenv.cc.cc.lib}/lib"
  #   "/run/current-system/sw/share/nix-ld/lib"
  # ];

  # --- GTK / libadwaita theming ---
  # Hyprland's `gsettings` calls (hypr/hyprland.lua) fail with "No schemas
  # installed" because the compositor's spawn environment lacks the GSettings
  # schema path. That left color-scheme=default and gtk-theme=Adwaita, so
  # libadwaita apps (Nautilus) rendered light. Writing the same values through
  # dconf at activation time does not depend on that environment.
  dconf.enable = true;
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark"; # GTK4 / libadwaita apps
    gtk-theme = "adw-gtk3-dark"; # GTK3 apps
    cursor-blink = false; # was the third failing gsettings call
  };

  # --- Packages ---
  # Install user-specific packages
  home.packages =
    lib.optional (lib.meta.availableOn pkgs.stdenv.hostPlatform openResearch) openResearch
    ++ (with pkgs; [
      man-pages
      man-pages-posix
      eza
      ncdu
      tor-browser
      icu
      nodejs
      typescript
      glow
      vlc
      hygg
      flameshot
      flamegraph
      ffmpeg

      # Image and video rendering inside ghostty
      timg
      chafa
      mpv

      cups
      cups-filters

      fastfetch
      lazydocker
      lazysql
      lazyssh
      lazycli

      ## for Claude-Code
      qt6.qtdeclarative
      rust-analyzer
      # mcp-nixos
      # pyright
      # zls
      # gopls
      # lua-language-server
      # typescript-language-server
      # vue-language-server
      # tailwindcss-language-server
      # python313Packages.markitdown
      playwright
      telegram-desktop
      slack

      sshfs
    ])
    ++ (with pkgs-unstable; [
      # markitdown-mcp
      # https://github.com/rtk-ai/rtk
      # rtk init -g
      # rtk init -g opencode
      # rtk
      agent-browser
      opencode-desktop
      kaggle
      # deepseek-harness
    ]);

  programs.git = {
    enable = true;
    settings = {
      user.name = "sclash";
      user.email = "andrea.sergi1@gmail.com";
      github.user = "sclash";
      init.defaultBranch = "main";
      color.ui = true;
      # `less` is not installed; without this, paged commands (git log/diff/show)
      # fail with "unable to execute pager 'less'". bat keeps syntax colours.
      core.pager = "bat --plain";
    };
  };

  programs.man = {
    enable = true;
  };

  home.file = {
    # ".zshrc".source = ~/dotfiles/zshrc/.zshrc;
    # ".config/zellij".source = ~/dotfiles/zellij;
    # ".config/nvim".source = ~/dotfiles/nvim;
    # ".config/nix".source = ~/dotfiles/nix;
    # ".config/nix-darwin".source = ~/dotfiles/nix-darwin;
    # ".config/tmux".source = ~/dotfiles/tmux;
    # ".config/tmux".source = builtins.path { path = "${my-dotfiles}/tmux"; };
    # ".config/tmux".source = "${my_dotfiles}/tmux";
    # ".config/tmux".source = "${my-dotfiles}/tmux";

    ".config/nvim" = {
      # source = "${my-dotfiles}/starship";
      # executable = false;
      # force = true;
      # recursive = true;
      source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/neovimrc";
      force = true;
    };
    # ".config/nvim" = {
    #   source = config.lib.file.mkOutOfStoreSymlink "${neovimrc}";
    #   # source = "${neovimrc}";
    #   # executable = false;
    #   # recursive = true;
    #   force = true;
    # };

    # Example: symlink a script from the repo to ~/.local/bin
    # home.file.".local/bin/myscript" = {
    #   source = "${my-scripts}/myscript.sh";
    #   executable = true;
    # };
    # ".config/tmux/plugins" = "${tpm}";
    # ".config/tmux".source ="${config.home.homeDirectory}/dotfiles/tmux/tmux.conf";
    #    ".config/tmux/plugins".source = pkgs.fetchFromGitHub {
    #      owner = "tmux-plugins";
    #      repo = "tpm";
    #      rev = "master";
    # sha256 = "01ribl326n6n0qcq68a8pllbrz6mgw55kxhf9mjdc5vw01zjcvw5";
    #    };

    #    "${config.home.homeDirectory}/.config/tmux/plugins".source = pkgs.fetchFromGitHub {
    #      owner = "tmux-plugins";
    #      repo = "tpm";
    #      rev = "master";
    # sha256 = "01ribl326n6n0qcq68a8pllbrz6mgw55kxhf9mjdc5vw01zjcvw5";
    #    };
    #    ".config/tmux/plugins".source = builtins.fetchFromGitHub {
    #      owner = "tmux-plugins";
    #      repo = "tpm";
    #      rev = "master";
    # sha256 = "01ribl326n6n0qcq68a8pllbrz6mgw55kxhf9mjdc5vw01zjcvw5";
    #    };

    # ".config/ghostty".source = ~/dotfiles/ghostty;
    ".config/starship" = {
      # source = "${my-dotfiles}/starship";
      # executable = false;
      # force = true;
      # recursive = true;
      source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/starship";
      force = true;
    };
    # ".config/atuin" = {
    #   # source = "${my-dotfiles}/starship";
    #   source = link "${dotfiles}/atuin";
    #   executable = false;
    #   force = true;
    #   recursive = true;
    #   # force = true;
    # };
    ".config/ghostty" = {
      # source = "${my-dotfiles}/ghostty";
      # executable = false;
      # force = true;
      # recursive = true;
      source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/ghostty";
      force = true;
    };
    ".config/hypr" = {
      # source = "${my-dotfiles}/hypr";
      # executable = false;
      # force = true;
      # recursive = true;
      source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/hypr";
      force = true;
    };
    # ".config/waybar" = {
    #   # source = "${my-dotfiles}/waybar";
    #   # executable = false;
    #   # force = true;
    #   # recursive = true;
    #   force = true;
    # };
    # ".config/swaync" = {
    #   # source = "${my-dotfiles}/swaync";
    #   executable = false;
    #   force = true;
    #   recursive = true;
    #   # force = true;
    # };
    # ".config/ghostty".source = "${my-dotfiles}/tmux";
    # ".config/hypr".source = "${my-dotfiles}/hypr";

  };

  home.activation.removeStaleConfigDirs = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
    # for dir in hypr ghostty waybar starship nvim; do
    for dir in hypr ghostty quickshell starship nvim; do
      target="$HOME/.config/$dir"
      if [ -d "$target" ] && [ ! -L "$target" ]; then
        rm -rf "$target"
      fi
    done
  '';

  home.stateVersion = "25.05"; # Did you read the comment?
}
