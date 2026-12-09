# lm01's desktop: Hyprland with facet (./hyprland.nix) started straight after
# the LUKS prompt, Hangul input, sound, portals, fonts, 1Password. The user
# side (Hyprland's keys, facet, Ghostty, the 1Password SSH agent) is in
# ./home.nix and what it imports.
{
  config,
  pkgs,
  lib,
  ...
}:
let
  # On battery or not, for scripts that care (facet owns idle itself)
  onBattery = pkgs.writeShellScriptBin "lm01-on-battery" ''
    # exit 0 on battery, 1 on AC (or when there's no AC adapter to ask)
    [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 0 ]
  '';
in
{
  # The LUKS passphrase already proves it's Dave, so log straight in (as
  # FileVault does on the Macs); facet locks on idle and before sleep. After
  # logging out, tuigreet asks for the password.
  services.greetd = {
    enable = true;
    settings = {
      initial_session = {
        user = "dm";
        command = "${pkgs.bash}/bin/bash -l -c ${config.programs.hyprland.package}/bin/start-hyprland";
      };
      default_session = {
        user = "greeter";
        command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --remember-session --sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";
      };
    };
  };

  # The fallback lock: hyprlock, when facet isn't running (hypridle's lock_cmd,
  # ./facet-home.nix; its look is in ./home.nix). This adds its PAM service.
  programs.hyprlock.enable = true;

  # Hangul: fcitx5 with the hangul engine, toggled with Ctrl+Space (the macOS
  # default for switching input sources). Wayland text-input, no GTK/Qt IM
  # modules. Hyprland's exec-once starts the daemon (./hyprland-home.nix).
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      waylandFrontend = true;
      addons = [ pkgs.fcitx5-hangul ];
      settings = {
        globalOptions."Hotkey/TriggerKeys"."0" = "Control+space";
        inputMethod = {
          GroupOrder."0" = "Default";
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "keyboard-us";
          };
          "Groups/0/Items/0".Name = "keyboard-us";
          "Groups/0/Items/1".Name = "hangul";
        };
      };
    };
  };

  fonts = {
    packages = with pkgs; [
      nerd-fonts.fira-code # same terminal font as the Macs
      noto-fonts
      noto-fonts-cjk-sans # Hangul
      noto-fonts-color-emoji
    ];
    fontconfig.defaultFonts = {
      monospace = [ "FiraCode Nerd Font" ];
      sansSerif = [
        "Noto Sans"
        "Noto Sans CJK KR"
      ];
      serif = [ "Noto Serif" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  # Sound (volume and mic-mute keys use wpctl)
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  # Battery figures for the bar and poweralertd; dconf for the dark theme
  services.upower.enable = true;

  # Closing the lid on AC does nothing (docked or charging, it stays up,
  # unlocked and reachable: see lm01-on-battery); on battery it suspends
  services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
  programs.dconf.enable = true;

  hardware.graphics.enable = true; # nixos-hardware adds the VA-API driver

  # Power modes for facet's battery menu: TLP (nixos-hardware's laptop
  # module) answers on power-profiles-daemon's D-Bus API, which Quickshell reads
  services.tlp.pd.enable = true;

  # DDC/CI, so facet can set an external monitor's brightness (ddcutil)
  hardware.i2c.enable = true;

  # BlueZ, for facet's Bluetooth menu (Quickshell.Bluetooth speaks to it over
  # D-Bus). Off at boot: facet's menu turns the radio on when wanted.
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };

  # Screen sharing (Hyprland's portal) and file pickers (gtk) for browsers and
  # Electron apps
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = [
      "hyprland"
      "gtk"
    ];
  };

  # Secret Service (org.freedesktop.secrets) for 1Password's device and 2FA
  # tokens, which it otherwise can't keep (2FA on every sign-in). The keyring
  # has a blank password (Dave, 2026-12-05): a fingerprint can't open an
  # encrypted one, and LUKS is the gate, as for the autologin above. Its only
  # content is 1Password's device token, not the vault. No SSH agent from it;
  # 1Password's is the agent.
  services.gnome.gnome-keyring.enable = true;

  # 1Password: the same vault and SSH agent as on the Macs (agent socket at
  # ~/.1password/agent.sock, see ./home.nix). Unfree.
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "dm" ];
  };
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "1password"
      "1password-cli"
      "obsidian"
    ];

  # Firefox as Safari is on the Macs: uBlock Origin (uBlock Origin Lite there),
  # Vimium (Vimari) and 1Password, installed by policy (can be disabled, not
  # removed)
  programs.firefox = {
    enable = true;
    policies.ExtensionSettings =
      lib.mapAttrs
        (_: slug: {
          installation_mode = "normal_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
        })
        {
          "uBlock0@raymondhill.net" = "ublock-origin";
          "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
          "{d634138d-c276-4fc8-924b-40a0ea21d284}" = "1password-x-password-manager";
        };
  };
  # 1Password only talks to browsers it trusts; nixpkgs' Firefox runs as
  # .firefox-wrapped
  environment.etc."1password/custom_allowed_browsers" = {
    text = ''
      .firefox-wrapped
      firefox
    '';
    mode = "0755";
  };

  # Punktfunk's packages come from its own nixpkgs, cached here (as on gm01)
  nix.settings = {
    extra-substituters = [ "https://nix.unom.io" ];
    extra-trusted-public-keys = [ "punktfunk-cache-1:yhOJmHxzg6tzXpxSFzlYn6Pc6r0jHprsWqt8MZC654o=" ];
  };

  environment.systemPackages = with pkgs; [
    onBattery
    ghostty
    adwaita-icon-theme # app and file icons (GTK dialogs)
    brightnessctl # the brightness keys
    wl-clipboard
    grim # screenshots (`shot`, facet's capture)
    slurp # region select
    libnotify
  ];
}
