{
  config,
  pkgs-unstable,
  ...
}:

let
  # Public release source pinned by tag + Nixpkgs-compatible SRI hash (ADR-096).
  mdrSrc = pkgs-unstable.fetchFromGitHub {
    owner = "sclash";
    repo = "md-reader";
    rev = "v0.1.2";
    hash = "sha256-ybGUiJJk29nJVEMLA3ddIT3a4MyLJF5KbKcvUbJeDRk=";
  };
  # Build with pkgs-unstable: the package needs zig_0_17.
  mdr = pkgs-unstable.callPackage (import (mdrSrc + "/nix/package.nix")) {
    pkgs = pkgs-unstable;
  };
in
{
  imports = [ (import (mdrSrc + "/nix/home-manager-module.nix")) ];

  programs.mdr = {
    enable = true;
    package = mdr;
    # Live-edited config in the dotfiles checkout (mkOutOfStoreSymlink).
    configFile = "${config.home.homeDirectory}/dotfiles/mdr/config.toml";
  };
}
