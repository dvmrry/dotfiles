# lm01's user side: river's init, Ghostty, and the 1Password SSH agent.
#
# Keys are laid out to feel like the Macs:
# - Alt and Super are swapped, so the key beside the space bar is Super, where
#   Cmd sits on a Mac; the T480's Fn Ctrl Win Alt row then reads like the Mac's
#   fn ctrl opt cmd. Caps Lock is a second Super.
# - Super is left to apps (Super+C/V copy and paste in Ghostty, as Cmd does);
#   river uses Ctrl+Alt, jjang's mouse modifier (Ctrl+Opt). H/J/K/L act as on
#   jjang's layer: focus, Shift swaps.
# - Super+Space opens the launcher, Ctrl+Space switches to Hangul, Ctrl+Super+Q
#   locks, Super+Shift+3/4 take screenshots, as on macOS.
# - Scrolling is "natural" (content follows the fingers) on the touchpad and on
#   the TrackPoint's middle-button scroll.
{ pkgs, lib, ... }:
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
in
{
  home.packages = [ shot ];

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

  xdg.configFile."river/init" = {
    executable = true;
    text = ''
      #!/bin/sh
      # river-classic init (hosts/lm01/home.nix). Ctrl+Alt is the window manager's key.
      m=Control+Alt

      # Keyboard: Mac-like modifier row, Caps Lock as Super, macOS repeat speed
      # (KeyRepeat 2 / InitialKeyRepeat 15 = 33/s after 225 ms)
      riverctl keyboard-layout -options "caps:super,altwin:swap_alt_win" us
      riverctl set-repeat 33 225

      # Pointers: natural scrolling everywhere; tap-to-click and two-finger
      # scroll on the touchpad; no touchpad while typing
      riverctl input 'pointer-*' natural-scroll enabled
      riverctl input 'pointer-*' disable-while-typing enabled
      riverctl input 'pointer-*Synaptics*' tap enabled
      riverctl input 'pointer-*Synaptics*' scroll-method two-finger
      riverctl input 'pointer-*TrackPoint*' scroll-method button
      riverctl input 'pointer-*TrackPoint*' scroll-button BTN_MIDDLE

      # Windows (as jjang's layer: H/J/K/L focus, Shift swaps)
      for pair in h:left j:down k:up l:right Left:left Down:down Up:up Right:right; do
        key=''${pair%%:*} dir=''${pair#*:}
        riverctl map normal $m $key focus-view $dir
        riverctl map normal $m+Shift $key swap $dir
      done
      riverctl map normal $m Return spawn ghostty
      riverctl map normal $m Z zoom
      riverctl map normal $m F toggle-float
      riverctl map normal $m M toggle-fullscreen
      riverctl map normal Super Q close
      riverctl map normal $m+Shift E exit
      riverctl map-pointer normal $m BTN_LEFT move-view
      riverctl map-pointer normal $m BTN_RIGHT resize-view

      # Tags 1-9 (like Ctrl+1..9 for Spaces); Shift sends the window there
      for i in 1 2 3 4 5 6 7 8 9; do
        tags=$((1 << (i - 1)))
        riverctl map normal $m $i set-focused-tags $tags
        riverctl map normal $m+Shift $i set-view-tags $tags
      done
      riverctl map normal $m 0 set-focused-tags $(((1 << 32) - 1))

      # macOS shortcuts
      riverctl map normal Super Space spawn fuzzel
      riverctl map normal Control+Super Q spawn 'waylock -fork-on-lock'
      riverctl map normal Super+Shift 3 spawn 'shot'
      riverctl map normal Super+Shift 4 spawn 'shot region'

      # Volume, mic, brightness keys (also on the lock screen)
      for mode in normal locked; do
        riverctl map -repeat $mode None XF86AudioRaiseVolume spawn 'wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+'
        riverctl map -repeat $mode None XF86AudioLowerVolume spawn 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-'
        riverctl map $mode None XF86AudioMute spawn 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle'
        riverctl map $mode None XF86AudioMicMute spawn 'wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle'
        riverctl map -repeat $mode None XF86MonBrightnessUp spawn 'brightnessctl set 5%+'
        riverctl map -repeat $mode None XF86MonBrightnessDown spawn 'brightnessctl set 5%-'
      done

      # Look: jjang's 24 px gaps
      riverctl background-color 0x1a1b26
      riverctl border-color-focused 0x7aa2f7
      riverctl border-color-unfocused 0x292e42
      riverctl border-width 2
      riverctl focus-follows-cursor disabled
      riverctl set-cursor-warp disabled

      # Session: portals and the IME need the Wayland env in D-Bus; then the
      # input method, 1Password (SSH agent), idle locking, the layout
      dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE
      riverctl spawn 'fcitx5 -d --replace'
      riverctl spawn '1password --silent'
      riverctl spawn "swayidle -w \
        timeout 300 'waylock -fork-on-lock' \
        timeout 600 'wlopm --off \*' resume 'wlopm --on \*' \
        before-sleep 'waylock -fork-on-lock'"
      riverctl default-layout rivertile
      exec rivertile -view-padding 12 -outer-padding 12
    '';
  };
}
