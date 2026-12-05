# lm01's keyboard, remapped by kanata to work like Dave's Macs (jjang + Cmd).
# Only the built-in keyboard; a USB keyboard (the HHKB) is left alone and gets
# river's Ctrl+Alt bindings instead (./home.nix).
#
# Physical row Fn Ctrl Win Alt Space Alt PrtSc Ctrl reads as the Mac's
# fn ctrl opt cmd space cmd: Win sends Alt (Opt), the Alts are Cmd.
#
# - Hold Tab or Caps Lock: river's window layer (jjang's hold-Tab layer). Both
#   hold F24, which river turns into its `wm` mode (./home.nix); a tap of Tab is
#   still Tab. F23/F19 tell river to show and hide the bar (keys xkb names
#   plainly: F22 would arrive as XF86TouchpadOn).
# - Cmd (the `cmd` layer): Ctrl+key for apps, as Cmd is on a Mac, except the
#   keys river or the system own (Space launcher, Q close, Tab and ` switch
#   windows, Shift+3/4 screenshots), which stay Super. Cmd+arrows are
#   Home/End, Cmd+[ ] back/forward (Shift: previous/next tab).
# - In Ghostty the Alts are plain Super instead (base layer `term`): Ghostty
#   binds Super+C/V/T/W itself, and Ctrl+C/W/T/Z mean something else in a
#   shell. lm01-keymode (./home.nix) switches the base layer on focus changes
#   through kanata's TCP port.
{ lib, ... }:
let
  letters = lib.stringToCharacters "abcdefghijklmnopqrstuvwxyz";
  digits = lib.stringToCharacters "1234567890";
  punct = [
    "min"
    "eql"
    "\\"
    "scln"
    "apos"
    "comm"
    "."
    "/"
    "bspc"
    "ret"
  ];
  # Order matters: every deflayer below lists one entry per key, in this order.
  src = [
    "tab"
    "caps"
    "lmet"
    "lalt"
    "spc"
    "ralt"
    "grv"
    "lbrc"
    "rbrc"
    "left"
    "right"
    "up"
    "down"
  ]
  ++ letters
  ++ digits
  ++ punct;
  rest = letters ++ digits ++ punct;
  same = map (_: "_") rest;

  # Cmd+key: Ctrl+key, except Q (river closes the window, as Cmd+Q quits)
  # and digits under Shift (Cmd+Shift+3/4 are river's screenshots).
  cmdKey =
    k:
    if k == "q" then
      "M-q"
    else if lib.elem k digits then
      "(fork C-${k} M-${k} (lsft rsft))"
    else
      "C-${k}";
in
{
  services.kanata = {
    enable = true;
    keyboards.internal = {
      devices = [ "/dev/input/by-path/platform-i8042-serio-0-event-kbd" ];
      port = 7070; # localhost only (the module's IPAddressAllow); lm01-keymode
      extraDefCfg = "process-unmapped-keys yes";
      config = ''
        (defsrc ${lib.concatStringsSep " " src})

        (defvirtualkeys
          bar-show f23
          bar-hide f19)

        (defalias
          ;; held: F24 for river's wm mode, plus bar show/hide on press/release
          wm (multi f24 (on-press tap-vkey bar-show) (on-release tap-vkey bar-hide))
          ;; jjang: tap types Tab, hold (200 ms, or another key pressed and
          ;; released meanwhile) is the layer
          tab (tap-hold-release 200 200 tab @wm)
          cmd (layer-while-held cmd)
          back (fork A-left C-pgup (lsft rsft))
          fwd (fork A-right C-pgdn (lsft rsft)))

        ;; tab caps lmet lalt spc ralt grv lbrc rbrc left right up down, then
        ;; letters, digits, punctuation
        (deflayer gui
          @tab @wm lalt @cmd _ @cmd _ _ _ _ _ _ _
          ${lib.concatStringsSep " " same})

        (deflayer term
          @tab @wm lalt lmet _ rmet _ _ _ _ _ _ _
          ${lib.concatStringsSep " " same})

        (deflayer cmd
          M-tab _ _ _ M-spc _ M-grv @back @fwd home end C-home C-end
          ${lib.concatStringsSep " " (map cmdKey rest)})
      '';
    };
  };
}
