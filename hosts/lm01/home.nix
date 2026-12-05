# lm01's user side: river's init, the bar, Ghostty, and the 1Password SSH agent.
#
# Laid out to feel like Dave's Macs (cm02: jjang, hidden menu bar and Dock):
# - The keyboard is remapped by kanata (./keyboard.nix): the key beside the
#   space bar is Cmd, and Cmd+key acts as on a Mac in every app.
# - Hold Tab or Caps Lock for the window layer, as jjang's hold-Tab layer:
#   H/J/K/L focus, Shift swaps, Opt resizes, Cmd throws to another display,
#   1-9 switch tags (Shift sends the window), the mouse moves and resizes.
#   The bar shows only while the layer is held, as the hidden menu bar does
#   on hover.
# - Binary tiling (river-bsp-layout) with jjang's 24 px gaps.
# - Ctrl+Alt (jjang's Ctrl+Opt) works too, with the mouse and, on a keyboard
#   kanata doesn't remap (the HHKB), with the same keys as the layer.
# - Cmd+Space opens the launcher (Vicinae), Ctrl+Space switches to Hangul, Cmd+Tab and
#   Cmd+` cycle windows, Ctrl+Cmd+Q locks, Cmd+Shift+3/4 take screenshots.
# - Scrolling is "natural" on the touchpad and the TrackPoint.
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

  # The bar: waybar starts hidden and SIGUSR1 toggles it, so this keeps the
  # state and turns show/hide into toggles. river runs it on F23/F19, which
  # kanata taps when the layer key goes down and up.
  bar = pkgs.writeShellScriptBin "lm01-bar" ''
    dir=''${XDG_RUNTIME_DIR:?}/lm01-bar
    mkdir -p "$dir"
    if [ "$1" = start ]; then
      rm -f "$dir/visible"
      echo $$ > "$dir/pid"
      exec ${pkgs.waybar}/bin/waybar
    fi
    exec 9>"$dir/lock"
    ${pkgs.util-linux}/bin/flock 9
    pid=$(cat "$dir/pid" 2>/dev/null) || exit 0
    case $1 in
      show) [ -e "$dir/visible" ] || { kill -USR1 "$pid" && touch "$dir/visible"; } ;;
      hide) [ -e "$dir/visible" ] && { kill -USR1 "$pid"; rm -f "$dir/visible"; } ;;
    esac
    exit 0
  '';

  # Tells kanata which base layer to use: `term` while Ghostty has focus
  # (Cmd stays Super), `gui` otherwise (Cmd+key is Ctrl+key). ristate prints a
  # line whenever the focused view or its title changes; wlrctl then asks
  # which app is active.
  keymode = pkgs.writeShellScriptBin "lm01-keymode" ''
    last=
    ${pkgs.ristate}/bin/ristate --title | while read -r _; do
      if ${pkgs.wlrctl}/bin/wlrctl toplevel find state:active app_id:com.mitchellh.ghostty; then
        mode=term
      else
        mode=gui
      fi
      [ "$mode" = "$last" ] && continue
      printf '{"ChangeLayer":{"new":"%s"}}\n' "$mode" > /dev/tcp/127.0.0.1/7070 && last=$mode
    done
  '';

  # cm02's osrs (scripts/), with the nixpkgs RuneLite instead of the Mac app
  osrs = pkgs.writeShellScriptBin "osrs" ''
    export RUNELITE=${pkgs.runelite}/bin/runelite
    exec ${pkgs.bash}/bin/bash ${../../scripts/osrs} "$@"
  '';

  # TokyoNight-ish, as the borders below
  colors = {
    bg = "#1a1b26";
    fg = "#c0caf5";
    dim = "#565f89";
    accent = "#7aa2f7";
    warn = "#e0af68";
    crit = "#f7768e";
  };
