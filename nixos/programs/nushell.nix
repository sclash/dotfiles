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
  programs.nushell = {
    enable = true;
    package = pkgs-unstable.nushell;
    # Keep the pre-26.11 behavior now that the default flipped to true.
    loadSessionVariables = false;
    # plugins = with pkgs; [
    # 	nushellPlugins.formats
    # 	nushellPlugins.polars
    # 	nushellPlugins.gstat
    # 	nushellPlugins.highlight
    # 	nushellPlugins.dbus
    # 	nushellPlugins.net
    # 	nushellPlugins.desktop_notifications
    # ];
    extraConfig = "
    		$env.config.edit_mode = 'vi'
	";
  };
  # home.file = {
  #   ".config/nushell/config.nu" = {
  #     force = true;
  #   };
  # };
}
