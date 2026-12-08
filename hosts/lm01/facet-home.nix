# facet (github.com/dvmrry/facet; Dave's own Quickshell shell), the Hyprland
# session's shell. Hyprland's keys reach it through `lm01-shell`
# (./shells-home.nix).
#
# facet owns idle (its state/Away, timings in its Settings: lock at 5 min,
# screen off at 10, sleep at 15 on battery only). hypridle stays for logind's
# hooks only: lock before sleep, screen on after. The lock is facet's own (password and finger,
# ./fingerprint.nix); if facet isn't running, hyprlock locks instead.
# hyprsunset runs beside it for facet's Night Shift.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # hypridle runs with Home Manager's own short PATH (Hyprland, hyprlock,
  # coreutils...), so everything else it calls is spelled out
  facet = lib.getExe config.programs.facet.package;
in
{
  imports = [ inputs.facet.homeManagerModules.default ];

  programs.facet = {
    enable = true;
    systemd.target = "hyprland-session.target";
    # The Ask router (facet's router/, candle) from its own nixpkgs pin, as
    # llama.cpp in ./llm.nix: candle-core 0.11.1 doesn't compile with the
    # main pin's rustc 1.98.1 (an avx512vnni intrinsic signature mismatch,
    # 2026-12-08); nixpkgs-llm's 1.99.1 builds it, as facet's own pin did on im01
    router.package =
      inputs.nixpkgs-llm.legacyPackages.${pkgs.stdenv.hostPlatform.system}.callPackage
        "${inputs.facet}/nix/router.nix"
        { };
  };

  services.hypridle = {
    enable = true;
    # graphical-session.target, as NixOS's own drop-in for it says: after
    # hyprland-session.target it made an ordering cycle at boot and systemd
    # dropped it (2026-12-06, first reboot without the shell switcher, which
    # used to start it by hand)
    systemdTarget = "graphical-session.target";
    settings = {
      general = {
        lock_cmd = "${facet} ipc call lock lock || pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "hyprctl dispatch dpms on";
      };
    };
  };

  services.hyprsunset = {
    enable = true;
    systemdTarget = "hyprland-session.target";
  };

  # Screen recording for facet's capture toolbar (Cmd+Shift+5)
  home.packages = [
    pkgs.wf-recorder
    pkgs.cliphist # facet reads the history with it
    pkgs.keyutils # keyctl: facet keeps API keys in the user keyring (12 h)
  ];

  # A Bluetooth pairing agent: BlueZ pairs only with one registered, and
  # Quickshell (facet's Bluetooth menu) has none. NoInputNoOutput, as headsets
  # and controllers have no keypad: "just works" pairings are accepted. The
  # adapter takes pairings only while facet pairs (two minutes).
  systemd.user.services.bt-agent = {
    Unit = {
      Description = "Bluetooth pairing agent (bluez-tools)";
      PartOf = [ "hyprland-session.target" ];
      After = [ "hyprland-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.bluez-tools}/bin/bt-agent --capability=NoInputNoOutput";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };

  # Clipboard history for facet's Cmd+Shift+V (text and images)
  services.cliphist = {
    enable = true;
    allowImages = true;
    systemdTargets = [ "hyprland-session.target" ];
  };
}
