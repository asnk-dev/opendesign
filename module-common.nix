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

    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "The installed package, including extraPackages on its PATH.";
    };
  };

  config.programs.open-design.finalPackage =
    if cfg.extraPackages == [ ] then
      cfg.package
    else
      pkgs.symlinkJoin {
        name = "open-design-configured";
        paths = [ cfg.package ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram "$out/bin/open-design" \
            --prefix PATH : ${lib.makeBinPath cfg.extraPackages}
        '';
        inherit (cfg.package) meta;
      };
}
