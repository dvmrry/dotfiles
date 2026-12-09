# `lm01-shell`: what Hyprland's keys call (./hyprland-home.nix), each passed to
# facet (./facet-home.nix), the session's one shell. The trial shells (DMS,
# Caelestia) it used to switch between were removed on 2026-12-06.
#
#   lm01-shell lock        lock (through logind, so hypridle's lock_cmd runs:
#                          facet's lock, or hyprlock if facet isn't up)
#   lm01-shell overview    facet's window overview
#   lm01-shell switcher next|previous|commit   Cmd+Tab: facet's app switcher
#   lm01-shell capture     Cmd+Shift+5: facet's capture toolbar
#   lm01-shell launcher    Cmd+Space: facet's Ask
#   lm01-shell clipboard   Cmd+Shift+V: facet's clipboard history
#   lm01-shell keys        Cmd+Shift+/: facet's shortcut sheet
#   lm01-shell osd volume|brightness|mic   facet's level pop-up, after a key
#                          changed it
{ pkgs, ... }:
let
  shell = pkgs.writeShellScriptBin "lm01-shell" ''
    call() { facet ipc call "$@" >/dev/null 2>&1 || true; }
    case "''${1:-}" in
      lock) loginctl lock-session ;;
      overview) call overview toggle ;;
      switcher) call switcher "''${2:?next, previous or commit}" ;;
      capture) call capture toggle ;;
      launcher) call ask toggle ;;
      clipboard) call clipboard toggle ;;
      keys) call keys toggle ;;
      osd) call osd "''${2:?volume, brightness or mic}" ;;
      *) echo "usage: lm01-shell lock|overview|switcher next|previous|commit|capture|launcher|clipboard|keys|osd volume|brightness|mic" >&2; exit 2 ;;
    esac
  '';
in
{
  home.packages = [ shell ];
}
