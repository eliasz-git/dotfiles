{ config, lib, pkgs, ... }:

# lidm — lightweight colorful TUI display manager (replaces SDDM on the
# desktop host). lidm is a pure-TTY greeter: it reads PAM, lists local users
# and available wayland/x11 sessions, and starts the chosen session on a VT.
#
# Because lidm has no auto-login (unlike the SDDM config it replaces), every
# boot lands on the greeter. The desktop host must drop SDDM auto-login.
let
  cfg = config.tundra.lidm;
in
{
  options.tundra = {
    lidm = {
      enable = lib.mkEnableOption "Use LiDM as the display manager";
      tty = lib.mkOption {
        type = lib.types.int;
        default = 7;
        description = "TTY lidm runs on";
      };
      theme = lib.mkOption {
        type = lib.types.str;
        default = "tundra";
        description = "lidm theme name (matches a file in themes/lidm/)";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Make sure the lidm package is available system-wide. pkgs.lidm comes
    # from the local overlay in flake.nix (pkgs/lidm/default.nix).
    environment.systemPackages = [ pkgs.lidm ];

    # systemd service: runs lidm on the configured VT.
    systemd.services.lidm = {
      description = "LiDM display manager";
      after = [ "systemd-user-sessions.service" "plymouth-quit-wait.service" ];
      serviceConfig = {
        Type = "idle";
        # The session Exec (e.g. `mango`) is resolved with execvpe against
        # PATH, so PATH must include /run/current-system/sw/bin where NixOS
        # puts the mango binary. Without this, execvpe fails with
        # "session exec error: no such file or directory".
        Environment = "PATH=/run/current-system/sw/bin:/run/current-system/sw/sbin:/usr/bin:/bin:/usr/sbin:/sbin";
        ExecStart = "${pkgs.lidm}/bin/lidm ${toString cfg.tty}";
        StandardInput = "tty";
        StandardOutput = "tty";
        StandardError = "tty";
        TTYPath = "/dev/tty${toString cfg.tty}";
        TTYReset = "yes";
        TTYVHangup = "yes";
        Restart = "always";
      };
      wantedBy = [ "graphical.target" ];
      unitConfig = {
        Alias = "display-manager.service";
      };
    };

    # lidm reads session .desktop files from /etc/lidm/{wayland-sessions,
    # xsessions} (compile-time paths in pkgs/lidm). /run/current-system/sw/share
    # is read-only, so populate /etc/lidm instead. The mango .desktop below
    # launches `mango`, which lidm resolves via PATH (set in the service above).
    systemd.tmpfiles.rules = [
      "d /etc/lidm/wayland-sessions 0755 root root - -"
      "d /etc/lidm/xsessions 0755 root root - -"
    ];

    environment.etc."lidm/wayland-sessions/mango.desktop".text = ''
      [Desktop Entry]
      Encoding=UTF-8
      Name=Mango
      DesktopNames=mango;wlroots
      Comment=mango WM
      Exec=mango
      Icon=mango
      Type=Application
    '';

    # Point /etc/lidm.ini at the chosen theme, shipped in themes/lidm/.
    environment.etc."lidm.ini".source = ../../themes/lidm/${cfg.theme}.ini;

    # PAM: lidm defaults to the "login" PAM service, which NixOS provides.
    # No override needed unless a different PAM stack is desired.
  };
}
