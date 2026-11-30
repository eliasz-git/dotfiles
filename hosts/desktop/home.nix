{ config, pkgs, lib, zen-browser, ... }:

# Home Manager config for the desktop (user: elias).
# System-level stuff (Steam, Mango package, drivers, TLP/PPD, ssh, avahi,
# bluetooth) lives in configuration.nix — Home Manager has no options for those.
let
  palette = config.tundra.palette;
  selectedEverforest = config.tundra.theme == "everforest-blue";
  wallpaperDir = ../../wallpapers;

  # Every image in the collection is linked into the daemon's directory. The
  # list is read from the directory rather than repeated here, so adding a
  # painting is a matter of dropping the file in. The daemon picks anything
  # with a dash in its name, so wallpaper.jpg stays the default and is never
  # rotated in; every other file takes part in rotation. wallpaper.sh writes
  # wallpaper_backup_*.jpg when replacing the default, and those are skipped:
  # they are the old default, not part of the collection.
  #
  # listToAttrs rather than genAttrs: genAttrs routes names through the attr
  # parser, which treats the dots in ".local/share/..." as attribute
  # separators and loses the directory part.
  wallpaperLinks = lib.listToAttrs (
    map
      (name: {
        name = ".local/share/tundra/wallpapers/${name}";
        value.source = "${wallpaperDir}/${name}";
      })
      (
        lib.filter
          (name: lib.hasSuffix ".jpg" name && !lib.hasPrefix "wallpaper_backup_" name)
          (lib.attrNames (builtins.readDir wallpaperDir))
      )
  );
