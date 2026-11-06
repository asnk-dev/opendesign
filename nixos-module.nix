{ config, lib, ... }:

let
  cfg = config.programs.open-design;
in
{
  imports = [ ./module-common.nix ];

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.finalPackage ];
  };
}
