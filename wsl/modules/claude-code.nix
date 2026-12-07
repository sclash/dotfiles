	# Claude Code comes from pkgs-unstable via wsl/packages.nix and owns
	# ~/.claude/settings.json. Only skills, commands and the global CLAUDE.md
	# are linked, from v2 with the WSL copies applied, plus the .agents skills
	# NixOS links too.
	{ config, lib, ... }:
	let
	  home = config.home.homeDirectory;
	  v2 = import ../lib/v2-overlay.nix { inherit config lib; };
	  skills = [
	    "explore-codebase"
	    "high-perf-systems"
	    "download-video"
	    "transcribe-media"
	  ];
	  # Shared agent skills live in the repo, outside v2, on purpose: NixOS
	  # links the same three paths into ~/.claude/skills.
	  agentSkills = [
	    "agent-browser"
	    "new-sandbox"
	    "create-new-sandbox-template"
	  ];
	in
	{
	  home.file =
	    lib.mapAttrs' (rel: lib.nameValuePair ".claude/${rel}") (
	      lib.mergeAttrsList (map (s: v2 "skills/${s}") skills)
	    )
	    // lib.mapAttrs' (s: lib.nameValuePair ".claude/skills/${s}") (
	      lib.genAttrs agentSkills (s: {
	        source = config.lib.file.mkOutOfStoreSymlink "${home}/dotfiles/.agents/skills/${s}";
	      })
	    )
	    // {
	      # Same commands and global instructions as NixOS; both only refer to
	      # ~ and the repo, so no WSL copy is needed.
	      ".claude/commands".source =
	        config.lib.file.mkOutOfStoreSymlink "${home}/dotfiles/nixos/programs/claude-code/.claude/commands";
	      ".claude/CLAUDE.md".source =
	        config.lib.file.mkOutOfStoreSymlink "${home}/dotfiles/nixos/programs/claude-code/.claude/CLAUDE.md";
	    };
	}
