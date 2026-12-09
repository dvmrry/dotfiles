# lm01's desktop session: Hyprland, with facet as its shell (./facet-home.nix).
# Keys and look are in ./hyprland-home.nix; the login in ./desktop.nix.
#
# The trial shells (DMS, Caelestia) and the river-classic session were
# removed on 2026-12-06 (Dave: "lets drop the old cruft before we go
# further").
_: {
  programs.hyprland.enable = true;
}
