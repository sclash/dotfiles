{ pkgs, ... }:

{
  # Lean 4 toolchain manager; reads each project's lean-toolchain file.
  home.packages = [ pkgs.elan ];
}
