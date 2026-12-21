{ inputs, ... }:

{
  # Upstream module installs the flake package (not pkgs.luciole, which is
  # absent from the stable channel and differs from the upstream wrapper) and
  # renders programs.luciole.settings into ~/.config/luciole/config.toml.
  imports = [ inputs.luciole.homeModules.default ];

  programs.luciole.enable = true;
}
