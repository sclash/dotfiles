	# WSL copy of nixos/programs/zsh.nix: home-manager instead of nixos-rebuild,
	# and secrets from sops-nix's home-manager paths instead of /run/secrets.
	#
	# A name is declared only when the encrypted file has a value for it (see
	# modules/sops.nix), so every reference is conditional twice over:
	# once at eval time (an undeclared name has no path) and once in the shell
	# (the file may not be decrypted yet on first login).
	{ config, lib, ... }:
	let
	  has = name: builtins.hasAttr name config.sops.secrets;
	  path = name: config.sops.secrets.${name}.path;
	  guarded =
	    name: vars:
	    lib.optionalString (has name) ''
	      if [ -f ${path name} ]; then
	      ${lib.concatMapStringsSep "\n      " (var: ''export ${var}="$(cat ${path name})"'') vars}
	      fi
	    '';
	in
	{
	  programs.zsh = {
	    enable = true;
	    enableCompletion = true;
	    autosuggestion.enable = true;
	    autocd = true;
	    syntaxHighlighting.enable = true;

	    shellAliases = {
	      ll = "ls -l";
	      edit = "sudo -e";
	      update = "bash ~/dotfiles/wsl/update.sh";
	      ftm = "${config.home.homeDirectory}/dotfiles/scripts/tmux-sessionizer.sh";
	    };

	    history.ignoreAllDups = true;
	    history.path = "$HOME/.zsh_history";
	    history.size = 10000;

	    # Same names and precedence as nixos/programs/zsh.nix, where the classic
	    # PAT wins when both exist.
	    initContent = ''
	      ${guarded "github_pat" [ "GITHUB_PERSONAL_ACCESS_TOKEN" "GH_TOKEN" ]}
	      ${guarded "github_pat_classic" [ "GITHUB_PERSONAL_ACCESS_TOKEN" "GH_TOKEN" ]}
	      ${guarded "hf_token" [ "HF_TOKEN" ]}
	      ${guarded "openrouter" [ "OPENROUTER_API" "OPENROUTER_API_KEY" ]}
	      ${guarded "opencode" [ "OPENCODE" "OPENCODE_API_KEY" ]}
	      ${guarded "cheaper_inference" [ "CHEAPER_INFERENCE" "CHEAPER_INFERENCE_API_KEY" ]}
	      ${guarded "openrouter_management_key" [ "OPENROUTER_MANAGEMENT_API" "OPENROUTER_MANAGEMENT_API_KEY" ]}
	      ${guarded "groq" [ "GROQ_API_KEY" ]}

	      show_eza_tree() {
	        level_arg=''${1:-2}
	        eza --tree --level="$level_arg" --long --icons --git
	      }

	      alias lz='show_eza_tree'
	    '';
	     envExtra = ''
	   if [ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]; then
	     . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
	   elif [ -e "$HOME/.nix-profile/etc/profile.d/nix.sh" ]; then
	     . "$HOME/.nix-profile/etc/profile.d/nix.sh"
	   fi
	 '';
	  };
	}
