# lm01's desktop: river-classic (0.3) started straight after the LUKS prompt,
# Hangul input, sound, portals, fonts, 1Password. The user side (river's init,
# Ghostty, the 1Password SSH agent) is in ./home.nix.
#
# river-classic because nothing in nixpkgs drives river 0.4's window-management
# protocol yet; a jjang-style window manager for 0.4 is the later step.
{ pkgs, lib, ... }:
let
  # Wayland env for every client river starts (portals and IMEs look for it)
  river = pkgs.writeShellScript "river-session" ''
    export XDG_CURRENT_DESKTOP=river XDG_SESSION_DESKTOP=river XDG_SESSION_TYPE=wayland
    exec river
  '';
in
{
  programs.river-classic = {
    enable = true;
    extraPackages = with pkgs; [
      river-bsp-layout # binary tiling, as jjang
      swayidle # idle -> lock / screen off (compositor-agnostic, despite the name)
      wlopm # screen power on/off
      brightnessctl
      wl-clipboard
      grim # screenshots
      slurp # region select
      libnotify
    ];
  };

  # The LUKS passphrase already proves it's Dave, so log straight in (as
  # FileVault does on the Macs); swayidle locks (hyprlock) on idle and before sleep.
  # After logging out, tuigreet asks for the password.
  services.greetd = {
    enable = true;
    settings = {
      initial_session = {
        user = "dm";
        command = "${pkgs.bash}/bin/bash -l -c ${river}";
      };
      default_session = {
        user = "greeter";
        command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd ${river}";
      };
    };
  };
  # Lock screen: hyprlock (clock, password field and fingerprint at once; its
  # look is in ./home.nix). This adds its PAM service.
  programs.hyprlock.enable = true;

  # Hangul: fcitx5 with the hangul engine, toggled with Ctrl+Space (the macOS
  # default for switching input sources). Wayland text-input, no GTK/Qt IM
  # modules. River's init starts the daemon (river doesn't run XDG autostart).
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
  programs.dconf.enable = true;

  hardware.graphics.enable = true; # nixos-hardware adds the VA-API driver

  # river doesn't start graphical-session.target, and the portal (and other
  # session services) only run inside it; river's init starts this target,
  # which brings it up
  systemd.user.targets.river-session = {
    description = "river session";
    bindsTo = [ "graphical-session.target" ];
    wants = [ "graphical-session-pre.target" ];
    after = [ "graphical-session-pre.target" ];
  };

  # Screen sharing (wlr) and file pickers (gtk) for browsers and Electron apps
  xdg.portal = {
    enable = true;
    wlr.enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = [
      "wlr"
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

  environment.systemPackages = [
    pkgs.ghostty
    pkgs.adwaita-icon-theme # app and file icons (Vicinae, GTK dialogs)
  ];
}
