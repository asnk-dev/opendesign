{
  lib,
  nixosModule,
  nixosSystem,
  package,
  pkgs,
}:

let
  evaluate =
    settings:
    nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules = [
        nixosModule
        {
          boot.isContainer = true;
          system.stateVersion = "26.05";
          programs.open-design = {
            enable = true;
            inherit package;
          }
          // settings;
        }
      ];
    };

  defaults = evaluate { };
  withTools = evaluate { extraPackages = [ pkgs.git ]; };

  configuredPackage = lib.findFirst (
    candidate: lib.hasPrefix "open-design-configured" candidate.name
  ) (throw "configured package not found") withTools.config.environment.systemPackages;
in
assert lib.elem package defaults.config.environment.systemPackages;
assert !(lib.elem package withTools.config.environment.systemPackages);
pkgs.runCommand "open-design-module-check" { } ''
  grep -F '${lib.makeBinPath [ pkgs.git ]}' ${configuredPackage}/bin/open-design
  touch "$out"
''
