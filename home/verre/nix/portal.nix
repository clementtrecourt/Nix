# The file window as every program's "Open a file" and "Save as" in the Hyprland session. When it
# does not show, files/portal.py hands the question to the GTK dialog.
{pkgs, ...}: let
  name = "org.freedesktop.impl.portal.desktop.verre";
  python = pkgs.python3.withPackages (p: [p.dbus-fast]);
  portal = pkgs.runCommand "xdg-desktop-portal-verre" {} ''
    mkdir -p $out/share/xdg-desktop-portal/portals $out/share/dbus-1/services $out/lib/systemd/user
    cat > $out/share/xdg-desktop-portal/portals/verre.portal <<E
    [portal]
    DBusName=${name}
    Interfaces=org.freedesktop.impl.portal.FileChooser
    UseIn=Hyprland
    E
    cat > $out/share/dbus-1/services/${name}.service <<E
    [D-BUS Service]
    Name=${name}
    Exec=${pkgs.coreutils}/bin/false
    SystemdService=xdg-desktop-portal-verre.service
    E
    cat > $out/lib/systemd/user/xdg-desktop-portal-verre.service <<E
    [Unit]
    Description=File dialogs in the Verre file window
    PartOf=graphical-session.target
    After=graphical-session.target
    [Service]
    Type=dbus
    BusName=${name}
    Environment=PATH=/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin
    ExecStart=${python}/bin/python3 -B %h/.config/quickshell/verre/files/portal.py
    Restart=on-failure
    # The windows belong to the session, not to this service.
    KillMode=process
    E
    sed -i 's/^ *//' $out/share/xdg-desktop-portal/portals/* $out/share/dbus-1/services/* $out/lib/systemd/user/*
  '';
in {
  xdg.portal = {
    extraPortals = [portal pkgs.xdg-desktop-portal-gtk];
    config.hyprland = {
      default = ["hyprland" "gtk"];
      "org.freedesktop.impl.portal.FileChooser" = ["verre" "gtk"];
    };
  };
}
