# The Hyprland session's keys and look (./hyprland.nix; facet is its shell):
# - Hold Tab or Caps Lock (kanata's F24, ./keyboard.nix) for the `wm` submap:
#   H/J/K/L focus, Shift swaps, Alt (Opt) resizes, Cmd (Super) moves to another
#   output, Ctrl preselects the next split (jjang's preselect), 1-9 switch
#   workspaces (Shift sends the window), Return opens Ghostty, Q closes, F
#   floats, M fullscreens, S flips the split, the mouse moves and resizes.
#   Releasing the key leaves it (kanata taps F19). On other keyboards Ctrl+Alt
#   does the same, except preselect and resize.
# - Dwindle (binary) tiling, 24 px gaps, three-finger swipe between workspaces.
# - Cmd shortcuts as on the Macs: Cmd+Space Ask, Cmd+Q close, Cmd+Tab facet's
#   switcher, Ctrl+Cmd+Q locks, Cmd+Shift+3/4 screenshots, Cmd+Shift+5 capture.
# - Aqua touches: title bars with traffic lights (hyprbars: close, minimise to
#   a hidden workspace, zoom; double-click zooms), Mission Control (facet's
#   overview: three-finger swipe up or Ctrl+Up, as on macOS),
#   shadows and short pop-in animations.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  # facet's palette (shell/theme/palette.json in the facet repo)
  palette = inputs.facet.lib.palette;
  rgb = c: "rgb(${lib.removePrefix "#" c})";
  m = "CTRL ALT";
  dirs = {
    h = "l";
    j = "d";
    k = "u";
    l = "r";
    left = "l";
    down = "d";
    up = "u";
    right = "r";
  };
  resize = {
    h = "-40 0";
    j = "0 40";
    k = "0 -40";
    l = "40 0";
  };
  # The layer's keys, as "MODS, key, dispatcher, arg" without the mods prefix
  layerKeys =
    lib.concatLists (
      lib.mapAttrsToList (key: d: [
        ", ${key}, movefocus, ${d}"
        "SHIFT, ${key}, swapwindow, ${d}"
        "SUPER, ${key}, movewindow, mon:${d}"
        "CTRL, ${key}, layoutmsg, preselect ${d}"
      ]) dirs
    )
    ++ lib.concatMap (i: [
      ", ${i}, workspace, ${i}"
      "SHIFT, ${i}, movetoworkspacesilent, ${i}"
    ]) (map toString (lib.range 1 9))
    ++ [
      ", Return, exec, ghostty"
      ", Q, killactive,"
      ", F, togglefloating,"
      ", M, fullscreen,"
      ", S, layoutmsg, togglesplit"
    ];
  resizeKeys = lib.mapAttrsToList (key: v: "ALT, ${key}, resizeactive, ${v}") resize;
  # ", key, ..." -> "CTRL ALT, key, ..."; "SHIFT, key, ..." -> "CTRL ALT SHIFT, key, ..."
  withM =
    b:
    let
      mods = lib.head (lib.splitString "," b);
      rest = lib.removePrefix mods b;
    in
    "${m}${lib.optionalString (mods != "") " ${mods}"}${rest}";
  # Ctrl+Alt+key: the layer's keys that don't add Ctrl or Alt themselves
  # (preselect and resize would collapse onto Ctrl+Alt+key)
  fallbackKeys = lib.filter (
    b:
    let
      mods = lib.head (lib.splitString "," b);
    in
    !(lib.hasInfix "CTRL" mods || lib.hasInfix "ALT" mods)
  ) layerKeys;
  # kanata's other layer key taps (F23 on press; F19 on release also leaves
  # the wm submap), swallowed
  quiet = [
    ", F23, exec, true"
    ", F19, exec, true"
  ];
