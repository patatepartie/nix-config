{ pkgs }:

let
  unknownWarnings = import ../unknown-warnings.nix { inherit pkgs; };
  fixtures = ./unknown-warnings;
  gitNth = import ../../2023-macbook-pro/git-nth.nix { inherit pkgs; };
in
{
  unknown-warnings = pkgs.runCommand "unknown-warnings-test" { } ''
    ${unknownWarnings} ${fixtures}/rebuild-output.txt ${fixtures}/accepted.txt > actual.txt
    diff -u ${fixtures}/expected.txt actual.txt

    ${unknownWarnings} ${fixtures}/rebuild-output.txt /no/accepted/list > actual-without-list.txt
    diff -u ${fixtures}/expected-without-list.txt actual-without-list.txt

    touch $out
  '';

  git-nth = pkgs.runCommand "git-nth-test"
    {
      nativeBuildInputs = [ pkgs.git gitNth ];
    }
    ''
      actual=$PWD/actual.txt
      . ${./git-nth/run.sh} > "$actual"
      diff -u ${./git-nth/expected.txt} "$actual"

      touch $out
    '';
}
