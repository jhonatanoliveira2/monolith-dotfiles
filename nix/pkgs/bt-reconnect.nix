# monolith-bt-reconnect (configs/.local/bin/monolith-bt-reconnect): reconnects the paired, trusted Bluetooth
# devices that were connected, after a boot, a resume, or when they come back in range. Python + PyGObject
# (Gio's D-Bus); the GLib / Gio typelibs come in through the wrapper. Run as a user service by
# nix/modules/nixos/system.nix (monolith.bluetooth.autoReconnect).
{
  lib,
  stdenvNoCC,
  python3,
  wrapGAppsNoGuiHook,
  gobject-introspection,
  glib,
}:
let
  python = python3.withPackages (ps: [ ps.pygobject3 ]);
in
stdenvNoCC.mkDerivation {
  pname = "monolith-bt-reconnect";
  version = "1";
  src = ../../configs/.local/bin/monolith-bt-reconnect;
  dontUnpack = true;
  nativeBuildInputs = [
    wrapGAppsNoGuiHook
    gobject-introspection
  ];
  buildInputs = [ glib ];
  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/monolith-bt-reconnect
    substituteInPlace $out/bin/monolith-bt-reconnect --replace-fail "#!/usr/bin/env python3" "#!${python}/bin/python3 -I"
    runHook postInstall
  '';
  meta = {
    description = "Reconnect paired Bluetooth devices after boot, resume and link loss (MONOLITH)";
    license = lib.licenses.mit;
    mainProgram = "monolith-bt-reconnect";
    platforms = lib.platforms.linux;
  };
}