in
{
  # Daily apps from cm02 that have Linux builds (Claude.app has none)
  home.packages = [
    shot
    bar
    keymode
    pkgs.poweralertd # low-battery notifications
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
      background = [ { color = "rgb(1a1b26)"; } ];
      label = [
        {
          text = "cmd[update:1000] date +%H:%M";
          font_family = "Noto Sans Light";
          font_size = 72;
          color = "rgb(c0caf5)";
          position = "0, 140";
          halign = "center";
          valign = "center";
        }
        {
          text = ''cmd[update:60000] date "+%A %-d %B"'';
          font_family = "Noto Sans";
          font_size = 18;
          color = "rgb(565f89)";
          position = "0, 70";
          halign = "center";
          valign = "center";
        }
        {
          # fingerprint status ("Touch the sensor...", or why it failed)
          text = "$FPRINTPROMPT";
          font_family = "Noto Sans";
          font_size = 13;
          color = "rgb(565f89)";
          position = "0, -70";
          halign = "center";
          valign = "center";
        }
      ];
      input-field = [
        {
          size = "260, 40";
          outline_thickness = 1;
          rounding = 8;
          outer_color = "rgb(565f89)";
          inner_color = "rgba(c0caf514)";
          font_color = "rgb(c0caf5)";
          check_color = "rgb(7aa2f7)";
          fail_color = "rgb(f7768e)";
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
  xdg.configFile."gtk-3.0/settings.ini".text = ''
    [Settings]
    gtk-application-prefer-dark-theme=1
  '';

  # No GTK title bars: GTK draws its own (river can't turn them off) and a tiled
  # window doesn't need one. Only the plain default title bar goes; apps that
  # put buttons in their header (file pickers) keep it. From the river wiki.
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

  # The launcher (Cmd+Space): Vicinae, Raycast-like (apps, clipboard history,
  # files, calculator, extensions). A layer-shell overlay, started with the
  # graphical session (river-session.target in ./desktop.nix).
  programs.vicinae = {
    enable = true;
    systemd.enable = true;
    settings = {
      # Its input helper watches and injects keystrokes (paste into the
      # active window, snippets); without it, results are copied instead
      input_server.enabled = false;
      tray.enabled = false; # the bar has no tray
      telemetry.system_info = false;
      # Raycast: closes when you click away, starts fresh each time
      close_on_focus_loss = true;
      pop_to_root_on_close = true;
      launcher_window.layer_shell.keyboard_interactivity = "on_demand";
      theme.dark.name = "tokyonight";
    };
    themes.tokyonight = {
      meta = {
        version = 1;
        name = "Tokyo Night";
        description = "lm01's colours (the bar, borders, lock screen)";
        variant = "dark";
        inherits = "vicinae-dark";
      };
      colors = {
        core = {
          background = colors.bg;
          foreground = colors.fg;
          secondary_background = "#16161e";
          border = "#292e42";
          inherit (colors) accent;
        };
        accents = {
          blue = colors.accent;
          green = "#9ece6a";
          magenta = "#bb9af7";
          orange = "#ff9e64";
          purple = "#9d7cd8";
          red = colors.crit;
          yellow = colors.warn;
          cyan = "#7dcfff";
        };
      };
    };
  };

  # Notifications (screenshots, poweralertd's battery warnings)
  services.mako = {
    enable = true;
    settings = {
      font = "Noto Sans 11";
      background-color = colors.bg;
      text-color = colors.fg;
      border-color = colors.accent;
      border-radius = 8;
      default-timeout = 5000;
      anchor = "top-right";
      margin = "24";
    };
  };

  # The bar, shown only while the window layer is held (lm01-bar). It sits in
  # the 24 px top gap the layout leaves (1 + 22 + 1), so showing it neither
  # moves nor covers the windows.
  programs.waybar = {
    enable = true;
    settings.main = {
      layer = "overlay";
      exclusive = false;
      start_hidden = true;
      position = "top";
      height = 22;
      margin = "1 24 0 24";
      modules-left = [ "river/tags" ];
      modules-center = [ "clock" ];
      modules-right = [
        "custom/ime"
        "network"
        "wireplumber"
        "upower"
      ];
      "river/tags".hide-vacant = true;
      clock = {
        format = "{:%a %d %b  %H:%M}";
        tooltip = false;
      };
      "custom/ime" = {
        exec = ''[ "$(${pkgs.fcitx5}/bin/fcitx5-remote -n)" = hangul ] && echo 한 || echo A'';
        interval = 2;
        tooltip = false;
      };
      network = {
        format-wifi = "{essid}";
        format-ethernet = "wired";
        format-disconnected = "offline";
        tooltip = false;
      };
      wireplumber = {
        format = "vol {volume}%";
        format-muted = "muted";
        tooltip = false;
      };
      # Both batteries together, as one figure (UPower's display device)
      upower = {
        format = "{percentage}";
        show-icon = false;
        tooltip = false;
      };
    };
    style = ''
      * {
        font-family: "Noto Sans", "FiraCode Nerd Font";
        font-size: 12px;
        min-height: 0;
        border: none;
        border-radius: 0;
      }
      window#waybar {
        background: alpha(${colors.bg}, 0.94);
        color: ${colors.fg};
        border-radius: 6px;
      }
      #tags button {
        padding: 0 8px;
        color: ${colors.dim};
      }
      #tags button.occupied { color: ${colors.fg}; }
      #tags button.focused { color: ${colors.accent}; }
      #tags button.urgent { color: ${colors.crit}; }
      #clock, #custom-ime, #network, #wireplumber, #upower { padding: 0 10px; }
      #network.disconnected, #wireplumber.muted { color: ${colors.dim}; }
    '';
  };

  xdg.configFile."river/init" = {
    executable = true;
    text = ''
      #!/bin/sh
      # river-classic init (hosts/lm01/home.nix). The window layer is the `wm`
      # mode, held with Tab or Caps Lock (kanata, ./keyboard.nix).
      m=Control+Alt

      # Keyboard: kanata remaps the built-in keyboard, so plain us here.
      # macOS repeat speed (KeyRepeat 2 / InitialKeyRepeat 15 = 33/s after 225 ms)
      riverctl keyboard-layout us
      riverctl set-repeat 33 225

      # Pointers: natural scrolling everywhere; tap-to-click and two-finger
      # scroll on the touchpad; no touchpad while typing
      riverctl input 'pointer-*' natural-scroll enabled
      riverctl input 'pointer-*' disable-while-typing enabled
      riverctl input '*Synaptics*' tap enabled
      riverctl input '*Synaptics*' scroll-method two-finger
      riverctl input '*TrackPoint*' scroll-method button
      riverctl input '*TrackPoint*' scroll-button BTN_MIDDLE

      # The window layer: kanata holds F24 while Tab or Caps Lock is held
      riverctl declare-mode wm
      riverctl map normal None F24 enter-mode wm
      riverctl map -release wm None F24 enter-mode normal
      for mode in normal wm; do
        riverctl map $mode None F23 spawn 'lm01-bar show'
        riverctl map $mode None F19 spawn 'lm01-bar hide'
      done

      # Layer keys, without a modifier in `wm` and with Ctrl+Alt anywhere
      # (keyboards kanata doesn't remap). As jjang: H/J/K/L focus, Shift swaps,
      # Opt (Alt) resizes, Cmd (Super) throws to another display.
      layer() { # layer <mods> <key> <command...>
        mods=$1 key=$2; shift 2
        riverctl map wm "$mods" "$key" "$@"
        case $mods in None) mods=$m ;; *) mods=$m+$mods ;; esac
        riverctl map normal "$mods" "$key" "$@"
      }
      for pair in h:left j:down k:up l:right Left:left Down:down Up:up Right:right; do
        key=''${pair%%:*} dir=''${pair#*:}
        layer None $key focus-view $dir
        layer Shift $key swap $dir
        layer Super $key send-to-output $dir
      done
      for pair in h:--dec-vsplit l:--inc-vsplit k:--dec-hsplit j:--inc-hsplit; do
        key=''${pair%%:*} cmd=''${pair#*:}
        riverctl map -repeat wm Alt $key send-layout-cmd bsp-layout "$cmd 0.05"
      done
      layer None Return spawn ghostty
      layer None Z zoom
      layer None F toggle-float
      layer None M toggle-fullscreen
      layer None Q close
      riverctl map normal $m+Shift E exit
      for i in 1 2 3 4 5 6 7 8 9; do
        tags=$((1 << (i - 1)))
        layer None $i set-focused-tags $tags
        layer Shift $i set-view-tags $tags
      done
      layer None 0 set-focused-tags $(((1 << 32) - 1))
      # The mouse: drag to move, right-drag to resize (Ctrl+Opt, as jjang)
      for mode in normal wm; do
        case $mode in wm) mods=None ;; *) mods=$m ;; esac
        riverctl map-pointer $mode $mods BTN_LEFT move-view
        riverctl map-pointer $mode $mods BTN_RIGHT resize-view
      done

      # Cmd shortcuts (kanata sends Super for these, Ctrl for the rest)
      riverctl map normal Super Space spawn 'vicinae toggle'
      riverctl map normal Super Q close
      riverctl map normal Super Tab focus-view next
      riverctl map normal Super grave focus-view previous
      riverctl map normal Control+Super Q spawn 'loginctl lock-session'
      riverctl map normal Super+Shift 3 spawn 'shot'
      riverctl map normal Super+Shift 4 spawn 'shot region'

      # Volume, mic, brightness keys (also on the lock screen)
      for mode in normal wm locked; do
        riverctl map -repeat $mode None XF86AudioRaiseVolume spawn 'wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+'
        riverctl map -repeat $mode None XF86AudioLowerVolume spawn 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-'
        riverctl map $mode None XF86AudioMute spawn 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle'
        riverctl map $mode None XF86AudioMicMute spawn 'wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle'
        riverctl map -repeat $mode None XF86MonBrightnessUp spawn 'brightnessctl set 5%+'
        riverctl map -repeat $mode None XF86MonBrightnessDown spawn 'brightnessctl set 5%-'
      done

      # Look
      riverctl background-color 0x1a1b26
      riverctl border-color-focused 0x7aa2f7
      riverctl border-color-unfocused 0x292e42
      riverctl border-width 2
      # Dialogs that shouldn't tile: the polkit prompt (1Password, admin)
      riverctl rule-add -app-id '*polkit*' float
      riverctl focus-follows-cursor disabled
      riverctl set-cursor-warp disabled

      # Session: portals and the IME need the Wayland env in D-Bus, and the
      # portal needs graphical-session.target (river-session.target); then the
      # input method, 1Password (SSH agent), the bar, notifications, battery
      # warnings, kanata's layer switch, the polkit agent (1Password's unlock,
      # admin prompts: password or finger), idle locking, the layout
      dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE
      systemctl --user start river-session.target
      # The keyring (Secret Service) before 1Password asks for it. Its blank-
      # password "Default keyring" was made once through GNOME Keyring's own
      # prompt and lives in ~/.local/share/keyrings, not here.
      gnome-keyring-daemon --start --components=secrets >/dev/null
      riverctl spawn 'fcitx5 -d --replace'
      riverctl spawn '1password --silent'
      riverctl spawn 'lm01-bar start'
      riverctl spawn mako
      riverctl spawn poweralertd
      riverctl spawn lm01-keymode
      riverctl spawn ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1
      # Locking goes through logind (loginctl lock-session), so swayidle runs
      # hyprlock in one place and never starts a second one
      riverctl spawn "swayidle -w \
        timeout 300 'loginctl lock-session' \
        timeout 600 'wlopm --off \*' resume 'wlopm --on \*' \
        lock 'pgrep -x hyprlock || hyprlock &' \
        before-sleep 'loginctl lock-session; sleep 1'"
      riverctl default-layout bsp-layout
      exec river-bsp-layout --inner-gap 12 --outer-gap 24
    '';
  };
}
