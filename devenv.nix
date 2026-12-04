{ pkgs, ... }:

{
  # https://devenv.sh/languages/
  languages.zig = {
    enable = true;
    package = pkgs.zig_0_17;
  };

  # https://github.com/blopker/codebook
  packages = [ pkgs.codebook ];

  enterShell = ''
    zig version
  '';

  enterTest = ''
    zig version | grep "^0\.17\."
    codebook-lsp lint .
    zig build test
  '';
}
