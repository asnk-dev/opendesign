{ pkgs, ... }:

{
  name = "opendesign";

  packages = with pkgs; [
    just
  ];

  git-hooks = {
    enable = true;
    hooks = {
      convco = {
        enable = true;
      };
    };
  };
}
