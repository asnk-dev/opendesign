{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.open-design;
in
{
  options.programs.open-design = {
    enable = lib.mkEnableOption "the OpenDesign desktop client";

    package = lib.mkOption {
      type = lib.types.package;
      description = "The open-design package to install.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      example = lib.literalExpression "[ pkgs.git pkgs.claude-code pkgs.codex ]";
      description = ''
        Packages prepended to the client's PATH. OpenDesign drives coding-agent
        CLIs (claude, codex, opencode, ...) and tools such as git that it finds
        on PATH; it also searches the user and system Nix profiles.
      '';
    };

    allowedInternalHosts = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[^,[:space:]/]+");
      default = [ ];
      example = [
        "pica"
        "192.168.1.20"
      ];
      description = ''
        Hostnames or IP addresses that user-configured provider endpoints may
        use even though they resolve to private address space, exported as
        OD_ALLOWED_INTERNAL_HOSTS. OpenDesign otherwise rejects such endpoints
        with "Access forbidden". List exact hosts; CIDR ranges are not
        supported. Loopback addresses are always allowed.
      '';
    };

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "The installed package, wrapped with extraPackages and allowedInternalHosts.";
    };
  };

  config.programs.open-design.finalPackage =
    if cfg.extraPackages == [ ] && cfg.allowedInternalHosts == [ ] then
      cfg.package
    else
      pkgs.symlinkJoin {
        name = "open-design-configured";
        paths = [ cfg.package ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram "$out/bin/open-design" ${
            lib.escapeShellArgs (
              lib.optionals (cfg.extraPackages != [ ]) [
                "--prefix"
                "PATH"
                ":"
                (lib.makeBinPath cfg.extraPackages)
              ]
              ++ lib.optionals (cfg.allowedInternalHosts != [ ]) [
                "--set"
                "OD_ALLOWED_INTERNAL_HOSTS"
                (lib.concatStringsSep "," cfg.allowedInternalHosts)
              ]
            )
          }
        '';
        inherit (cfg.package) meta;
      };
}
