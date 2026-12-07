	# Secrets, the same model as nixos/sops.nix.
	#
	# nixos/secrets/template.yaml is the one list of names. wsl/secrets/template.yaml
	# is a symlink to it, so WSL inherits exactly the keys a NixOS machine gets —
	# every one set to `null`. Each WSL instance has its own encrypted file,
	# ~/.config/sops-nix/wsl-secrets.yaml, created by bootstrap.sh from that
	# template and encrypted to this instance's own age key.
	#
	# Only a name with a real value is declared: sops leaves an unset name as a
	# readable `name: null`, and sops-nix refuses the whole manifest if a declared
	# one has no value. The test is the same one nixos/sops.nix uses (`name: ENC[`),
	# so a null never breaks the switch — it only produces a warning.
	{
	  config,
	  lib,
	  ...
	}:
	let
	  home = config.home.homeDirectory;
	  template = ../secrets/template.yaml;
	  lines = text: lib.filter (line: line != "") (lib.splitString "\n" text);

	  # Same contract as nixos/sops.nix; the message never quotes the line,
	  # because a bad one could hold a real credential.
	  templateNames =
	    map (
	      line:
	      let
	        match = builtins.match "([A-Za-z0-9_.-]+): null" line;
	      in
	      if match == null then
	        throw "nixos/secrets/template.yaml: every line must be `name: null`"
	      else
	        builtins.head match
	    ) (lines (builtins.readFile template));

	  # This machine's file: DOTFILES_WSL_SECRETS when bootstrap or update
	  # exported it, otherwise the per-instance path when it exists. The shared
	  # repo file (several instances' keys) stays as an explicit fallback only.
	  # A pure evaluation such as `nix flake check` cannot look outside the store,
	  # so it reads the committed file.
	  override = builtins.getEnv "DOTFILES_WSL_SECRETS";
	  localFile = "${home}/.config/sops-nix/wsl-secrets.yaml";
	  file =
	    if override != "" then
	      override
	    else if (builtins ? currentSystem) && builtins.pathExists localFile then
	      localFile
	    else
	      ../secrets/secrets.yaml;

	  # sops encrypts values, not names, and leaves an unset name as a readable
	  # `name: null`. Only `ENC[` lines hold a value, so no key is needed here.
	  filled =
	    if builtins.pathExists file then
	      map (m: builtins.elemAt m 0) (
	        builtins.filter (m: m != null) (
	          map
	            (line: builtins.match "([A-Za-z0-9_.-]+): ENC\\[.*" line)
	            (lib.splitString "\n" (builtins.readFile file))
	        )
	      )
	    else
	      [ ];

	  names = lib.filter (name: lib.elem name filled) templateNames;
	  unset = lib.filter (name: !(lib.elem name filled)) templateNames;
	in
	{
	  sops = {
	    age.keyFile = "${home}/.config/sops/age/keys.txt";
	    defaultSopsFile = file;
	    defaultSopsFormat = "yaml";
	    # The file lives outside the store, so it is read at activation, not at
	    # build (as in nixos/sops.nix).
	    validateSopsFiles = false;
	    secrets = lib.genAttrs names (_: { });
	  };

	  warnings = lib.optional (unset != [ ]) ''
	    wsl secrets: ${file} has no value for ${lib.concatStringsSep ", " unset}.
	    They stay undeclared, so the switch works with the values that are set.
	    Fill them on this instance:
	      nix run ~/dotfiles/wsl#sops -- --config ~/dotfiles/wsl/.sops.yaml ${file}
	  '';
	}
