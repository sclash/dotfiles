{
  config,
  lib,
  pkgs,
  unstable-pkgs,
  # my-dotfiles,
  ...
}:

{

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    autocd = true;
    syntaxHighlighting.enable = true;
    # initExtra = ''
    #   [[ -f ~/.p10k.zsh ]] && source ~/.p10k.zsh
    # '';
    # plugins = [{
    #   name = "powerlevel10k";
    #   src = pkgs.zsh-powerlevel10k;
    #   file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
    # }];

    shellAliases = {
      ll = "ls -l";
      edit = "sudo -e";
      update = "bash $HOME/dotfiles/nixos/sync-secrets.sh; sudo env SUDO_USER=\"$USER\" DOTFILES_HOME=\"$HOME\" nixos-rebuild switch --flake $HOME/dotfiles/nixos#default --impure --show-trace 2>&1 | tee /tmp/nixos-rebuild.log";
      ftm = "${config.home.homeDirectory}/dotfiles/scripts/tmux-sessionizer.sh";
    };

    history.ignoreAllDups = true;
    history.path = "$HOME/.zsh_history";
    history.size = 10000;
    initContent = ''
		if [ -f /run/secrets/github_pat ]; then
      			export GITHUB_PERSONAL_ACCESS_TOKEN="$(cat /run/secrets/github_pat)"
      			export GH_TOKEN="$(cat /run/secrets/github_pat)"
    		fi
		if [ -f /run/secrets/github_pat_classic ]; then
      			export GITHUB_PERSONAL_ACCESS_TOKEN="$(cat /run/secrets/github_pat_classic)"
      			export GH_TOKEN="$(cat /run/secrets/github_pat_classic)"
    		fi
		if [ -f /run/secrets/hf_token ]; then
      			export HF_TOKEN="$(cat /run/secrets/hf_token)"
    		fi
		if [ -f /run/secrets/openrouter ]; then
      			export OPENROUTER_API="$(cat /run/secrets/openrouter)"
      			export OPENROUTER_API_KEY="$(cat /run/secrets/openrouter)"
    		fi
		if [ -f /run/secrets/opencode ]; then
      			export OPENCODE="$(cat /run/secrets/opencode)"
      			export OPENCODE_API_KEY="$(cat /run/secrets/opencode)"
    		fi
		if [ -f /run/secrets/cheaper_inference ]; then
      			export CHEAPER_INFERENCE="$(cat /run/secrets/cheaper_inference)"
      			export CHEAPER_INFERENCE_API_KEY="$(cat /run/secrets/cheaper_inference)"
    		fi
		if [ -f /run/secrets/openrouter_management_key ]; then
      			export OPENROUTER_MANAGEMENT_API="$(cat /run/secrets/openrouter_management_key)"
      			export OPENROUTER_MANAGEMENT_API_KEY="$(cat /run/secrets/openrouter_management_key)"
    		fi
		if [ -f /run/secrets/groq ]; then
      			export GROQ_API_KEY="$(cat /run/secrets/groq)"
    		fi
		if [ -f /run/secrets/kaggle_api_token ]; then
      			export KAGGLE_API_TOKEN="$(cat /run/secrets/kaggle_api_token)"
    		fi
            show_eza_tree() {
            	level_arg=''${1:-2}
            	eza --tree --level="$level_arg" --long --icons --git
            }

            alias lz='show_eza_tree'

                  # uncomment if you want to customize your LS_COLORS
                  # https://manpages.ubuntu.com/manpages/plucky/en/man5/dir_colors.5.html
                  #LS_COLORS='...'
                  #export LS_COLORS
    '';
    # oh-my-zsh = { # "ohMyZsh" without Home Manager
    #   enable = true;
    #   plugins = [ "git" ];
    #   # theme = "powerlevel10k";
    # };
  };
}
