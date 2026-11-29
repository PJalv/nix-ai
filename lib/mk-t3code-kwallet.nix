{
  pkgs,
  t3code,
}:
pkgs.symlinkJoin {
  name = "${t3code.name}-kwallet";
  paths = [t3code];
  nativeBuildInputs = [pkgs.makeWrapper];
  postBuild = ''
    wrapProgram "$out/bin/t3code" --add-flags "--password-store=kwallet6"
  '';
}
