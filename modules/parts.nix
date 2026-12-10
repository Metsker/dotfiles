{ inputs, ... }:

{
  # Declares the flake.modules.<class>.<name> option.
  imports = [ inputs.flake-parts.flakeModules.modules ];

  systems = [ "x86_64-linux" ];
}
