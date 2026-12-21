{
  config,
  inputs,
  ...
}:

{
  # Upstream module installs the flake package (not pkgs.luciole, which is
  # absent from the stable channel and differs from the upstream wrapper).
  imports = [ inputs.luciole.homeModules.default ];

  programs.luciole.enable = true;

  # Keep config.toml and colors.toml in the dotfiles checkout, matching hypr,
  # ghostty, quickshell and walker: edit files live, no rebuild needed. Do not
  # set programs.luciole.settings, which would also write config.toml via xdg.
  home.file.".config/luciole" = {
    source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/luciole";
    force = true;
  };
}
