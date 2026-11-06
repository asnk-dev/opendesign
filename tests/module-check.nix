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
  withHosts = evaluate {
    allowedInternalHosts = [
      "pica"
      "192.168.1.20"
    ];
  };

  findConfigured =
    evaluated:
    lib.findFirst (
      candidate: lib.hasPrefix "open-design-configured" candidate.name
    ) (throw "configured package not found") evaluated.config.environment.systemPackages;
  configuredPackage = findConfigured withTools;
  hostsPackage = findConfigured withHosts;
in
assert lib.elem package defaults.config.environment.systemPackages;
assert !(lib.elem package withTools.config.environment.systemPackages);
assert !(lib.elem package withHosts.config.environment.systemPackages);
pkgs.runCommand "open-design-module-check" { } ''
  grep -F '${lib.makeBinPath [ pkgs.git ]}' ${configuredPackage}/bin/open-design
  ! grep -F OD_ALLOWED_INTERNAL_HOSTS ${configuredPackage}/bin/open-design
  grep -F "OD_ALLOWED_INTERNAL_HOSTS='pica,192.168.1.20'" ${hostsPackage}/bin/open-design
  touch "$out"
''
