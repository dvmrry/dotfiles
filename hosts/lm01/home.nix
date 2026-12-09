# lm01's user side: Hyprland and facet (./hyprland-home.nix, ./facet-home.nix),
# Ghostty, the 1Password SSH agent and the daily apps. Laid out to feel like
# Dave's Macs (cm02: jjang + Cmd): the keyboard is remapped by kanata
# (./keyboard.nix), Cmd+key acts as on a Mac, hold Tab or Caps Lock for the
# window layer.
{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  # Super+Shift+3: whole screen; Super+Shift+4: a region. Saved and copied.
  shot = pkgs.writeShellScriptBin "shot" ''
    dir="$HOME/Pictures/Screenshots"
    mkdir -p "$dir"
    f="$dir/$(date +%F_%H-%M-%S).png"
    if [ "$1" = region ]; then
      region=$(${pkgs.slurp}/bin/slurp) || exit 0
      ${pkgs.grim}/bin/grim -g "$region" "$f"
    else
      ${pkgs.grim}/bin/grim "$f"
    fi
    ${pkgs.wl-clipboard}/bin/wl-copy < "$f"
    ${pkgs.libnotify}/bin/notify-send -t 2000 "Screenshot" "$f" || true
  '';

  # Tells kanata which base layer to use: `term` while Ghostty has focus
  # (Cmd stays Super), `gui` otherwise (Cmd+key is Ctrl+key). Hyprland's
  # exec-once starts it.
  keymode = pkgs.writeShellScriptBin "lm01-keymode" ''
    last=
    # One line per focus change: the active app's id (Hyprland's event socket)
    events() {
      ${pkgs.socat}/bin/socat -U - "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock" |
        while read -r line; do
          case $line in "activewindow>>"*) app=''${line#activewindow>>}; echo "''${app%%,*}" ;; esac
        done
    }
    is_term() { [ "$1" = com.mitchellh.ghostty ]; }
    events | while read -r app; do
      if is_term "$app"; then mode=term; else mode=gui; fi
      [ "$mode" = "$last" ] && continue
      printf '{"ChangeLayer":{"new":"%s"}}\n' "$mode" > /dev/tcp/127.0.0.1/7070 && last=$mode
    done
  '';

  # cm02's osrs (scripts/), with the nixpkgs RuneLite instead of the Mac app
  osrs = pkgs.writeShellScriptBin "osrs" ''
    export RUNELITE=${pkgs.runelite}/bin/runelite
    exec ${pkgs.bash}/bin/bash ${../../scripts/osrs} "$@"
  '';

  # facet's palette (github.com/dvmrry/facet, shell/theme/palette.json): the
  # one source for the shell and everything around it.
  # Black, bone and one red; `line` (bone a third of the way to black) for
  # window borders.
  palette = inputs.facet.lib.palette;
  # "#0e0e0d" -> "rgb(0e0e0d)" / "0e0e0d" for the configs that want it so
  rgb = c: "rgb(${lib.removePrefix "#" c})";
  hex = lib.removePrefix "#";
in
{
  imports = [
    ./hyprland-home.nix
    ./shells-home.nix
    ./facet-home.nix
    ./medina-tools-home.nix
  ];

  # Daily apps from cm02 that have Linux builds (Claude.app has none)
  home.packages = [
    shot
    keymode
    pkgs.obsidian # notes (~/vault on cm02, its own git repo)
    pkgs.runelite # OSRS; `osrs` starts it logged in (Jagex session from 1Password)
    osrs
    # Game streaming from gm01, from punktfunk's flake and cache (see ./desktop.nix)
    inputs.punktfunk.packages.${pkgs.stdenv.hostPlatform.system}.punktfunk-client
  ];

  # 1Password's SSH agent, the same keys as on the Macs (base.nix sets the macOS
  # socket on Darwin only)
  programs.ssh.settings."*".IdentityAgent = "~/.1password/agent.sock";

  # Ghostty with the Macs' settings (base.nix), plus Cmd-style keys on Super.
  # The quick terminal and global keys are macOS-only, so their keybind is
  # replaced here.
  programs.ghostty = {
    enable = lib.mkForce true;
    package = lib.mkForce pkgs.ghostty;
    # facet's palette here; the Macs keep base.nix's theme
    settings.theme = lib.mkForce "facet";
    themes.facet = {
      background = hex palette.bg;
      foreground = hex palette.text;
      cursor-color = hex palette.text;
      selection-background = hex palette.hair;
      selection-foreground = hex palette.text;
      palette = lib.imap0 (i: name: "${toString i}=${palette.ansi.${name}}") [
        "black"
        "red"
        "green"
        "yellow"
        "blue"
        "magenta"
        "cyan"
        "white"
        "bright_black"
        "bright_red"
        "bright_green"
        "bright_yellow"
        "bright_blue"
        "bright_magenta"
        "bright_cyan"
        "bright_white"
      ];
    };
    settings.keybind = lib.mkForce [
      "super+c=copy_to_clipboard"
      "super+v=paste_from_clipboard"
      "super+t=new_tab"
      "super+n=new_window"
      "super+w=close_surface"
      "super+equal=increase_font_size:1"
      "super+minus=decrease_font_size:1"
      "super+zero=reset_font_size"
      "super+shift+left_bracket=previous_tab"
      "super+shift+right_bracket=next_tab"
    ];
  };

  # Dark, as AppleInterfaceStyle = Dark on the Macs: GTK apps, and Firefox and
  # Electron apps through the portal's color-scheme
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
    accent-color = "slate"; # libadwaita's grey: nothing blue against bone
  };

  # The pointer: facet's own cursors (the Viewfinder set, picked by Dave
  # 2026-12-06), for GTK, Xwayland and Hyprland. hyprcursor.enable puts the
  # theme in Hyprland's own environment, which every app started from it
  # inherits: without it apps fell back to their toolkit's default cursor.
  home.pointerCursor = {
    package = inputs.facet.packages.${pkgs.stdenv.hostPlatform.system}.cursors;
    name = "facet";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
    hyprcursor.enable = true;
  };

  # The lock screen (Ctrl+Cmd+Q, idle, sleep): the time and date over the
  # desktop colour, and a password field. The fingerprint works at the same
  # time (hyprlock asks fprintd itself), so a touch unlocks without typing.
  programs.hyprlock = {
    enable = true;
    package = null; # the system's (programs.hyprlock in ./desktop.nix)
    settings = {
      general = {
        hide_cursor = true;
        ignore_empty_input = true;
      };
      auth.fingerprint = {
        enabled = true;
        ready_message = "Touch the sensor or type your password";
        present_message = "Reading...";
      };
      # facet's fallback lock (when facet isn't running): its palette and type
      background = [ { color = rgb palette.bg; } ];
      label = [
        {
          text = "cmd[update:1000] date +%H:%M";
          font_family = "Newsreader Light";
          font_size = 72;
          color = rgb palette.text;
          position = "0, 140";
          halign = "center";
          valign = "center";
        }
        {
          text = ''cmd[update:60000] date "+%A %-d %B"'';
          font_family = "Newsreader Italic";
          font_size = 18;
          color = rgb palette.subtext;
          position = "0, 70";
          halign = "center";
          valign = "center";
        }
        {
          # fingerprint status ("Touch the sensor...", or why it failed)
          text = "$FPRINTPROMPT";
          font_family = "Departure Mono";
          font_size = 12;
          color = rgb palette.muted;
          position = "0, -70";
          halign = "center";
          valign = "center";
        }
      ];
      input-field = [
        {
          size = "260, 40";
          outline_thickness = 1;
          rounding = 0;
          outer_color = rgb palette.hair;
          inner_color = rgb palette.bg;
          font_color = rgb palette.text;
          check_color = rgb palette.line;
          fail_color = rgb palette.red;
          fail_text = "$FAIL";
          placeholder_text = "Password";
          dots_center = true;
          fade_on_empty = false;
          position = "0, -20";
          halign = "center";
          valign = "center";
        }
      ];
    };
  };

  # GTK3's own dark switch, for GTK apps that don't ask the portal
  # Links open in Firefox. Nothing said so before, and DankMaterialShell's
  # DMS's dms-open.desktop (from the shell trials, since removed) also claimed
  # http(s), so links went to DMS's browser picker and died whenever DMS
  # wasn't the running shell (Dave 2026-12-06: links from facet's Ask didn't
  # open)
  xdg.mimeApps = {
    enable = true;
    defaultApplications = lib.genAttrs [
      "text/html"
      "application/xhtml+xml"
      "x-scheme-handler/http"
      "x-scheme-handler/https"
      "x-scheme-handler/about"
      "x-scheme-handler/unknown"
    ] (_: "firefox.desktop");
  };

  xdg.configFile."gtk-3.0/settings.ini".text = ''
    [Settings]
    gtk-application-prefer-dark-theme=1
  '';

  # No GTK title bars: GTK draws its own and a tiled window doesn't need one
  # (hyprbars draws facet's). Only the plain default title bar goes; apps that
  # put buttons in their header (file pickers) keep it.
  xdg.configFile."gtk-3.0/gtk.css".text = ''
    headerbar.default-decoration {
      margin-bottom: 50px;
      margin-top: -100px;
    }
    window.csd,
    window.csd decoration {
      box-shadow: none;
    }
  '';
}
