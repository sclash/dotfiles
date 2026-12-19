{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  pkgs-master,
  # my-dotfiles,
  ...
}:

{
  home.packages = [ pkgs-unstable.deepseek-harness ];
}