in
{
  # 1Password as a service rather than exec-once: its tray icon registers only
  # if a tray host (the shell's StatusNotifierWatcher) already exists when it
  # starts, so it waits for one (up to 30 s) instead of racing the shell
  systemd.user.services."1password" = {
    Unit = {
      Description = "1Password, in the shell's tray";
      PartOf = [ "hyprland-session.target" ];
      After = [ "hyprland-session.target" ];
    };
    Service = {
      ExecStartPre = "-${pkgs.glib.bin}/bin/gdbus wait --session --timeout 30 org.kde.StatusNotifierWatcher";
      ExecStart = "/run/current-system/sw/bin/1password --silent";
      Slice = "app.slice";
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };

  wayland.windowManager.hyprland = {
    enable = true;
    package = null; # the system's (programs.hyprland)
    portalPackage = null;
    systemd.enable = true; # hyprland-session.target: facet's services, the portal
    configType = "hyprlang"; # the classic format (Lua is the new default)
    plugins = [ pkgs.hyprlandPlugins.hyprbars ];
    settings = {
      monitor = [ ",preferred,auto,1" ];
      # The pointer theme for apps that read it from the environment (Qt,
      # Xwayland); hyprcursor's pair comes from home.pointerCursor
      env = [
        "XCURSOR_THEME,${config.home.pointerCursor.name}"
        "XCURSOR_SIZE,${toString config.home.pointerCursor.size}"
      ];
      input = {
        kb_layout = "us";
        repeat_rate = 33;
        repeat_delay = 225;
        natural_scroll = true; # mice and the TrackPoint, as on the Macs
        follow_mouse = 0; # focus on click
        touchpad = {
          natural_scroll = true;
          tap-to-click = true;
          disable_while_typing = true;
        };
      };
      general = {
        layout = "dwindle";
        gaps_in = 12;
        gaps_out = 24;
        border_size = 2;
        # Bone a third of the way to black for the focused window, the faint
        # line for the rest
        "col.active_border" = rgb palette.line;
        "col.inactive_border" = rgb palette.hair;
      };
      decoration = {
        rounding = 8;
        # Blur costs the UHD 620 real battery; shadows are cheap
        blur.enabled = false;
        shadow = {
          enabled = true;
          range = 24;
          render_power = 3;
          offset = "0 6";
          color = "rgba(00000066)";
          color_inactive = "rgba(00000033)";
        };
      };
      animations = {
        enabled = true;
        bezier = [
          "out, 0.2, 0.9, 0.1, 1"
          "ease, 0.25, 0.1, 0.25, 1"
        ];
        animation = [
          "windowsIn, 1, 3, out, popin 92%"
          "windowsOut, 1, 2, ease, popin 92%"
          "windowsMove, 1, 3, out"
          "fade, 1, 2, ease"
          "workspaces, 1, 4, out, slide"
          "specialWorkspace, 1, 3, out, slidevert"
          "layers, 1, 2, ease, fade"
          "border, 0"
        ];
      };
      plugin.hyprbars = {
        bar_height = 28;
        # The ground colour, the title in the serif (it's what the app wrote)
        bar_color = rgb palette.bg;
        "col.text" = rgb palette.subtext;
        bar_text_font = "Newsreader Italic";
        bar_text_size = 11;
        bar_text_align = "center";
        bar_buttons_alignment = "left";
        bar_padding = 12;
        bar_button_padding = 8;
        bar_part_of_window = true;
        bar_precedence_over_border = true;
        icon_on_hover = true;
        inactive_button_color = rgb palette.hair;
        on_double_click = "hyprctl dispatch fullscreen 1";
        # bg, size, icon, on-click, fg: macOS order from the left
        hyprbars-button = [
          # The traffic lights in the palette's own red, amber and green
          "${rgb palette.red}, 12, ×, hyprctl dispatch killactive, ${rgb palette.bg}"
          "${rgb palette.ansi.yellow}, 12, −, hyprctl dispatch movetoworkspacesilent special:minimized, ${rgb palette.bg}"
          "${rgb palette.ansi.green}, 12, +, hyprctl dispatch fullscreen 1, ${rgb palette.bg}"
        ];
      };
      dwindle.preserve_split = true;
      # No "Hyprland was updated" window or donation reminder after an update
      # (plain GTK dialogs over facet; Dave 2026-12-06 after the first reboot)
      ecosystem = {
        no_update_news = true;
        no_donation_nag = true;
      };
      misc = {
        # If the shell's lock dies, another locker (hyprlock) may take over
        # the locked session instead of a red "lock crashed" screen
        allow_session_lock_restore = true;
        # Any key or mouse move wakes the screen, whoever turned it off: facet
        # only turns it off, and a facet restarted while the screen was off
        # didn't know to turn it back on (2026-12-06: Dave's screen stayed
        # dark after a deploy)
        key_press_enables_dpms = true;
        mouse_move_enables_dpms = true;
        disable_hyprland_logo = true;
        force_default_wallpaper = 0;
        background_color = rgb palette.bg; # behind facet's wallpaper layer
      };
      gesture = [
        "3, horizontal, workspace"
        "3, up, dispatcher, exec, lm01-shell overview"
      ];
      exec-once = [
        "fcitx5 -d --replace"
        "lm01-keymode"
      ];
      bind = [
        ", F24, submap, wm"
        "SUPER, SPACE, exec, lm01-shell launcher"
        "SUPER SHIFT, V, exec, lm01-shell clipboard"
        "SUPER SHIFT, slash, exec, lm01-shell keys"
        "SUPER, Q, killactive,"
        # Cmd+Tab: the shell's app switcher; it commits when Cmd is let go
        # (kanata taps F18 then, in every app: ./keyboard.nix)
        "SUPER, TAB, exec, lm01-shell switcher next"
        "SUPER SHIFT, TAB, exec, lm01-shell switcher previous"
        # (by key code: xkb names F18 XF86Launch9)
        ", code:196, exec, lm01-shell switcher commit"
        "SUPER, grave, cyclenext, prev"
        "CTRL SUPER, Q, exec, lm01-shell lock"
        "SUPER SHIFT, 3, exec, shot"
        "SUPER SHIFT, 4, exec, shot region"
        "SUPER SHIFT, 5, exec, lm01-shell capture"
        "CTRL, Up, exec, lm01-shell overview"
        # Minimised windows: Ctrl+Down shows them (App Exposé-ish)
        "CTRL, Down, togglespecialworkspace, minimized"
        "${m} SHIFT, E, exit,"
      ]
      ++ quiet
      ++ map withM fallbackKeys;
      # Each level key then shows the shell's pop-up (`lm01-shell osd`)
      bindel = [
        ", XF86AudioRaiseVolume, exec, wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+; lm01-shell osd volume"
        ", XF86AudioLowerVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-; lm01-shell osd volume"
        ", XF86MonBrightnessUp, exec, brightnessctl set 5%+; lm01-shell osd brightness"
        ", XF86MonBrightnessDown, exec, brightnessctl set 5%-; lm01-shell osd brightness"
      ];
      bindl = [
        # Opening the lid wakes the screen too
        ", switch:off:Lid Switch, exec, hyprctl dispatch dpms on"
        ", XF86AudioMute, exec, wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; lm01-shell osd volume"
        ", XF86AudioMicMute, exec, wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle; lm01-shell osd mic"
      ];
      bindm = [
        "${m}, mouse:272, movewindow"
        "${m}, mouse:273, resizewindow"
      ];
    };
    submaps.wm.settings = {
      # Leave on kanata's F19 tap: a release bind for F24 never fires once its
      # own press has switched submaps. F24 (held, auto-repeating) and F23 are
      # swallowed so they don't reach the focused app.
      bind = layerKeys ++ [
        ", F19, submap, reset"
        ", F23, exec, true"
        ", F24, exec, true"
      ];
      binde = resizeKeys;
      bindm = [
        ", mouse:272, movewindow"
        ", mouse:273, resizewindow"
      ];
    };
  };
}
