	# WSL copy of nixos/programs/gh.nix: same client settings, package from
	# nixpkgs. The module installs gh, so packages.nix no longer lists it.
	{ pkgs, ... }:
	{
	  programs.gh = {
	    enable = true;
	    package = pkgs.gh;
	    settings = {
	      git_protocol = "ssh";
	    };
	  };
	}
