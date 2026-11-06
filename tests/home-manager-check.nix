{
  lib,
  homeManagerConfiguration,
  homeManagerModule,
  package,
  pkgs,
}:

let
  evaluate =
    settings:
    homeManagerConfiguration {
      inherit pkgs;
      modules = [
        homeManagerModule
        {
          home = {
            username = "open-design";
            homeDirectory = "/home/open-design";
            stateVersion = "26.05";
          };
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
  withHosts = evaluate { allowedInternalHosts = [ "pica" ]; };

  configuredPackage = withTools.config.programs.open-design.finalPackage;
  hostsPackage = withHosts.config.programs.open-design.finalPackage;
in
assert lib.elem package defaults.config.home.packages;
assert lib.elem configuredPackage withTools.config.home.packages;
assert !(lib.elem package withTools.config.home.packages);
assert lib.elem hostsPackage withHosts.config.home.packages;
assert hostsPackage != package;
pkgs.runCommand "open-design-home-manager-check" { } ''
  grep -F '${lib.makeBinPath [ pkgs.git ]}' ${configuredPackage}/bin/open-design
  grep -F "OD_ALLOWED_INTERNAL_HOSTS='pica'" ${hostsPackage}/bin/open-design
  touch "$out"
''
