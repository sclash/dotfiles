{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "nixpkgs/nixos-26.11";
    # nixpkgs.url = "github:nixos/nixpkgs";
    nixpkgs-unstable.url = "nixpkgs/nixos-unstable";
    nixpkgs-master.url = "github:nixos/nixpkgs";
    nix-snapd.url = "github:nix-community/nix-snapd";
    nix-snapd.inputs.nixpkgs.follows = "nixpkgs";

    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
    # flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs-unstable";

    # home-manager.url = "github:nix-community/home-manager/release-25.11";
    home-manager.url = "github:nix-community/home-manager/release-26.11";
    # home-manager.inputs.nixpkgs.follows = "nixpkgs-unstable";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixd.url = "github:nix-community/nixd";
    # Match the system nixpkgs so nixd's glibc tracks the system nix-ld libs;
    # its own pinned nixpkgs otherwise links an older glibc (e.g. 2.42 vs 2.44).
    nixd.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # my-dotfiles.url = "https://github.com/sclash/dotfiles";
    # my-dotifiles.inputs = { ref = "master"; };
    # my-dotfiles.url = "github:sclash/dotfiles";

    my-dotfiles = {
      url = "github:sclash/dotfiles?ref=quickshell";
      # url = "github:sclash/dotfiles?ref=home-manager";
      # url = "https://github.com/sclash/dotfiles?ref=master";
      # `rev` pins to a specific commit
      # `ref` pins to a branch (optional, defaults to default branch)
      flake = false; # if the repo is not a flake
      # ref = "master";  # track master branch
    };

    neovimrc = {
      url = "github:sclash/neovimrc?ref=native";
      # url = "github:sclash/neovimrc?ref=master";
      # url = "https://github.com/sclash/neovimrc?ref=master";
      flake = false; # if the repo is not a flake
    };
    #    ashell = {
    # url = "github:MalpenZibo/ashell";
    #    };
    #
    elephant = {
      url = "github:abenz1267/elephant";
    };

    walker = {
      url = "github:abenz1267/walker";
      inputs.elephant.follows = "elephant";
    };

    # Ships the package and the Home Manager module. Do not add
    # inputs.nixpkgs.follows: overriding an input invalidates the Cachix cache.
    luciole = {
      url = "github:noctalia-dev/luciole";
    };

    ripwire-src = {
      url = "github:redhat-et/ripwire/v0.6.1";
      flake = false;
    };

    opencode-src = {
      url = "github:anomalyco/opencode/v1.18.31";
      flake = false;
    };

    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/snapshot.tar.gz";
    };

  };

  # outputs = inputs@{ self, nixpkgs, nixpkgs-unstable, flake-parts, home-manager
  #   , nixd, elephant, walker, my-dotfiles, neovimrc, ... }:
  outputs =
    inputs@{
      self,
      flake-parts,
      nixpkgs,
      nixpkgs-unstable,
      nixpkgs-master,
      home-manager,
      my-dotfiles,
      # neovimrc,
      nixd,
      sops-nix,
      ...
    }:

    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      pkgs = nixpkgs.legacyPackages.${system};
      # pkgs-unstable = nixpkgs-unstable.legacyPackages.${system};
      # pkgs-master = nixpkgs-master.legacyPackages.${system};
      # Package set for the standalone homeConfigurations (and so checks.portable).
      # legacyPackages carries nixpkgs' default config, which refuses unfree
      # packages; the NixOS system allows them, and home-manager there uses the
      # system's pkgs (useGlobalPkgs), so match it here.
      pkgsHome = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      mkPkgsUnstable =
        hostSystem:
        import nixpkgs-unstable {
          system = hostSystem;
          config.allowUnfree = true;
          overlays = [
            (final: prev: {
              deepseek-harness = prev.deepseek-harness.overrideAttrs (
                finalAttrs: prevAttrs: {
                  version = "0.3.0-rc.4";
                  # To get the src sha256: set hash = lib.fakeHash, run
                  #   nixos-rebuild build --flake ./nixos#default --impure
                  # and copy the `got: sha256-...` value into hash.
                  # (leaveDotGit/postFetch changes the hash, so plain
                  # `nix-prefetch-url --unpack` would not match.)
                  src = prev.fetchFromGitHub {
                    owner = "deepseek-ai";
                    repo = "deepseek-harness";
                    tag = "dsh-v${finalAttrs.version}";
                    hash = "sha256-3jbAPnPdRI7RNo4X8sfSAkcPoTODgWOyXV/hmO30bCE=";

                    # Capture the commit hash at fetch time to avoid git build dependency
                    leaveDotGit = true;
                    postFetch = ''
                      cd $out
                      git rev-parse HEAD > .git-commit
                      rm -rf .git
                    '';
                  };
                  # To get the pnpmDeps sha256: set hash = lib.fakeHash, run
                  #   nixos-rebuild build --flake ./nixos#default --impure
                  # and copy the `got: sha256-...` value into hash.
                  pnpmDeps = prev.fetchPnpmDeps {
                    inherit (finalAttrs) pname version src;
                    pnpm = prev.pnpm_11;
                    fetcherVersion = 4;
                    hash = "sha256-oevol6kvPwPsUuzVAzCaDhCf92OFB+hgJVa/0a/0GBg=";
                  };
                }
              );
            })
          ];
        };
      mkPkgsMaster =
        hostSystem:
        import nixpkgs-master {
          system = hostSystem;
          config.allowUnfree = true;
          overlays = [
            (final: prev: {
              ripwire = prev.ripwire.overrideAttrs (
                finalAttrs: prevAttrs: {
                  version = builtins.head (
                    builtins.match ".*project\\(ripwire VERSION ([0-9]+\\.[0-9]+\\.[0-9]+).*" (
                      builtins.readFile "${inputs.ripwire-src}/CMakeLists.txt"
                    )
                  );
                  src = inputs.ripwire-src;
                }
              );
              # nixpkgs is stuck at 0.0.16; drop this once nixpkgs >= 0.0.17

              # To get fx-sh sha256
              # nix-prefetch-url --unpack https://github.com/vercel-labs/fx/archive/refs/tags/v0.0.20.tar.gz | xargs nix hash convert --hash-algo sha256 --to sri
              fx-sh = prev.fx-sh.overrideAttrs (
                finalAttrs: prevAttrs: {
                  version = "0.0.21";
                  src = prev.fetchFromGitHub {
                    owner = "vercel-labs";
                    repo = "fx";
                    tag = "v${finalAttrs.version}";
                    hash = "sha256-taTdhXTUJkCG9xg3UE/yMI6e020S8SDTrzRYekzq/VE=";
                  };
                }
              );
              # opencode = prev.opencode.overrideAttrs (finalAttrs: prevAttrs: {
              #   version =
              #     (builtins.fromJSON (
              #       builtins.readFile "${inputs.opencode-src}/packages/opencode/package.json"
              #     )).version;
              #   src = inputs.opencode-src;
              #   passthru = prevAttrs.passthru // {
              #     node_modules = prevAttrs.passthru.node_modules.overrideAttrs (old: {
              #       outputHash = "sha256-3BXy+zxgav8IZCBtMS3cUZc3Vq/1WPQ8msGriwxUXmw=";
              #     });
              #   };
              # });
            })
          ];
        };
      # `system` only serves the standalone homeConfigurations and flake checks.
      # The NixOS system takes its architecture from the machine's hardware config.
      pkgs-unstable = mkPkgsUnstable system;
      pkgs-master = mkPkgsMaster system;
      user = import ../lib/user.nix;
      inherit (user) username homeDirectory dotfiles;

      # The machine layer (disks, bootloader, hostname, ...) lives outside this
      # repo. Rebuilds use --impure and read it from /etc/nixos. Pure evaluation
      # such as `nix flake check` cannot, so it uses a stub. DOTFILES_MACHINE_DIR
      # points at another directory for testing.
      machineDir =
        let
          override = builtins.getEnv "DOTFILES_MACHINE_DIR";
        in
        if override != "" then override else "/etc/nixos";
      machineModules =
        if builtins ? currentSystem then
          map (file: /. + "${machineDir}/${file}") [
            "hardware-configuration.nix"
            "machine.nix"
          ]
        else
          [ ./tests/stub-machine.nix ];

    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      debug = true;
      systems = [ system ];
      perSystem =
        { pkgs, ... }:
        {
          checks.generation = pkgs.runCommand "nixos-generation-check" { } ''
            bash ${./tests/check-generation.sh} \
              ${
                pkgs.lib.escapeShellArg
                  self.nixosConfigurations.default.config.home-manager.users.${username}.home.activationPackage
              } \
              ${pkgs.lib.escapeShellArg self.homeConfigurations.default.config.home.homeDirectory} \
              ${pkgs.lib.escapeShellArg self.nixosConfigurations.default.config.sops.age.keyFile} \
              ${../my-opencode/v2/opencode.jsonc}
            touch $out
          '';

          checks.portable = pkgs.runCommand "nixos-portable-check" { } ''
            bash ${./tests/check-generation.sh} \
              ${pkgs.lib.escapeShellArg self.homeConfigurations.check.activationPackage} \
              ${pkgs.lib.escapeShellArg "/tmp/checkuser"} \
              ${pkgs.lib.escapeShellArg "/tmp/checkuser/.config/sops/age/keys.txt"} \
              ${../my-opencode/v2/opencode.jsonc}
            touch $out
          '';

          checks.identity =
            assert self.nixosConfigurations.default.config.users.users.${username}.home == homeDirectory;
            assert
              self.nixosConfigurations.default.config.services.greetd.settings.initial_session.user == username;
            assert self.nixosConfigurations.default.config.sops.secrets.github_pat.owner == username;
            assert builtins.hasAttr username self.nixosConfigurations.default.config.home-manager.users;
            pkgs.runCommand "nixos-identity-check" { } "touch $out";
        };

      flake = {

        nixosConfigurations = {
          default = inputs.nixpkgs.lib.nixosSystem {
            modules = [
              ./configuration.nix
            ]
            ++ machineModules
            ++ [
              inputs.sops-nix.nixosModules.sops

              {
                nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
                nixpkgs.overlays = [ nixd.overlays.default ];
              }

              home-manager.nixosModules.home-manager
              (
                { pkgs, ... }:
                let
                  hostPkgsUnstable = mkPkgsUnstable pkgs.stdenv.hostPlatform.system;
                  hostPkgsMaster = mkPkgsMaster pkgs.stdenv.hostPlatform.system;
                in
                {
                  _module.args.pkgs-unstable = hostPkgsUnstable;
                  _module.args.pkgs-master = hostPkgsMaster;

                  home-manager.useGlobalPkgs = true;
                  home-manager.useUserPackages = true;
                  home-manager.users.${username} = ./home.nix;
                  home-manager.extraSpecialArgs = {
                    inherit my-dotfiles;
                    inherit inputs;
                    # inherit neovimrc;
                    pkgs-unstable = hostPkgsUnstable;
                    pkgs-master = hostPkgsMaster;
                    inherit (user) username homeDirectory dotfiles;
                  };
                  # home-manager.backupCommand = "mv $source $target";
                  # home-manager.backupCommand = "false";
                  # home-manager.backupFileExtension = "hm-backup";
                  # home-manager.overwriteBackup = true;

                  # Optionally, use home-manager.extraSpecialArgs to pass
                  # arguments to home.nix
                }
              )
            ];
            specialArgs = {
              inherit (user) username homeDirectory dotfiles;
              inherit inputs;
            };
          };
        };

        homeConfigurations = {
          default = inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = pkgsHome;
            modules = [
              ./home.nix
              {
                home.username = username;
                home.homeDirectory = homeDirectory;
                nix.package = pkgs.nix;
              }
            ];
            extraSpecialArgs = {
              inherit my-dotfiles;
              inherit inputs;
              inherit pkgs-unstable pkgs-master;
              inherit (user) username homeDirectory dotfiles;
            };
          };
          check = inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = pkgsHome;
            modules = [
              ./home.nix
              {
                home.username = "checkuser";
                home.homeDirectory = "/tmp/checkuser";
                nix.package = pkgs.nix;
              }
            ];
            extraSpecialArgs = {
              inherit my-dotfiles pkgs-unstable pkgs-master;
              inherit inputs;
              username = "checkuser";
              homeDirectory = "/tmp/checkuser";
              dotfiles = "/tmp/checkuser/dotfiles";
            };
          };
        };
      };
    };

}