in {
  imports = [
    ../../modules/shared/shell.nix
    # Packages shared across hosts (KeePassXC, ykman, yubioath-flutter, etc.)
    ../../modules/shared/programs.nix
    # Anki — official upstream binaries via nixpkgs `anki-bin`; the data
    # directory stays user-owned (see the module for the sync story).
    ../../modules/shared/anki.nix
    ../../modules/shared/git.nix
    ../../modules/shared/multiplexer.nix
    ../../modules/shared/fastfetch.nix
    ../../modules/shared/orthodox.nix
    ../../modules/shared/operations.nix
    ../../modules/home/themes.nix
    # iCloud on Linux (icloudpd, rclone, python3/pip + icloud-export venv)
    ../../modules/home/icloud.nix
    # Eastern Orthodox (Xiphos, BibleTime, parish shortcuts)
    ../../modules/home/orthodox.nix
    ../../modules/nixos/mango/monitors.nix
    ../../modules/nixos/mango/input.nix
    ../../modules/nixos/mango/bindings.nix
    ../../modules/nixos/mango/looknfeel.nix
    ../../modules/nixos/mango/autostart.nix
    ../../modules/nixos/mango/toggles.nix
    ../../modules/nixos/mangobar.nix
    ../../modules/nixos/fuzzel.nix
    ../../modules/nixos/mail.nix
    ../../modules/nixos/clipboard.nix
    ../../modules/nixos/screenshot.nix
    ../../modules/nixos/ai-tools.nix
    ../../modules/nixos/launchers.nix
    # Runtime theme engine: the palette catalogue, the colour-fragment applier
    # and the units that keep it current. Imports modules/home/themes.nix itself.
    ../../modules/nixos/theme-runtime.nix
    ../../modules/nixos/gaming-enhanced.nix
  ];

  home.stateVersion = "26.05";

  # Enable theme system
  tundra.enable = true;
  tundra.theme = "everforest-blue";

  # ── WINDOW MANAGER: MANGO ──────────────────────────────────
  wayland.windowManager.mango = {
    enable = true;
    # Mango itself comes from programs.mango in configuration.nix; the mango
    # hm module adds a second copy to the user profile, which is what provides
    # `mmsg`. package is left at the module default for that reason.

    # Configuration is imported from the modular files (monitors/input/
    # bindings/looknfeel/autostart/toggles) plus the two runtime fragments
    # sourced here:
    #
    #   ~/.config/tundra/mango-vrr.conf   the Philips monitor rule, rewritten
    #                                     live by the VRR toggle
    #   ~/.config/tundra/colors/mango.conf the theme colours, written by the
    #                                     theme applier
    #
    # source_optional (not source): a missing fragment must never fail the
    # config, because the colours do not exist until the applier has run and
    # the fragment path must not be required at build time either.
    # bottomPrefixes pushes these lines after every other setting, so the theme
    # fragment's colours are parsed after (and override) the build-time values
    # in looknfeel.nix. The VRR rule does not collide because it names a
    # different monitor than the Acer rule in monitors.nix.
    settings.source_optional = [
      "~/.config/tundra/mango-vrr.conf"
      "~/.config/tundra/colors/mango.conf"
    ];
    bottomPrefixes = [ "source" ];
  };

  # Rotate the painting collection every 15 minutes and hide the background only
  # on a monitor that holds a fullscreen window, so media and games there have no
  # wallpaper behind them while the other displays keep theirs. The daemon runs
  # one swaybg per output and is the sole wallpaper owner for this host. It is
  # exec_once'd by modules/nixos/mango/autostart.nix.

  # Lock screen and idle manager. swayidle is the sole idle manager: it locks
  # the screen at 300s of idleness and on suspend. Both it and wlsunset are user
  # services so the mango-toggle-idle and mango-toggle-nightlight toggles can
  # stop/start them without touching the session.
  home.file = {
    ".local/bin/tundra-wallpaper-daemon".source = ../../scripts/wallpaper-daemon.sh;
    ".local/bin/tundra-wallpaper".source = ../../scripts/wallpaper.sh;
    ".local/bin/tundra-lock".source = ../../scripts/tundra-lock.sh;

    # iCloud on Linux
    ".local/bin/icloud-photos-sync".source = ../../scripts/icloud/icloud-photos-sync;
    ".local/bin/icloud-export".source = ../../scripts/icloud/icloud-export;

    # ── Homelab SSH config ──
    # Connect to minis over Tailscale Magic DNS. Replace <firstname> with
    # actual family usernames when adding more.
    ".ssh/config".text = ''
      Host mini1
        HostName mini1.tailnet.ts.net
        User elias
        Port 22
        StrictHostKeyChecking accept-new

      Host mini2
        HostName mini2.tailnet.ts.net
        User elias
        Port 22
        StrictHostKeyChecking accept-new
    '';

    # Eastern Orthodox
    ".local/bin/orthodox-readings".source = ../../scripts/orthodox/orthodox-readings;
    ".local/bin/dormition".source = ../../scripts/orthodox/dormition;

    # The Philips monitor rule lives here, not in monitors.nix, so the VRR
    # toggle can rewrite its vrr field. home-manager rewrites this file on every
    # rebuild, so it always matches the declared layout.
    ".config/tundra/mango-vrr.conf".text = ''
      # Generated by home.nix. The VRR toggle flips vrr:1 <-> vrr:0 in this file.
      monitor_rule=name:^HDMI-A-1$,width:1920,height:1080,refresh:120,x:1536,y:0,scale:1,primary:1,vrr:0
    '';

    # fuzzel: valid config for fuzzel 1.15.0 (sections are top-level, [colors],
    # [dmenu] — the user's old [launcher]/[color] sections were invalid and
    # blocked fuzzel from launching, including the USB trust popup).
    ".config/fuzzel/fuzzel.ini".text = ''
      width=48
      lines=11
      prompt=❯
      font=JetBrainsMono Nerd Font:size=11

      [colors]
      background=#2d353bff
      text=#d3c6aaff
      prompt=#7fbbb3ff

      [dmenu]
    '';

    # udiskie: detect removable media, but mount nothing until you choose
    # Trust / Untrusted / Cancel from the session-scoped usb-guard popup.
    # The trust decision is made by .local/bin/usb-guard (udevadm monitor +
    # fuzzel) which runs inside your graphical session where fuzzel/dunst work.
    ".config/udiskie/config.yml".text = ''
      program_options:
        automount: false          # never mount without your explicit choice
        notify: true              # notify when a drive appears
        file_manager: thunar      # open mounted dirs in Thunar
        tray: auto
    '';

    # usb-guard: session-scoped watcher that prompts Trust / Untrusted / Cancel
    # when a removable USB is inserted, then mounts it (or not) accordingly.
    # Trusted devices are remembered by UUID in ~/.local/share/usb-guard/trusted
    # so they auto-mount (full access) on re-insert without prompting.
    # Runs in the graphical session so fuzzel and dunst have a display.
    ".local/bin/usb-guard".text = ''
      #!/bin/sh
      # Watch udev for block-device inserts. Each udev event is a block of
      # KEY=VALUE lines; we buffer one event at a time and act when it is a
      # removable USB partition that carries a filesystem.
      STATE_DIR="$HOME/.local/share/usb-guard"
      TRUSTED="$STATE_DIR/trusted"
      mkdir -p "$STATE_DIR"

      is_trusted() {
        [ -f "$TRUSTED" ] && grep -qx "$1" "$TRUSTED"
      }
      remember() {
        printf '%s\n' "$1" >> "$TRUSTED"
      }

      BUF=""
      udevadm monitor --udev --subsystem-match=block --property | while IFS= read -r line; do
        case "$line" in
          KERNEL*|UDEV*)
            # New event: process the previous buffered event, then reset.
            if [ -n "$BUF" ]; then
              ACTION=$(printf '%s' "$BUF" | grep -m1 '^ACTION=' | cut -d= -f2-)
              DEVNAME=$(printf '%s' "$BUF" | grep -m1 '^DEVNAME=' | cut -d= -f2-)
              DEVTYPE=$(printf '%s' "$BUF" | grep -m1 '^DEVTYPE=' | cut -d= -f2-)
              ID_BUS=$(printf '%s' "$BUF" | grep -m1 '^ID_BUS=' | cut -d= -f2-)
              ID_FS_TYPE=$(printf '%s' "$BUF" | grep -m1 '^ID_FS_TYPE=' | cut -d= -f2-)
              ID_FS_LABEL=$(printf '%s' "$BUF" | grep -m1 '^ID_FS_LABEL=' | cut -d= -f2-)
              ID_FS_UUID=$(printf '%s' "$BUF" | grep -m1 '^ID_FS_UUID=' | cut -d= -f2-)
              ID_CDROM_MEDIA_AUDIO=$(printf '%s' "$BUF" | grep -m1 '^ID_CDROM_MEDIA_TRACK_COUNT_AUDIO=' | cut -d= -f2-)

              if { [ "$ACTION" = "add" ] || [ "$ACTION" = "change" ]; } && [ -n "$DEVNAME" ] && [ -n "$ID_FS_TYPE" ] \
                 && { [ "$ID_BUS" = "usb" ] || [ "$DEVTYPE" = "partition" ] || [ "$ID_CDROM" = "1" ]; }; then
                DISPLAY_NAME="$ID_FS_LABEL"
                [ -z "$DISPLAY_NAME" ] && DISPLAY_NAME="$DEVNAME"

                # Already trusted? Auto-mount with full access, no prompt.
                if [ -n "$ID_FS_UUID" ] && is_trusted "$ID_FS_UUID"; then
                  udiskie-mount "$DEVNAME" 2>/dev/null
                  MOUNT_PATH=$(findmnt -n -o TARGET "$DEVNAME" 2>/dev/null)
                  [ -n "$MOUNT_PATH" ] && thunar "$MOUNT_PATH" &
                  dunstify -u normal "USB $DISPLAY_NAME" "Mounted (trusted, full access)" -i drive-removable-media 2>/dev/null || true
                  continue
                fi

                CHOICE=$(printf '%s\n' Trust Untrusted Cancel \
                  | fuzzel --dmenu --prompt "USB inserted: $DISPLAY_NAME  " --width 40 2>/dev/null) || continue
                case "$CHOICE" in
                  Trust)
                    [ -n "$ID_FS_UUID" ] && remember "$ID_FS_UUID"
                    udiskie-mount "$DEVNAME" 2>/dev/null
                    MOUNT_PATH=$(findmnt -n -o TARGET "$DEVNAME" 2>/dev/null)
                    [ -n "$MOUNT_PATH" ] && thunar "$MOUNT_PATH" &
                    dunstify -u normal "USB $DISPLAY_NAME" "Mounted (trusted, full access)" -i drive-removable-media 2>/dev/null || true
                    ;;
                  Untrusted)
                    udiskie-mount -o noexec,nodev,nosuid "$DEVNAME" 2>/dev/null
                    MOUNT_PATH=$(findmnt -n -o TARGET "$DEVNAME" 2>/dev/null)
                    [ -n "$MOUNT_PATH" ] && thunar "$MOUNT_PATH" &
                    dunstify -u low "USB $DISPLAY_NAME" "Mounted untrusted (noexec,nodev,nosuid)" -i drive-removable-media 2>/dev/null || true
                    ;;
                  Cancel|*)
                    dunstify -u normal "USB $DISPLAY_NAME" "Not mounted" 2>/dev/null || true
                    ;;
                esac
              fi

              # ── Audio CD: play flow ──
              if { [ "$ACTION" = "add" ] || [ "$ACTION" = "change" ]; } && [ -n "$DEVNAME" ] && [ -n "$ID_CDROM_MEDIA_AUDIO" ]; then
                DISPLAY_NAME="$ID_FS_LABEL"
                [ -z "$DISPLAY_NAME" ] && DISPLAY_NAME="Audio CD ($DEVNAME)"

                CHOICE=$(printf '%s\n' Play Skip Cancel \
                  | fuzzel --dmenu --prompt "Audio CD: $DISPLAY_NAME  " --width 40 2>/dev/null) || continue
                case "$CHOICE" in
                  Play)
                    mpv "cdda://$DEVNAME" &
                    dunstify -u normal "Audio CD $DISPLAY_NAME" "Playing with mpv" -i media-optical 2>/dev/null || true
                    ;;
                  Skip|*)
                    dunstify -u normal "Audio CD $DISPLAY_NAME" "Not played" 2>/dev/null || true
                    ;;
                esac
              fi
            fi
            BUF="$line"
            ;;
          *)
            BUF="$BUF"$'\n'"$line"
            ;;
        esac
      done
    '';
    ".local/bin/usb-guard".executable = true;
    ".local/bin/usb-guard".force = true;
  } // wallpaperLinks;

  systemd.user.services.swayidle = {
    Unit = {
      Description = "Idle manager (swayidle): lock at 300s";
      After = [ "mango-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.swayidle}/bin/swayidle -w timeout 300 ${config.home.homeDirectory}/.local/bin/tundra-lock before-sleep ${config.home.homeDirectory}/.local/bin/tundra-lock";
    };
    Install.WantedBy = [ "mango-session.target" ];
  };

  systemd.user.services.wlsunset = {
    Unit = {
      Description = "Night light (wlsunset)";
      After = [ "mango-session.target" ];
    };
    Service = {
      # Coordinates approximate America/New_York (see configuration.nix) so the
      # sunset/sunrise transition tracks local time. Toggled by
      # mango-toggle-nightlight.
      ExecStart = "${pkgs.wlsunset}/bin/wlsunset -l 40.71 -L -74.01 -t 3500 -T 6500";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "mango-session.target" ];
  };

  # udiskie user daemon: detects removable media and runs the trust-prompt
  # event hook so nothing mounts until you choose Trust / Untrusted / Cancel.
  systemd.user.services.udiskie = {
    Unit = {
      Description = "udiskie removable-media auto-mounter (untrusted by default)";
      After = [ "dbus.service" ];
    };
    Service = {
      ExecStart = "${pkgs.udiskie}/bin/udiskie --no-tray";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "mango-session.target" ];
  };

  # usb-guard: session-scoped watcher that prompts Trust / Untrusted / Cancel
  # before mounting a removable USB. Runs in the graphical session so fuzzel
  # and dunst have a display. Depends on udiskie for the actual mounting.
  systemd.user.services.usb-guard = {
    Unit = {
      Description = "USB insert guard: prompt before mounting removable media";
      After = [ "graphical-session.target" "udiskie.service" ];
    };
    Service = {
      ExecStart = "${config.home.homeDirectory}/.local/bin/usb-guard";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "mango-session.target" ];
  };

  # ── TERMINAL ───────────────────────────────────────────────
  programs.foot = {
    enable = true;
    settings = {
      main = {
        font = "JetBrainsMono Nerd Font:size=11";
        pad = "12x12";
        # The colour half is a runtime fragment. foot keeps a [colors-dark]
        # section below as the declared default, which is what a terminal shows
        # if it somehow starts before the applier has run.
        include = "~/.config/tundra/colors/foot.ini";
      };
      "colors-dark" = {
        background = lib.removePrefix "#" palette.base;
        foreground = lib.removePrefix "#" palette.text;
        regular0 = lib.removePrefix "#" palette.surface1;
        regular1 = lib.removePrefix "#" palette.red;
        regular2 = lib.removePrefix "#" palette.green;
        regular3 = lib.removePrefix "#" palette.yellow;
        regular4 = lib.removePrefix "#" palette.blue;
        regular5 = lib.removePrefix "#" palette.pink;
        regular6 = lib.removePrefix "#" palette.teal;
        regular7 = lib.removePrefix "#" palette.subtext1;
        bright0 = lib.removePrefix "#" palette.surface2;
        bright1 = lib.removePrefix "#" palette.red;
        bright2 = lib.removePrefix "#" palette.green;
        bright3 = lib.removePrefix "#" palette.yellow;
        bright4 = lib.removePrefix "#" palette.blue;
        bright5 = lib.removePrefix "#" palette.pink;
        bright6 = lib.removePrefix "#" palette.teal;
        bright7 = lib.removePrefix "#" palette.text;
      };
    };
  };

  # ── LAUNCHER: FUZZEL (replaces stale X11 rofi) ────────────────
  # Configured in modules/nixos/fuzzel.nix

  # ── NOTIFICATIONS ──────────────────────────────────────────
  services.dunst = {
    enable = true;
    settings = {
      global = {
        width = 360;
        origin = "top-right";
        offset = "12x12";
        font = "JetBrainsMono Nerd Font 10";
        frame_width = 2;
        frame_color = palette.surface0;
        separator_color = "frame";
        padding = 12;
        horizontal_padding = 12;
        background = palette.base;
        foreground = palette.text;
        # Show notifications on the monitor the mouse is currently on so they
        # appear where you're looking, and stay there for their duration.
        follow = "mouse";
      };
      urgency_low = {
        background = palette.base;
        foreground = palette.subtext0;
        frame_color = palette.surface0;
        timeout = 3;
      };
      urgency_normal = {
        background = palette.base;
        foreground = palette.text;
        frame_color = palette.blue;
        timeout = 5;
      };
      urgency_critical = {
        background = palette.base;
        foreground = palette.text;
        frame_color = palette.red;
        timeout = 0;
      };
    };
  };

    # ── TOP BAR ────────────────────────────────────────────────
    # mangobar: workspaces + window title on the left, clock in the middle,
    # custom media, cpu, memory, network, volume, tray on the right.
    #
    # config.jsonc and style.css both come from modules/nixos/mangobar.nix
    # (imported above). style.css imports the runtime theme fragment as its
    # first statement, so every colour rule lives in the fragment, not here.

  # ── GAME OVERLAY ───────────────────────────────────────────
  programs.mangohud.enable = true;

  # ── CURSOR & GTK ───────────────────────────────────────────
  home.pointerCursor = {
    enable = true;
    name = "Bibata-Modern-Classic";
    package = pkgs.bibata-cursors;
    size = 24;
    x11.enable = true;
  };

  gtk = {
    enable = true;
    theme = {
      name = if selectedEverforest then "Everforest-Dark-BL" else "catppuccin-mocha-blue-standard";
      package = if selectedEverforest then pkgs.everforest-gtk-theme else pkgs.catppuccin-gtk.override {
        variant = "mocha";
        accents = [ "blue" ];
      };
    };
    gtk4.theme = config.gtk.theme; # keep GTK4 apps themed too
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
  };

  xdg.configFile."Kvantum/kvantum.kvconfig".text = ''
    [General]
    theme=${if selectedEverforest then "MateriaEverforestDark" else "catppuccin-mocha-blue"}
  '';
  # The /Games mount is a systemd automount; a GTK bookmark keeps it visible in Thunar.
  xdg.configFile."gtk-3.0/bookmarks".text = ''
    file:///Games Gaming SSD
    smb://mini1.tailnet.ts.net/family/elias Homelab - Elias
    smb://mini1.tailnet.ts.net/family Homelab - Family shares
    smb://mini1.tailnet.ts.net/storage Homelab - Storage (elias only)
  '';

  # ── ORTHODOX / GOARCH LITURGICAL CALENDAR ──
  services.orthodox = {
    enable = true;
    calendar.enable = true;
    calendar.showFasting = true;
    theme.enable = true;
    theme.accentColor = "#D4AF37";
    notifications.enable = true;
    notifications.morningHour = 6;
    notifications.eveningHour = 18;
    notifications.vespersEnable = true;
  };

  # ── APPLE NOTES WEB APP ──
  # Launch Apple Notes (iCloud) as a borderless Chromium web app window.
  xdg.desktopEntries.apple-notes = {
    name = "Apple Notes";
    exec = "${pkgs.chromium}/bin/chromium --app=https://www.icloud.com/notes";
    icon = "notes";
    comment = "Apple Notes Web Application";
    categories = [ "Office" "Utility" ];
  };

  # Aliases defined in modules/shared/shell.nix

  # ── PACKAGES ───────────────────────────────────────────────
  # Steam, gamemode, gamescope, and Proton-GE are enabled system-wide
  # (configuration.nix); they don't belong here.
  # Zen Browser comes from the zen-browser flake input (it isn't in nixpkgs);
  # the binary is `zen-beta`, which is what Super+B launches.
  home.packages = with pkgs; [
    # Apps
    zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
    firefox
    epiphany
    thunderbird
    tor-browser
    # Matrix client (element-desktop) and Discord (unfree, allowed via
    # config.allowUnfree in flake.nix).
    element-desktop
    discord
    signal-desktop
    bitwarden-desktop
    calibre
    gramps
    libreoffice
    docker
    slskd
    brightnessctl
    heroic
    keepassxc
    lazygit
    # tundra-focus-tag reads mmsg's JSON output
    jq
    lutris
    neovim
    helixnotes
    rmpc
    thunar
    # udiskie + this host's trust-prompt script handle removable media:
    # auto-detect USBs but mount nothing until you choose Trust / Untrusted /
    # Cancel from the fuzzel popup (see .local/bin/udiskie-trust-prompt).
    udiskie
    imv
    mpv
    wlogout
    # Desktop utilities
    swaybg wl-clipboard grim slurp playerctl
    swaylock # tundra-lock (lock screen) calls it by name
    pulsemixer pavucontrol
    # figlet draws the screensaver wordmark; gawk animates it. Both are invoked
    # by name from tundra-screensaver, so they have to be on the session PATH
    # that swayidle and the Mango keybindings run with.
    figlet gawk
    # tundra-wallpaper runs `file --mime-type` to pick the extension; without it
    # every file prompts as "may not be an image" and PNG/WebP are saved as .jpg.
    file
    nnn lf
    vim nano htop
    # Clipboard
    cliphist
    (if selectedEverforest then materia-everforest-kvantum else catppuccin-kvantum.override {
      variant = "mocha";
      accent = "blue";
    })
    # Screenshot/recording
    swappy wf-recorder
    # Recording & editing
    kooha
    gpu-screen-recorder
    gpu-screen-recorder-gtk
    losslesscut
    obs-studio
    # Wayland screen picker for OBS PipeWire capture
    bemenu
    # Webcam & mic quality
    webcamoid
    easyeffects
    v4l-utils
    # Needed by modules/shared/shell.nix (aliases + init hook)
    eza pay-respects
    # AI tools (also in ai-tools.nix)
    # opencode, antigravity-cli and copilot-cli ship no .desktop file; they get
    # launcher entries from modules/nixos/launchers.nix.

    # ── Sennheiser MOMENTUM 4 control ──
    # momentum-anc: GTK4/libadwaita app for ANC/transparency/EQ/battery over
    # Bluetooth (GAIA v3 RFCOMM channel 15). Builds from source since it is not
    # yet in nixpkgs. Pair the headset in Bluetooth settings first; the app
    # connects to the first paired device whose alias starts with "MOMENTUM".
    (pkgs.stdenv.mkDerivation {
      pname = "momentum-anc";
      version = "0.1.0";
      src = pkgs.fetchFromGitHub {
        owner = "skurtz97";
        repo = "momentum-anc";
        rev = "main";
        sha256 = "0000000000000000000000000000000000000000000000000000";
      };
      nativeBuildInputs = [ pkgs.meson pkgs.ninja pkgs.pkg-config ];
      buildInputs = [ pkgs.gtk4 pkgs.libadwaita pkgs.bluez-libs ];
      mesonFlags = [ "-Dtests=false" ];
      dontUseQtConfigure = true;
      configurePhase = ''
        meson setup build --prefix=$out ${concatStringsSep " " mesonFlags}
      '';
      buildPhase = ''
        meson compile -C build
      '';
      installPhase = ''
        meson install -C build
      '';
    })
    # Note: run `nix flake update` then `nix-prefetch-url` to set the real
    # sha256 after the first build attempt. The head-of-main build is a
    # placeholder; pin to a specific commit once momentum-anc has releases.
  ];
}
