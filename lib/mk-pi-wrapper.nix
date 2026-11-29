# Pi wrapper that pins PI_PACKAGE_DIR to the wrapped derivation so Pi always
# locates its bundled themes/runtime assets and never inherits an older value.
{
  lib,
  writeShellScriptBin,
  pi,
}:
(writeShellScriptBin "pi" ''
  # Pi locates bundled themes and other runtime assets through this directory.
  # Never inherit it from a parent Pi agent or an older install.
  export PI_PACKAGE_DIR=${pi}/lib/node_modules/@earendil-works/pi-coding-agent
  exec ${pi}/bin/pi "$@"
'').overrideAttrs (old: {
  pname = "pi";
  version = pi.version or "0.0.0";
  passthru = (old.passthru or {}) // {inherit pi;};
  meta = (old.meta or {}) // {
    description = "Pi coding agent wrapper with isolated PI_PACKAGE_DIR";
    license = lib.licenses.mit;
    mainProgram = "pi";
  };
})
