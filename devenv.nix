{ pkgs, ... }:

{
  # https://devenv.sh/languages/
  languages.zig = {
    enable = true;
    package = pkgs.zig_0_17;
  };

  enterShell = ''
    zig version
  '';

  enterTest = ''
    zig version | grep "^0\.17\."
  '';
}
